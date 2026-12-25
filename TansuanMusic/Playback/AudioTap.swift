import Foundation
import AVFoundation
import MediaToolbox
import AudioToolbox
import CoreMedia

/// 每个播放项一个 tap 上下文：持有分析器并记录格式
final class TapContext {
    let analyzer = EnergyAnalyzer()
    var format = AudioStreamBasicDescription()
    var isFloat = true
    var isNonInterleaved = true
    var channels = 2
    var bitsPerChannel = 32
}

private let tapInitCallback: MTAudioProcessingTapInitCallback = { _, clientInfo, tapStorageOut in
    tapStorageOut.pointee = clientInfo
}

private let tapFinalizeCallback: MTAudioProcessingTapFinalizeCallback = { tap in
    let storage = MTAudioProcessingTapGetStorage(tap)
    Unmanaged<TapContext>.fromOpaque(storage).release()
}

private let tapPrepareCallback: MTAudioProcessingTapPrepareCallback = { tap, _, format in
    let ctx = Unmanaged<TapContext>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
    let f = format.pointee
    ctx.format = f
    ctx.isFloat = (f.mFormatFlags & kAudioFormatFlagIsFloat) != 0
    ctx.isNonInterleaved = (f.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0
    ctx.channels = max(1, Int(f.mChannelsPerFrame))
    ctx.bitsPerChannel = Int(f.mBitsPerChannel)
    ctx.analyzer.setSampleRate(Float(f.mSampleRate))
}

private let tapUnprepareCallback: MTAudioProcessingTapUnprepareCallback = { tap in
    let ctx = Unmanaged<TapContext>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
    ctx.analyzer.resetWindow()
}

@inline(__always)
private func readSample(_ data: UnsafeMutableRawPointer, _ index: Int, _ isFloat: Bool, _ bits: Int) -> Float {
    if isFloat {
        if bits == 64 { return Float(data.assumingMemoryBound(to: Double.self)[index]) }
        return data.assumingMemoryBound(to: Float.self)[index]
    }
    if bits == 16 { return Float(data.assumingMemoryBound(to: Int16.self)[index]) / 32768 }
    if bits == 32 { return Float(data.assumingMemoryBound(to: Int32.self)[index]) / 2147483648 }
    return 0
}

@inline(__always)
private func writeSample(_ data: UnsafeMutableRawPointer, _ index: Int, _ value: Float, _ isFloat: Bool, _ bits: Int) {
    if isFloat {
        if bits == 64 { data.assumingMemoryBound(to: Double.self)[index] = Double(value); return }
        data.assumingMemoryBound(to: Float.self)[index] = value
        return
    }
    if bits == 16 { data.assumingMemoryBound(to: Int16.self)[index] = Int16(max(-32768, min(32767, value * 32767))); return }
    if bits == 32 { data.assumingMemoryBound(to: Int32.self)[index] = Int32(max(-2147483647, min(2147483647, Double(value) * 2147483647))) }
}

private let tapProcessCallback: MTAudioProcessingTapProcessCallback = { tap, numberFrames, _, bufferListInOut, numberFramesOut, flagsOut in
    let status = MTAudioProcessingTapGetSourceAudio(tap, numberFrames, bufferListInOut, flagsOut, nil, numberFramesOut)
    if status != noErr { numberFramesOut.pointee = 0; return }
    let ctx = Unmanaged<TapContext>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
    let frames = Int(numberFramesOut.pointee)
    if frames <= 0 { return }
    let abl = UnsafeMutableAudioBufferListPointer(bufferListInOut)
    guard abl.count > 0, let d0 = abl[0].mData else { return }
    ctx.analyzer.beginBuffer()
    let isFloat = ctx.isFloat
    let bits = ctx.bitsPerChannel

    if ctx.isNonInterleaved || abl.count > 1 {
        let hasRight = abl.count > 1 && abl[1].mData != nil
        let dR = hasRight ? abl[1].mData! : d0
        for i in 0..<frames {
            let l = readSample(d0, i, isFloat, bits)
            let r = hasRight ? readSample(dR, i, isFloat, bits) : l
            let (ol, or) = ctx.analyzer.processFrame(l, r)
            writeSample(d0, i, ol, isFloat, bits)
            if hasRight { writeSample(dR, i, or, isFloat, bits) }
        }
    } else {
        let ch = max(1, Int(abl[0].mNumberChannels))
        for i in 0..<frames {
            let l = readSample(d0, i * ch, isFloat, bits)
            let r = ch > 1 ? readSample(d0, i * ch + 1, isFloat, bits) : l
            let (ol, or) = ctx.analyzer.processFrame(l, r)
            writeSample(d0, i * ch, ol, isFloat, bits)
            if ch > 1 { writeSample(d0, i * ch + 1, or, isFloat, bits) }
        }
    }
}

enum AudioTapFactory {
    /// 为播放项创建音频处理 tap（实时能量 + EQ）。失败返回 nil，播放不受影响。
    static func makeTap(preset: String) -> (MTAudioProcessingTap, TapContext)? {
        let ctx = TapContext()
        ctx.analyzer.setPreset(preset)
        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: UnsafeMutableRawPointer(Unmanaged.passRetained(ctx).toOpaque()),
            init: tapInitCallback,
            finalize: tapFinalizeCallback,
            prepare: tapPrepareCallback,
            unprepare: tapUnprepareCallback,
            process: tapProcessCallback
        )
        var tap: Unmanaged<MTAudioProcessingTap>?
        let status = MTAudioProcessingTapCreate(kCFAllocatorDefault, &callbacks, kMTAudioProcessingTapCreationFlag_PostEffects, &tap)
        guard status == noErr, let t = tap?.takeRetainedValue() else {
            Unmanaged<TapContext>.fromOpaque(callbacks.clientInfo!).release()
            return nil
        }
        return (t, ctx)
    }

    /// 把 tap 挂到播放项的第一条音轨上
    static func attach(_ tap: MTAudioProcessingTap, to item: AVPlayerItem) {
        let tracks = item.asset.tracks(withMediaType: .audio)
        guard let track = tracks.first else { return }
        let params = AVMutableAudioMixInputParameters(track: track)
        params.audioTapProcessor = tap
        let mix = AVMutableAudioMix()
        mix.inputParameters = [params]
        item.audioMix = mix
    }
}
