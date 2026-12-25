import Foundation

/// 电脑版 ButterflySwarm 的实时高潮状态机（与安卓 ClimaxDetector.kt 一致）。
/// 高：energy > max(0.50, slow + 0.10)，持续 2.5 秒进入高潮
/// 低：energy < max(0.40, slow - 0.02)，持续 3.0 秒退出高潮
/// 暂停或没有真实频谱时立即退出；前奏 / 开播 8 秒内不触发。
final class ClimaxDetector {
    private(set) var active = false
    private var slow: Float = 0
    private var hiT: Float = 0
    private var loT: Float = 0
    private var playedSec: Float = 0

    func reset() {
        active = false
        slow = 0
        hiT = 0
        loT = 0
        playedSec = 0
    }

    @discardableResult
    func update(dt: Float, playing: Bool, energy: Float, realSpectrum: Bool, positionMs: Int64, durationMs: Int64) -> Bool {
        let step = min(0.1, max(0, dt))
        if !playing || !realSpectrum {
            active = false
            hiT = 0
            loT = 0
            return false
        }
        playedSec += step
        slow += (energy - slow) * min(1, step * 0.08)

        let durationSec = Float(durationMs) / 1000
        let introEndSec: Float = durationSec > 45 ? durationSec * 0.12 : 8
        let pastIntro = Float(positionMs) / 1000 >= introEndSec && playedSec >= 8
        if !pastIntro {
            active = false
            hiT = 0
            loT = 0
            return false
        }

        let hi = energy > max(0.50, slow + 0.10)
        let lo = energy < max(0.40, slow - 0.02)
        if hi {
            hiT += step
            loT = 0
        } else if lo {
            loT += step
            hiT = 0
        }
        if !active && hiT >= 2.5 { active = true }
        else if active && loT >= 3.0 { active = false }
        return active
    }
}
