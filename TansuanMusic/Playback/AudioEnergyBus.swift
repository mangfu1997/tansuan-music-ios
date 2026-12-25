import Foundation
import QuartzCore

/// 线程安全的实时音频能量总线。音频线程写入，UI 读取。
final class AudioEnergyBus {
    static let shared = AudioEnergyBus()
    static let bands = 48

    private let lock = NSLock()
    private var _rms: Float = 0
    private var _energy: Float = 0
    private var _bass: Float = 0
    private var _mid: Float = 0
    private var _treble: Float = 0
    private var _beat: Float = 0
    private var _lastUpdate: Double = 0
    private var _hasSignal = false
    private var _bands = [Float](repeating: 0, count: AudioEnergyBus.bands)

    static func now() -> Double { CACurrentMediaTime() }

    var rms: Float { lock.lock(); defer { lock.unlock() }; return _rms }
    var energy: Float { lock.lock(); defer { lock.unlock() }; return _energy }
    var bass: Float { lock.lock(); defer { lock.unlock() }; return _bass }
    var mid: Float { lock.lock(); defer { lock.unlock() }; return _mid }
    var treble: Float { lock.lock(); defer { lock.unlock() }; return _treble }
    var beat: Float { lock.lock(); defer { lock.unlock() }; return _beat }
    var hasSignal: Bool { lock.lock(); defer { lock.unlock() }; return _hasSignal }

    func snapshotBands() -> [Float] {
        lock.lock(); defer { lock.unlock() }
        return _bands
    }

    func publish(rms: Float, energy: Float, bass: Float, mid: Float, treble: Float, beat: Float, bands: [Float]) {
        lock.lock()
        _rms = rms; _energy = energy; _bass = bass; _mid = mid; _treble = treble; _beat = beat
        for i in 0..<min(bands.count, AudioEnergyBus.bands) { _bands[i] = bands[i] }
        _lastUpdate = AudioEnergyBus.now()
        _hasSignal = rms > 0.004
        lock.unlock()
    }

    /// 暂停、静音或长时间没有新采样时，能量平滑归零。
    func decayIfStale() {
        lock.lock(); defer { lock.unlock() }
        if AudioEnergyBus.now() - _lastUpdate < 0.18 { return }
        _rms *= 0.82; _energy *= 0.82; _bass *= 0.82; _mid *= 0.82; _treble *= 0.82; _beat *= 0.82
        if _rms < 0.002 {
            _rms = 0; _energy = 0; _bass = 0; _mid = 0; _treble = 0; _beat = 0
            _hasSignal = false
            for i in _bands.indices { _bands[i] = 0 }
        }
    }

    func reset() {
        lock.lock(); defer { lock.unlock() }
        _rms = 0; _energy = 0; _bass = 0; _mid = 0; _treble = 0; _beat = 0
        _hasSignal = false
        for i in _bands.indices { _bands[i] = 0 }
    }
}

/// 8 套 EQ 音效预设（在音频 tap 中用双二阶滤波器实时处理）
enum AudioFxPresets {
    static let all = ["关闭/原声", "重低音", "人声清晰", "摇滚", "电子", "爵士", "古典", "现场大厅"]

    /// 5 段基准增益（dB）：60Hz / 250Hz / 1kHz / 4kHz / 12kHz
    static func curve(_ preset: String) -> [Float] {
        switch preset {
        case "重低音": return [9, 6, 0, 1, 2]
        case "人声清晰": return [-2, 0, 5, 4, 1]
        case "摇滚": return [6, 3, -2, 3, 6]
        case "电子": return [7, 4, 0, 2, 6]
        case "爵士": return [3, 1, 2, 1, 3]
        case "古典": return [0, 0, 0, 2, 3]
        case "现场大厅": return [4, 2, 0, 2, 4]
        default: return [0, 0, 0, 0, 0]
        }
    }

    /// 大厅混响湿度
    static func reverbWet(_ preset: String) -> Float {
        preset == "现场大厅" ? 0.28 : 0
    }
}

