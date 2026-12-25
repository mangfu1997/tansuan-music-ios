import SwiftUI

/// 峰值保持（跨帧）
final class RingPeaks {
    var peaks = [Float](repeating: 0, count: 72)
}

/// 居中大圆环：72 根圆润放射频谱柱，双层光环、旋转弧、内侧珠点。中间镂空，不画星星。圆环直径约占屏宽 66%。
struct CenterRingWave: View {
    let playing: Bool
    @State private var peaks = RingPeaks()

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                let clock = Float(date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100000))
                AudioEnergyBus.shared.decayIfStale()
                RingWavePainter.draw(ctx: ctx, size: size, clock: clock, playing: playing, peaks: peaks)
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

enum RingWavePainter {
    static func draw(ctx: GraphicsContext, size: CGSize, clock: Float, playing: Bool, peaks: RingPeaks) {
        let bands = AudioEnergyBus.shared.snapshotBands()
        let w = Float(size.width)
        let h = Float(size.height)
        let cx = w * 0.5
        let cy = h * 0.42
        let bus = AudioEnergyBus.shared
        let beat = playing ? min(1, max(0, bus.beat)) : 0
        let bass = playing ? min(1, max(0, bus.bass)) : 0
        let R = w * 0.33 * (1 + 0.035 * bass)
        let n = 72
        let rIn = R * 1.07
        let maxLen = R * 0.34
        let barW = max(2.2, (2 * Float.pi * rIn / Float(n)) * 0.46)
        let center = CGPoint(x: CGFloat(cx), y: CGFloat(cy))

        // 外圈柔光
        let glowR = CGFloat(R * 1.9)
        let glow = Gradient(stops: [
            .init(color: .clear, location: 0),
            .init(color: .clear, location: 0.5),
            .init(color: Color(hex: 0xFFFFC4B0).opacity(Double(18 + 16 * beat) / 255), location: Double(R / (R * 1.9))),
            .init(color: .clear, location: 1),
        ])
        ctx.fill(Path(ellipseIn: CGRect(x: center.x - glowR, y: center.y - glowR, width: glowR * 2, height: glowR * 2)),
                 with: .radialGradient(glow, center: center, startRadius: 0, endRadius: glowR))

        var levels = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let frac = Float(i) / Float(n)
            let m = abs(((frac * 2).truncatingRemainder(dividingBy: 1)) - 0.5) * 2
            let bi = min(bands.count - 1, max(0, Int(m * Float(bands.count - 1))))
            levels[i] = playing ? min(1, max(0, bands[bi])) : 0
            peaks.peaks[i] = max(levels[i], peaks.peaks[i] - 0.012)
        }
        let rot = clock * 0.10
        for i in 0..<n {
            let lv = levels[i]
            let ang = -Float.pi / 2 + (Float(i) / Float(n)) * 2 * Float.pi + rot
            let ca = cos(ang)
            let sa = sin(ang)
            let ln = max(barW * 0.9, (0.05 + 0.95 * lv) * maxLen)
            let p1 = CGPoint(x: CGFloat(cx + ca * rIn), y: CGFloat(cy + sa * rIn))
            let p2 = CGPoint(x: CGFloat(cx + ca * (rIn + ln)), y: CGFloat(cy + sa * (rIn + ln)))
            var path = Path()
            path.move(to: p1)
            path.addLine(to: p2)
            let grad = Gradient(stops: [
                .init(color: Color(hex: 0xFFFF9678).opacity(42.0 / 255), location: 0),
                .init(color: Color(hex: 0xFFFFBA96).opacity(92.0 / 255), location: 0.45),
                .init(color: Color(hex: 0xFFFFE0C4).opacity(124.0 / 255), location: 0.85),
                .init(color: Color(hex: 0xFFFFF8F0).opacity(138.0 / 255), location: 1),
            ])
            ctx.stroke(path, with: .linearGradient(grad, startPoint: p1, endPoint: p2), style: StrokeStyle(lineWidth: CGFloat(barW), lineCap: .round))
            let pk = peaks.peaks[i]
            if pk > 0.05 {
                let pr = rIn + max(barW * 0.9, (0.05 + 0.95 * pk) * maxLen) + barW * 1.6
                let rr = CGFloat(max(1.6, barW * 0.55) / 2)
                let pc = CGPoint(x: CGFloat(cx + ca * pr), y: CGFloat(cy + sa * pr))
                ctx.fill(Path(ellipseIn: CGRect(x: pc.x - rr, y: pc.y - rr, width: rr * 2, height: rr * 2)),
                         with: .color(Color(hex: 0xFFFFECDE).opacity(92.0 / 255)))
            }
        }
        func ring(_ radius: Float, _ color: Color, _ width: Float, plus: Bool) {
            let r = CGFloat(radius)
            var c = ctx
            if plus { c.blendMode = .plusLighter }
            c.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                     with: .color(color), lineWidth: CGFloat(width))
        }
        ring(R, Color(hex: 0xFFFFB096).opacity(Double(30 + 20 * beat) / 255), max(6, R * 0.07), plus: true)
        ring(R, Color(hex: 0xFFFFD6C4).opacity(138.0 / 255), max(1.6, R * 0.014), plus: false)
        ring(R * 0.90, Color(hex: 0xFFFFC4B0).opacity(96.0 / 255), max(1.1, R * 0.008), plus: false)

        func arc(_ radius: Float, _ startDeg: Float, _ span: Float, _ color: Color, _ width: Float) {
            var p = Path()
            p.addArc(center: center, radius: CGFloat(radius), startAngle: .degrees(Double(startDeg)),
                     endAngle: .degrees(Double(startDeg + span)), clockwise: false)
            ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: CGFloat(width), lineCap: .round))
        }
        arc(R * 0.965, (clock * 28).truncatingRemainder(dividingBy: 360), 96 + 40 * beat, Color(hex: 0xFFFFECE2).opacity(146.0 / 255), max(3, R * 0.026))
        arc(R * 0.935, (-clock * 19 + 180).truncatingRemainder(dividingBy: 360), 60 + 30 * bass, Color(hex: 0xFFFFAA8C).opacity(108.0 / 255), max(2, R * 0.016))

        let beads = 64
        let rb = R * 0.845
        let brot = -clock * 0.06
        for i in 0..<beads {
            let a = (Float(i) / Float(beads)) * 2 * Float.pi + brot
            let rr = CGFloat(max(1.6, R * 0.012) / 2)
            let pc = CGPoint(x: CGFloat(cx + cos(a) * rb), y: CGFloat(cy + sin(a) * rb))
            ctx.fill(Path(ellipseIn: CGRect(x: pc.x - rr, y: pc.y - rr, width: rr * 2, height: rr * 2)),
                     with: .color(Color(hex: 0xFFFFD6C4).opacity(76.0 / 255)))
        }
    }
}

