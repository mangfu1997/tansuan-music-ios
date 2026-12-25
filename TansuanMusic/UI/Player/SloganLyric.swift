import SwiftUI

/// 当前句动画时钟：只在播放时累计，暂停时定格
final class LyricAnimClock {
    var elapsedMs: Double = 0
    var last: Date? = nil
    var key: String = ""

    func tick(_ date: Date, playing: Bool, key: String) -> Double {
        if key != self.key {
            self.key = key
            elapsedMs = 0
            last = date
        }
        if let l = last, playing {
            elapsedMs += min(50, max(0, date.timeIntervalSince(l) * 1000))
        }
        last = date
        return elapsedMs
    }
}

struct SLChar {
    var ch: String
    var row: Int
    var x: CGFloat
    var w: CGFloat
    var index: Int
}

/// 当前句歌词：复用 SloganCarousel 的 6 套动画（逐字波浪、霓虹流光、赛博色散、碳酸气泡、左右对撞、字距收缩）。
/// 切句时按句序号轮换风格。入场 900ms 后保持标语停留阶段的持续动态。
struct SloganStyleLyricLine: View {
    let text: String
    let progress: Double
    let base: Color
    let hi: Color
    let fontSize: CGFloat
    let playing: Bool
    let lineKey: Int
    let intensity: Double

    @State private var clock = LyricAnimClock()

    var body: some View {
        let gp0 = GlyphPainter(ctx: GraphicsContext(), fontSize: fontSize, text: text)
        let lineH = fontSize * 1.52
        let pad = fontSize * 0.55
        GeometryReader { geo in
            let maxW = geo.size.width
            let placed = SloganStyleLyricLine.layout(gp0, maxW: maxW)
            let rowCount = max(1, (placed.map { $0.row }.max() ?? 0) + 1)
            TimelineView(.animation) { tl in
                Canvas { ctx, size in
                    let elapsed = clock.tick(tl.date, playing: playing, key: "\(lineKey)|\(text)")
                    SloganLyricPainter.draw(ctx: ctx, size: size, text: text, placed: placed, rowCount: rowCount,
                                            elapsed: elapsed, progress: progress, base: base, hi: hi, fontSize: fontSize,
                                            lineKey: lineKey, intensity: intensity, lineH: lineH, pad: pad)
                }
            }
        }
        .frame(height: CGFloat(max(1, rowsEstimate())) * lineH + pad * 2)
    }

    /// 估算行数用于高度（按屏幕宽度近似；绘制时按实际宽度重新排版）
    private func rowsEstimate() -> Int {
        let gp = GlyphPainter(ctx: GraphicsContext(), fontSize: fontSize, text: text)
        let maxW = UIScreen.main.bounds.width - 48
        let placed = SloganStyleLyricLine.layout(gp, maxW: maxW)
        return max(1, (placed.map { $0.row }.max() ?? 0) + 1)
    }

    static func layout(_ gp: GlyphPainter, maxW: CGFloat) -> [SLChar] {
        var rows: [[Int]] = []
        var cur: [Int] = []
        var rw: CGFloat = 0
        for i in gp.chars.indices {
            if !cur.isEmpty && rw + gp.widths[i] > maxW {
                rows.append(cur); cur = []; rw = 0
            }
            cur.append(i)
            rw += gp.widths[i]
        }
        if !cur.isEmpty { rows.append(cur) }
        var placed: [SLChar] = []
        for (r, ids) in rows.enumerated() {
            let total = ids.reduce(CGFloat(0)) { $0 + gp.widths[$1] }
            var x = (maxW - total) / 2
            for id in ids {
                placed.append(SLChar(ch: gp.chars[id], row: r, x: x, w: gp.widths[id], index: id))
                x += gp.widths[id]
            }
        }
        return placed
    }
}