struct Biquad {
    var b0: Float = 1, b1: Float = 0, b2: Float = 0, a1: Float = 0, a2: Float = 0
    var z1: Float = 0, z2: Float = 0

    mutating func process(_ x: Float) -> Float {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }

    static func peaking(freq: Float, gainDb: Float, q: Float, sampleRate: Float) -> Biquad {
        let a = pow(10, gainDb / 40)
        let w0 = 2 * Float.pi * freq / sampleRate
        let alpha = sin(w0) / (2 * q)
        let cw = cos(w0)
        let a0 = 1 + alpha / a
        var bq = Biquad()
        bq.b0 = (1 + alpha * a) / a0
        bq.b1 = (-2 * cw) / a0
        bq.b2 = (1 - alpha * a) / a0
        bq.a1 = (-2 * cw) / a0
        bq.a2 = (1 - alpha / a) / a0
        return bq
    }
}

/// 只读透传 PCM：计算 RMS、低中高频和 48 段平滑频谱；同时应用 EQ 预设。仅在音频渲染线程调用。
final class EnergyAnalyzer {
    private var mono = [Float](repeating: 0, count: 2048)
    private var monoCount = 0
    private var smooth = [Float](repeating: 0, count: AudioEnergyBus.bands)
    private var prevMag = [Float](repeating: 0, count: AudioEnergyBus.bands)
    private var bassAvg: Float = 0
    private(set) var sampleRate: Float = 44100

    // EQ
    private let eqFreqs: [Float] = [60, 250, 1000, 4000, 12000]
    private var eqL: [Biquad] = []
    private var eqR: [Biquad] = []
    private var eqEnabled = false
    private var presetName = ""
    private var pendingPreset: String? = "关闭/原声"
    private let presetLock = NSLock()

    // 现场大厅：简单反馈延迟混响
    private var delayL: [Float] = []
    private var delayR: [Float] = []
    private var delayPos = 0
    private var reverbWet: Float = 0

    func setSampleRate(_ sr: Float) {
        sampleRate = max(8000, sr)
        presetLock.lock()
        pendingPreset = presetName.isEmpty ? "关闭/原声" : presetName
        presetLock.unlock()
        let n = Int(sampleRate * 0.089)
        delayL = [Float](repeating: 0, count: max(16, n))
        delayR = [Float](repeating: 0, count: max(16, n))
        delayPos = 0
    }

    func setPreset(_ name: String) {
        presetLock.lock()
        pendingPreset = name
        presetLock.unlock()
    }

    private func applyPendingPreset() {
        presetLock.lock()
        let p = pendingPreset
        pendingPreset = nil
        presetLock.unlock()
        guard let name = p else { return }
        presetName = name
        let curve = AudioFxPresets.curve(name)
        eqEnabled = curve.contains { $0 != 0 }
        eqL = (0..<eqFreqs.count).map { Biquad.peaking(freq: min(eqFreqs[$0], sampleRate * 0.45), gainDb: curve[$0], q: 0.9, sampleRate: sampleRate) }
        eqR = eqL
        reverbWet = AudioFxPresets.reverbWet(name)
    }

    func resetWindow() { monoCount = 0 }

    func resetAll() {
        monoCount = 0
        for i in smooth.indices { smooth[i] = 0 }
        AudioEnergyBus.shared.reset()
    }

    /// 处理一帧（左右声道样本），返回处理后的样本
    @inline(__always)
    func processFrame(_ l: Float, _ r: Float) -> (Float, Float) {
        var ol = l
        var or = r
        if eqEnabled {
            for i in eqL.indices { ol = eqL[i].process(ol) }
            for i in eqR.indices { or = eqR[i].process(or) }
        }
        if reverbWet > 0 && !delayL.isEmpty {
            let dl = delayL[delayPos]
            let dr = delayR[delayPos]
            delayL[delayPos] = ol + dl * 0.45
            delayR[delayPos] = or + dr * 0.45
            delayPos = (delayPos + 1) % delayL.count
            ol += dl * reverbWet
            or += dr * reverbWet
        }
        push((l + r) * 0.5)
        return (max(-1, min(1, ol)), max(-1, min(1, or)))
    }

