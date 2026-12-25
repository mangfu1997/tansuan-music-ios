import SwiftUI

/// 细长发光胶囊进度条（粉紫渐变 #f472b6 → #a855f7，拖动时微放大）
struct GlowSeekBar: View {
    let positionMs: Int64
    let durationMs: Int64
    let onSeek: (Int64) -> Void
    let onDragFraction: (Double?) -> Void

    @State private var dragging = false
    @State private var dragFrac: Double = 0

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let dur = Double(max(1, durationMs))
            let frac: Double = dragging ? dragFrac : min(1, max(0, Double(positionMs) / dur))
            let trackH: CGFloat = dragging ? 7 : 4
            let thumbR: CGFloat = dragging ? 9 : 6
            Canvas { ctx, size in
                let cy = size.height / 2
                let r = trackH / 2
                let track = Path(roundedRect: CGRect(x: 0, y: cy - r, width: size.width, height: trackH), cornerRadius: r)
                ctx.fill(track, with: .color(Color.white.opacity(0.22)))
                let px = size.width * CGFloat(frac)
                if px > 0 {
                    let glow = Path(roundedRect: CGRect(x: 0, y: cy - r - 3, width: px, height: trackH + 6), cornerRadius: r + 3)
                    ctx.fill(glow, with: .linearGradient(Gradient(colors: [Color(hex: 0x66F472B6), Color(hex: 0x66A855F7)]),
                                                         startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
                    let fill = Path(roundedRect: CGRect(x: 0, y: cy - r, width: px, height: trackH), cornerRadius: r)
                    ctx.fill(fill, with: .linearGradient(Gradient(colors: [Color(hex: 0xFFF472B6), Color(hex: 0xFFA855F7)]),
                                                         startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
                }
                let halo = thumbR * 2.1
                ctx.fill(Path(ellipseIn: CGRect(x: px - halo, y: cy - halo, width: halo * 2, height: halo * 2)), with: .color(Color(hex: 0x55F472B6)))
                ctx.fill(Path(ellipseIn: CGRect(x: px - thumbR, y: cy - thumbR, width: thumbR * 2, height: thumbR * 2)), with: .color(.white))
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        dragging = true
                        dragFrac = min(1, max(0, Double(v.location.x / w)))
                        onDragFraction(dragFrac)
                    }
                    .onEnded { v in
                        dragFrac = min(1, max(0, Double(v.location.x / w)))
                        dragging = false
                        onDragFraction(nil)
                        onSeek(Int64(dragFrac * dur))
                    }
            )
            .animation(.easeOut(duration: 0.15), value: dragging)
        }
        .frame(height: 28)
    }
}

/// 黑胶唱片：播放时缓慢旋转，可开启流光描边
struct VinylView: View {
    let cover: String
    let playing: Bool
    let glow: Bool

    @State private var accumulated: Double = 0
    @State private var startedAt: Date? = nil

    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width * 0.78, geo.size.height)
            TimelineView(.animation(paused: !playing)) { tl in
                let angle = currentAngle(tl.date)
                ZStack {
                    if glow {
                        TimelineView(.animation) { g in
                            let phase = g.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 6) / 6 * 360
                            Circle()
                                .stroke(AngularGradient(colors: [Theme.neonPink, Theme.neonPurple, Theme.neonCyan, Theme.neonPink], center: .center),
                                        lineWidth: d * 0.035)
                                .rotationEffect(.degrees(phase))
                                .opacity(0.85)
                        }
                    }
                    ZStack {
                        Circle().fill(
                            RadialGradient(colors: [Color(hex: 0xFF2A2A2A), Color(hex: 0xFF0B0B0B), Color(hex: 0xFF1A1A1A), Color(hex: 0xFF050505)],
                                           center: .center, startRadius: 0, endRadius: d * 0.46)
                        )
                        Canvas { ctx, size in
                            let r = min(size.width, size.height) / 2
                            for k in 1...9 {
                                let rr = r * (0.5 + CGFloat(k) * 0.05)
                                let rect = CGRect(x: size.width / 2 - rr, y: size.height / 2 - rr, width: rr * 2, height: rr * 2)
                                ctx.stroke(Path(ellipseIn: rect), with: .color(Color.white.opacity(0.08)), lineWidth: 1.2)
                            }
                        }
                        Group {
                            if cover.isEmpty {
                                BrandLogo()
                            } else {
                                RemoteImage(url: cover)
                            }
                        }
                        .frame(width: d * 0.92 * 0.62, height: d * 0.92 * 0.62)
                        .clipShape(Circle())
                        Circle().fill(Color(hex: 0xFFDDDDDD)).frame(width: d * 0.04, height: d * 0.04)
                    }
                    .frame(width: d * 0.92, height: d * 0.92)
                    .rotationEffect(.degrees(angle))
                }
                .frame(width: d, height: d)
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .onChange(of: playing) { p in
            if p {
                startedAt = Date()
            } else if let s = startedAt {
                accumulated += Date().timeIntervalSince(s) / 18 * 360
                startedAt = nil
            }
        }
        .onAppear { if playing { startedAt = Date() } }
    }

    private func currentAngle(_ date: Date) -> Double {
        var a = accumulated
        if playing, let s = startedAt {
            a += date.timeIntervalSince(s) / 18 * 360
        }
        return a.truncatingRemainder(dividingBy: 360)
    }
}