enum SloganLyricPainter {
    static func draw(ctx: GraphicsContext, size: CGSize, text: String, placedIn: [SLChar], rowCount: Int,
                     elapsed: Double, progress: Double, base: Color, hi: Color, fontSize: CGFloat,
                     lineKey: Int, intensity: Double, lineH: CGFloat, pad: CGFloat) {
        let gp = GlyphPainter(ctx: ctx, fontSize: fontSize, text: text)
        // 以实际画布宽度重新排版
        let placed = SloganStyleLyricLine.layout(gp, maxW: size.width)
        let rows = max(1, (placed.map { $0.row }.max() ?? 0) + 1)
        _ = placedIn
        _ = rowCount
        let k = CGFloat(min(2.5, max(0.3, intensity)))
        let n = placed.count
        if n == 0 { return }
        let filled = min(1, max(0, progress)) * Double(n)
        let style = ((lineKey % 6) + 6) % 6
        let phase: Int
        let p: Float
        let holdT: Float
        if elapsed < 900 {
            phase = 0; p = Float(min(1, max(0, elapsed / 900))); holdT = 0
        } else {
            phase = 1; p = 1; holdT = Float((elapsed - 900) / 2600)
        }
        let timeMs = elapsed

        func rowCenterY(_ row: Int) -> CGFloat { pad + CGFloat(row) * lineH + lineH / 2 }

        func dc(_ i: Int, dx: CGFloat = 0, dy: CGFloat = 0, alpha: Double = 1, color: Color? = nil,
                sx: CGFloat = 1, sy: CGFloat = 1, glow: Color? = nil, glowR: CGFloat = 0) {
            let g = placed[i]
            let col = color ?? base
            let frac = col == base ? min(1, max(0, filled - Double(i))) : 0
            gp.draw(i, x: g.x, centerY: rowCenterY(g.row), dx: dx, dy: dy, alpha: alpha, color: col,
                    scaleX: sx, scaleY: sy, glow: glow, glowR: glowR, karaokeFrac: frac, hi: hi)
        }

        let cyan = Color(hex: 0xFF35E0FF)
        let pink = Color(hex: 0xFFFF5FD2)
        let purple = Color(hex: 0xFFB388FF)
        let textSize = fontSize

        switch style {
        case 0:
            for i in 0..<n {
                let delay = Float(i) / Float(n) * 0.55
                if phase == 0 {
                    let lp = min(1, max(0, (p - delay) / 0.45))
                    let e = easeOutBack(lp)
                    dc(i, dy: CGFloat((1 - e) * Float(textSize)) * 1.4 * k, alpha: Double(lp), glow: pink, glowR: 10 * k)
                } else {
                    let wave = CGFloat(sin(holdT * 4 * Float.pi + Float(i) * 0.6) * Float(textSize) * 0.06)
                    dc(i, dy: wave * k, glow: purple, glowR: 8 * k)
                }
            }
        case 1:
            let reveal: Float = phase == 0 ? easeOutCubic(p) : 1
            for r in 0..<rows {
                let ids = placed.filter { $0.row == r }
                guard let first = ids.first, let last = ids.last else { continue }
                let left0 = first.x
                let total = last.x + last.w - left0
                let right = left0 + total * CGFloat(reveal)
                var c = ctx
                c.clip(to: Path(CGRect(x: left0, y: 0, width: max(0, right - left0), height: size.height)))
                var gp2 = gp
                gp2.ctx = c
                for g in ids {
                    let dy: CGFloat = phase == 1 ? CGFloat(sin(holdT * 2 * Float.pi + Float(g.index) * 0.4)) * textSize * 0.04 * (k - 1) : 0
                    let frac = min(1, max(0, filled - Double(g.index)))
                    gp2.draw(g.index, x: g.x, centerY: rowCenterY(r), dy: dy, color: base, glow: g.index % 2 == 0 ? cyan : pink, glowR: 18 * k,
                             karaokeFrac: frac, hi: hi)
                }
                if phase == 1 {
                    let sx = left0 - total * 0.3 + CGFloat(holdT.truncatingRemainder(dividingBy: 1)) * total * 1.6
                    var c2 = ctx
                    c2.clip(to: Path(CGRect(x: sx, y: 0, width: total * min(0.45, max(0.06, 0.18 * k)), height: size.height)))
                    var gp3 = gp
                    gp3.ctx = c2
                    for g in ids {
                        gp3.draw(g.index, x: g.x, centerY: rowCenterY(r), color: hi, glow: .white, glowR: 14 * k)
                    }
                } else {
                    var line = Path()
                    line.move(to: CGPoint(x: right, y: rowCenterY(r) - textSize))
                    line.addLine(to: CGPoint(x: right, y: rowCenterY(r) + textSize))
                    ctx.stroke(line, with: .linearGradient(Gradient(colors: [.clear, cyan, .clear]),
                                                           startPoint: CGPoint(x: right, y: rowCenterY(r) - textSize),
                                                           endPoint: CGPoint(x: right, y: rowCenterY(r) + textSize)), lineWidth: 3)
                }
            }
        case 2:
            let e = phase == 0 ? easeOutBack(p) : 1
            let spread: CGFloat = (phase == 0 ? CGFloat(1 - e) * size.width * 0.35 : CGFloat(2.5 + sin(timeMs / 180.0) * 1.5)) * k
            let alpha: Double = phase == 0 ? Double(p) : 1
            for i in 0..<n {
                let dir: CGFloat = i < n / 2 ? -1 : 1
                dc(i, dx: dir * spread - 3 * k, alpha: alpha * 0.7, color: cyan)
                dc(i, dx: dir * spread + 3 * k, alpha: alpha * 0.7, color: pink)
                dc(i, dx: dir * spread, alpha: alpha)
            }
        case 3:
            for i in 0..<n {
                let delay = Float(i) / Float(n) * 0.5
                if phase == 0 {
                    let lp = min(1, max(0, (p - delay) / 0.5))
                    let e = easeOutBack(lp)
                    let s = 1 - (1 - CGFloat(0.3 + 0.7 * e)) * k
                    dc(i, alpha: Double(lp), sx: s, sy: s, glow: cyan, glowR: 16 * k)
                } else {
                    dc(i, dy: CGFloat(sin(holdT * 3 * Float.pi + Float(i) * 0.5) * 2) * k, glow: cyan, glowR: 12 * k)
                }
            }
            let bubbles = min(32, max(6, Int(14 * k)))
            let left = placed.map { $0.x }.min() ?? 0
            let right = placed.map { $0.x + $0.w }.max() ?? 1
            let total = max(1, right - left)
            for b in 0..<bubbles {
                let seed = Float((b * 7919) % 100) / 100
                let life = (Float(timeMs / 1000) * (0.25 + seed * 0.3) + seed).truncatingRemainder(dividingBy: 1)
                let bx = left + CGFloat((b * 37) % 100) / 100 * total + CGFloat(sin(life * 6 + Float(b)) * 6)
                let by = rowCenterY(rows - 1) + textSize * 1.2 - CGFloat(life) * textSize * 3
                let rr = textSize * CGFloat(0.05 + seed * 0.09) * k
                let a = Double(1 - life) * (phase == 0 ? Double(p) : 1)
                ctx.stroke(Path(ellipseIn: CGRect(x: bx - rr, y: by - rr, width: rr * 2, height: rr * 2)), with: .color(cyan.opacity(a * 0.55)), lineWidth: 2)
                let hr = rr * 0.35
                let hp = CGPoint(x: bx - rr * 0.3, y: by - rr * 0.3)
                ctx.fill(Path(ellipseIn: CGRect(x: hp.x - hr, y: hp.y - hr, width: hr * 2, height: hr * 2)), with: .color(Color.white.opacity(a * 0.35)))
            }
        case 4:
            let chars = text.map { String($0) }
            let split = chars.firstIndex(of: "？").map { $0 + 1 } ?? n / 2
            for i in 0..<n {
                let leftPart = i < split
                let dir: CGFloat = leftPart ? -1 : 1
                if phase == 0 {
                    let e = CGFloat(k > 1.05 ? easeOutBack(p) : easeOutCubic(p))
                    let dx = min(size.width * 0.48, max(-size.width * 0.48, dir * (1 - e) * size.width * 0.6 * k))
                    dc(i, dx: dx, alpha: Double(p))
                } else {
                    dc(i, glow: leftPart ? pink : cyan, glowR: 10)
                }
            }
        default:
            let spacing: CGFloat = phase == 0 ? CGFloat(1 - easeOutCubic(p)) * textSize * 0.9 * k : 0
            let sy0: CGFloat = phase == 0 ? CGFloat(0.4 + 0.6 * easeOutBack(p)) : 1
            let sy = min(2.2, max(0.15, 1 - (1 - sy0) * k))
            let alpha: Double = phase == 0 ? Double(p) : 1
            let mid = CGFloat(n - 1) / 2
            for i in 0..<n {
                let dx = min(size.width * 0.45, max(-size.width * 0.45, (CGFloat(i) - mid) * spacing))
                dc(i, dx: dx, alpha: alpha, sy: sy, glow: purple, glowR: 16 * k)
            }
        }
    }
}