    func beginBuffer() { applyPendingPreset() }

    private func push(_ s: Float) {
        mono[monoCount] = s
        monoCount += 1
        if monoCount >= mono.count {
            compute()
            monoCount = 0
        }
    }

    private func compute() {
        let n = mono.count
        var sq = 0.0
        for i in 0..<n { sq += Double(mono[i]) * Double(mono[i]) }
        let rms = Float((sq / Double(n)).squareRoot())

        let win = 1024
        var re = [Float](repeating: 0, count: win)
        for i in 0..<win {
            let hann = 0.5 - 0.5 * Float(cos(2.0 * Double.pi * Double(i) / Double(win - 1)))
            re[i] = mono[i] * hann
        }
        let bands = AudioEnergyBus.bands
        var mags = [Float](repeating: 0, count: bands)
        let fMin = 40.0
        let fMax = min(12000.0, Double(sampleRate) / 2.0 - 100.0)
        for b in 0..<bands {
            let f = fMin * pow(fMax / fMin, Double(b) / Double(bands - 1))
            let k = max(1, min(win / 2 - 1, Int(f * Double(win) / Double(sampleRate))))
            let w = 2.0 * Double.pi * Double(k) / Double(win)
            let coeff = 2.0 * cos(w)
            var s1 = 0.0
            var s2 = 0.0
            for i in 0..<win {
                let s0 = Double(re[i]) + coeff * s1 - s2
                s2 = s1
                s1 = s0
            }
            let power = s1 * s1 + s2 * s2 - coeff * s1 * s2
            mags[b] = Float(max(0.0, power).squareRoot()) / Float(win)
        }

        var flux: Float = 0
        var low: Float = 0, mid: Float = 0, high: Float = 0
        var lowN = 0, midN = 0, highN = 0
        for b in 0..<bands {
            let f = fMin * pow(fMax / fMin, Double(b) / Double(bands - 1))
            let v = mags[b]
            if f < 200 { low += v; lowN += 1 }
            else if f < 2000 { mid += v; midN += 1 }
            else { high += v; highN += 1 }
            let d = Float(log(1.0 + Double(v) * 40.0)) - Float(log(1.0 + Double(prevMag[b]) * 40.0))
            if d > 0 { flux += d }
            prevMag[b] = v
            let vis = min(1.3, max(0, Float(log(1.0 + Double(v) * 80.0) / log(1.0 + 80.0 * 0.25))))
            smooth[b] += (vis - smooth[b]) * (vis > smooth[b] ? 0.55 : 0.22)
        }
        low /= Float(max(1, lowN)); mid /= Float(max(1, midN)); high /= Float(max(1, highN))

        let db = 20 * log10(rms + 1e-9)
        let loud = min(1.2, max(0, (db + 42) / 30))
        let fluxN = min(1.2, max(0, flux / 18))
        let bright = min(1, max(0, high / (low + mid + high + 1e-6)))
        let bassR = min(1, max(0, low / (low + mid + high + 1e-6)))
        let energy = min(1.2, max(0, 0.58 * loud + 0.14 * fluxN + 0.14 * bright + 0.14 * bassR))

        bassAvg += (low - bassAvg) * 0.15
        let beat: Float = bassAvg > 1e-5 ? min(1, max(0, (low / bassAvg) - 1)) : 0

        if rms < 0.003 {
            for b in 0..<bands { smooth[b] *= 0.7 }
            AudioEnergyBus.shared.publish(rms: rms, energy: 0, bass: 0, mid: 0, treble: 0, beat: 0, bands: smooth)
        } else {
            AudioEnergyBus.shared.publish(rms: rms, energy: energy, bass: loud * bassR, mid: loud, treble: bright, beat: beat, bands: smooth)
        }
    }
}