/// 律动波形：0 流光柱状 / 1 柔和波浪
struct RhythmWave: View {
    let playing: Bool
    let style: Int

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                RhythmWave.draw(ctx, size, date, playing, style)
            }
        }
        .allowsHitTesting(false)
    }

    static func draw(_ context: GraphicsContext, _ size: CGSize, _ date: Date, _ playing: Bool, _ style: Int) {
        var ctx = context
        do {
                AudioEnergyBus.shared.decayIfStale()
                let bands = AudioEnergyBus.shared.snapshotBands()
                let phase = Float(date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6 * 2 * Double.pi)
                let live: Float = playing ? 1 : 0
                let w = Float(size.width)
                let h = Float(size.height)
                if style == 1 {
                    for layer in 0..<3 {
                        var path = Path()
                        var x: Float = 0
                        var first = true
                        while x <= w {
                            let frac = x / max(1, w)
                            let bi = min(bands.count - 1, max(0, Int(frac * Float(bands.count - 1))))
                            let lv = min(1, max(0, bands[bi])) * live
                            let amp = h * (0.10 + 0.38 * lv) * (0.7 + Float(layer) * 0.15)
                            let y = h / 2 + sin(frac * (2 + Float(layer)) * 2 * Float.pi + phase * (1 + Float(layer) * 0.3)) * amp * (0.6 + 0.4 * sin(frac * Float.pi))
                            if first { path.move(to: CGPoint(x: CGFloat(x), y: CGFloat(y))); first = false }
                            else { path.addLine(to: CGPoint(x: CGFloat(x), y: CGFloat(y))) }
                            x += 4
                        }
                        var lc = ctx
                        lc.opacity = 0.85 - Double(layer) * 0.2
                        let lg = GraphicsContext.Shading.linearGradient(Gradient(colors: [Theme.neonCyan, Theme.neonPurple, Theme.neonPink]),
                                                                        startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
                        lc.stroke(path, with: lg, style: StrokeStyle(lineWidth: CGFloat(2.5 - Float(layer) * 0.5)))
                    }
                } else {
                    let bars = 48
                    let bw = w / Float(bars)
                    for i in 0..<bars {
                        let lv = min(1, max(0, bands[min(i, bands.count - 1)])) * live
                        let bh = h * (0.06 + 0.94 * lv)
                        let x = Float(i) * bw + bw / 2
                        var p = Path()
                        p.move(to: CGPoint(x: CGFloat(x), y: CGFloat(h - bh)))
                        p.addLine(to: CGPoint(x: CGFloat(x), y: CGFloat(h)))
                        ctx.stroke(p, with: .linearGradient(Gradient(colors: [Theme.neonCyan, Theme.neonPink]),
                                                            startPoint: CGPoint(x: 0, y: CGFloat(h - bh)), endPoint: CGPoint(x: 0, y: CGFloat(h))),
                                   style: StrokeStyle(lineWidth: CGFloat(bw * 0.55), lineCap: .round))
                    }
                }
            }
        }
    }
}
