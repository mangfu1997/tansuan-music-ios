import SwiftUI
import UIKit

let SLOGAN = "碳酸Music，累了困了？来点碳酸！"

func easeOutBack(_ t: Float) -> Float {
    let c1: Float = 1.70158
    let c3 = c1 + 1
    let x = t - 1
    return 1 + c3 * x * x * x + c1 * x * x
}
func easeOutCubic(_ t: Float) -> Float { 1 - (1 - t) * (1 - t) * (1 - t) }
func easeInCubic(_ t: Float) -> Float { t * t * t }

/// 逐字绘制器：按字符测量宽度并支持位移 / 缩放 / 透明度 / 发光 / 卡拉OK 高亮裁剪
struct GlyphPainter {
    var ctx: GraphicsContext?
    var font: Font
    var uiFont: UIFont
    var chars: [String]
    var widths: [CGFloat]

    init(ctx: GraphicsContext?, fontSize: CGFloat, text: String) {
        self.ctx = ctx
        self.uiFont = UIFont.systemFont(ofSize: fontSize, weight: .medium)
        self.font = .system(size: fontSize, weight: .medium)
        let cs = text.map { String($0) }
        let f = UIFont.systemFont(ofSize: fontSize, weight: .medium)
        self.chars = cs
        self.widths = cs.map { ($0 as NSString).size(withAttributes: [.font: f]).width }
    }

    /// 在 (x, centerY) 处绘制第 i 个字（x 为字左边缘）
    func draw(_ i: Int, x: CGFloat, centerY: CGFloat, dx: CGFloat = 0, dy: CGFloat = 0, alpha: Double = 1,
              color: Color, scaleX: CGFloat = 1, scaleY: CGFloat = 1, glow: Color? = nil, glowR: CGFloat = 0,
              karaokeFrac: Double = 0, hi: Color = .white) {
        if alpha <= 0.01 || i >= chars.count { return }
        let w = widths[i]
        let cx = x + w / 2 + dx
        let cy = centerY + dy
        guard var g = ctx else { return }
        g.translateBy(x: cx, y: cy)
        g.scaleBy(x: scaleX, y: scaleY)
        g.translateBy(x: -cx, y: -cy)
        g.opacity = min(1, max(0, alpha))
        let resolved = g.resolve(Text(chars[i]).font(font).foregroundColor(color))
        let pt = CGPoint(x: x + dx, y: cy)
        if let glow = glow, glowR > 0 {
            var gg = g
            gg.addFilter(.shadow(color: glow.opacity(0.9), radius: glowR))
            gg.draw(resolved, at: pt, anchor: .leading)
        }
        g.draw(resolved, at: pt, anchor: .leading)
        if karaokeFrac > 0 {
            var k = g
            let fh = uiFont.lineHeight
            k.clip(to: Path(CGRect(x: x + dx - 2, y: cy - fh * 0.75, width: w * CGFloat(min(1, karaokeFrac)) + 3, height: fh * 1.5)))
            let hiText = k.resolve(Text(chars[i]).font(font).foregroundColor(hi))
            if let glow = glow, glowR > 0 {
                var kk = k
                kk.addFilter(.shadow(color: glow.opacity(0.9), radius: glowR))
                kk.draw(hiText, at: pt, anchor: .leading)
            }
            k.draw(hiText, at: pt, anchor: .leading)
        }
    }
}

/// 无歌词 / 歌词加载中：6 套入场出场动画轮播标语
struct SloganCarousel: View {
    var active: Bool = true
    @State private var start = Date()

    private let inMs = 900.0
    private let holdMs = 2600.0
    private let outMs = 800.0
    private let gapMs = 1100.0

    var body: some View {
        TimelineView(.animation(paused: !active)) { tl in
            Canvas { ctx, size in
                let timeMs = tl.date.timeIntervalSince(start) * 1000
                let cycle = inMs + holdMs + outMs + gapMs
                let cycleIdx = Int(timeMs / cycle)
                let style = cycleIdx % 6
                let t = timeMs.truncatingRemainder(dividingBy: cycle)
                if t > inMs + holdMs + outMs { return }
                let phase: Int
                let p: Double
                let holdT: Double
                if t < inMs { phase = 0; p = t / inMs; holdT = 0 }
                else if t < inMs + holdMs { phase = 1; p = 1; holdT = (t - inMs) / holdMs }
                else { phase = 2; p = (t - inMs - holdMs) / outMs; holdT = 1 }
                SloganPainter.draw(ctx: ctx, size: size, style: style, phase: phase,
                                   p: Float(min(1, max(0, p))), holdT: Float(holdT), timeMs: timeMs)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 120)
        .allowsHitTesting(false)
    }
}

enum SloganPainter {
    static func draw(ctx: GraphicsContext, size: CGSize, style: Int, phase: Int, p: Float, holdT: Float, timeMs: Double) {
        var textSize = size.width / 13.5
        var gp = GlyphPainter(ctx: ctx, fontSize: textSize, text: SLOGAN)
        var total = gp.widths.reduce(0, +)
        if total > size.width * 0.92 && total > 0 {
            textSize *= size.width * 0.92 / total
            gp = GlyphPainter(ctx: ctx, fontSize: textSize, text: SLOGAN)
            total = gp.widths.reduce(0, +)
        }
        let cy = size.height / 2
        let startX = (size.width - total) / 2
        var xs: [CGFloat] = []
        var acc = startX
        for w in gp.widths { xs.append(acc); acc += w }
        let n = gp.chars.count
        let cyan = Color(hex: 0xFF35E0FF)
        let pink = Color(hex: 0xFFFF5FD2)
        let purple = Color(hex: 0xFFB388FF)

        func dc(_ i: Int, dx: CGFloat = 0, dy: CGFloat = 0, alpha: Double = 1, color: Color = .white,
                sx: CGFloat = 1, sy: CGFloat = 1, glow: Color? = nil, glowR: CGFloat = 0) {
            gp.draw(i, x: xs[i], centerY: cy, dx: dx, dy: dy, alpha: alpha, color: color, scaleX: sx, scaleY: sy, glow: glow, glowR: glowR)
        }

        switch style {
        case 0: // 逐字波浪
            for i in 0..<n {
                let delay = Float(i) / Float(n) * 0.55
                if phase == 0 {
                    let lp = min(1, max(0, (p - delay) / 0.45))
                    let e = easeOutBack(lp)
                    dc(i, dy: CGFloat((1 - e) * Float(textSize) * 1.4), alpha: Double(lp), glow: pink, glowR: 10)
                } else if phase == 1 {
                    let wave = sin(holdT * 4 * Float.pi + Float(i) * 0.6) * Float(textSize) * 0.06
                    dc(i, dy: CGFloat(wave), glow: purple, glowR: 8)
                } else {
                    let lp = min(1, max(0, (p - delay) / 0.45))
                    dc(i, dy: CGFloat(-easeInCubic(lp) * Float(textSize) * 1.6), alpha: Double(1 - lp))
                }
            }
        case 1: // 霓虹流光
            let reveal: Float = phase == 0 ? easeOutCubic(p) : (phase == 2 ? 1 - easeInCubic(p) : 1)
            let left = phase == 2 ? startX + total * CGFloat(easeInCubic(p)) : startX
            let right = startX + total * CGFloat(reveal)
            var c = ctx
            c.clip(to: Path(CGRect(x: left, y: 0, width: max(0, right - left), height: size.height)))
            var gp2 = gp
            gp2.ctx = c
            for i in 0..<n {
                gp2.draw(i, x: xs[i], centerY: cy, color: .white, glow: i % 2 == 0 ? cyan : pink, glowR: 18)
            }
            if phase == 1 {
                let sx = startX - total * 0.3 + CGFloat(holdT) * total * 1.6
                var c2 = ctx
                c2.clip(to: Path(CGRect(x: sx, y: 0, width: total * 0.18, height: size.height)))
                var gp3 = gp
                gp3.ctx = c2
                for i in 0..<n { gp3.draw(i, x: xs[i], centerY: cy, color: cyan, glow: .white, glowR: 14) }
            } else {
                let edge = phase == 0 ? right : left
                var line = Path()
                line.move(to: CGPoint(x: edge, y: cy - textSize))
                line.addLine(to: CGPoint(x: edge, y: cy + textSize))
                ctx.stroke(line, with: .linearGradient(Gradient(colors: [.clear, cyan, .clear]),
                                                       startPoint: CGPoint(x: edge, y: cy - textSize), endPoint: CGPoint(x: edge, y: cy + textSize)), lineWidth: 3)
            }
        case 2: // 赛博色散
            let e = phase == 0 ? easeOutBack(p) : 1
            let spread: CGFloat = phase == 0 ? CGFloat((1 - e)) * size.width * 0.35 : (phase == 2 ? CGFloat(easeInCubic(p)) * size.width * 0.4 : CGFloat(2.5 + sin(timeMs / 180.0) * 1.5))
            let alpha: Double = phase == 0 ? Double(p) : (phase == 2 ? Double(1 - p) : 1)
            let grow: CGFloat = phase == 2 ? 1 + CGFloat(p) * 0.15 : 1
            for i in 0..<n {
                let dir: CGFloat = i < n / 2 ? -1 : 1
                dc(i, dx: dir * spread - 3, alpha: alpha * 0.7, color: cyan, sx: grow, sy: grow)
                dc(i, dx: dir * spread + 3, alpha: alpha * 0.7, color: pink, sx: grow, sy: grow)
                dc(i, dx: dir * spread, alpha: alpha, sx: grow, sy: grow)
            }
        case 3: // 碳酸气泡
            for i in 0..<n {
                let delay = Float(i) / Float(n) * 0.5
                if phase == 0 {
                    let lp = min(1, max(0, (p - delay) / 0.5))
                    let e = CGFloat(0.3 + 0.7 * easeOutBack(lp))
                    dc(i, alpha: Double(lp), sx: e, sy: e, glow: cyan, glowR: 16)
                } else if phase == 1 {
                    dc(i, dy: CGFloat(sin(holdT * 3 * Float.pi + Float(i) * 0.5) * 2), glow: cyan, glowR: 12)
                } else {
                    let lp = min(1, max(0, (p - delay) / 0.5))
                    dc(i, dy: CGFloat(-lp * Float(textSize) * 1.8), alpha: Double(1 - lp), glow: cyan, glowR: 10)
                }
            }
            for b in 0..<14 {
                let seed = Float((b * 7919) % 100) / 100
                let life = (Float(timeMs / 1000) * (0.25 + seed * 0.3) + seed).truncatingRemainder(dividingBy: 1)
                let bx = startX + CGFloat((b * 37) % 100) / 100 * total + CGFloat(sin(life * 6 + Float(b)) * 6)
                let by = cy + textSize * 1.2 - CGFloat(life) * textSize * 3
                let r = textSize * CGFloat(0.05 + seed * 0.09) * (phase == 2 ? 1.4 : 1)
                let a = Double(1 - life) * (phase == 0 ? Double(p) : (phase == 2 ? 1 - Double(p) * 0.5 : 1))
                ctx.stroke(Path(ellipseIn: CGRect(x: bx - r, y: by - r, width: r * 2, height: r * 2)), with: .color(cyan.opacity(a * 0.55)), lineWidth: 2)
                let hr = r * 0.35
                let hpt = CGPoint(x: bx - r * 0.3, y: by - r * 0.3)
                ctx.fill(Path(ellipseIn: CGRect(x: hpt.x - hr, y: hpt.y - hr, width: hr * 2, height: hr * 2)), with: .color(Color.white.opacity(a * 0.35)))
            }
        case 4: // 左右对撞
            let split = gp.chars.firstIndex(of: "？").map { $0 + 1 } ?? n / 2
            for i in 0..<n {
                let leftPart = i < split
                let dir: CGFloat = leftPart ? -1 : 1
                switch phase {
                case 0:
                    let e = CGFloat(easeOutCubic(p))
                    dc(i, dx: dir * (1 - e) * size.width * 0.6, alpha: Double(p))
                case 1:
                    dc(i, glow: leftPart ? pink : cyan, glowR: 10)
                default:
                    let e = CGFloat(easeInCubic(p))
                    dc(i, dx: dir * e * size.width * 0.6, dy: (leftPart ? -1 : 1) * e * textSize * 0.6, alpha: Double(1 - p))
                }
            }
        default: // 字距收缩
            let spacing: CGFloat
            switch phase {
            case 0: spacing = CGFloat(1 - easeOutCubic(p)) * textSize * 0.9
            case 2: spacing = CGFloat(easeInCubic(p)) * textSize * 1.1
            default: spacing = 0
            }
            let sy: CGFloat = phase == 0 ? CGFloat(0.4 + 0.6 * easeOutBack(p)) : 1
            let alpha: Double = phase == 0 ? Double(p) : (phase == 2 ? Double(1 - p) : 1)
            let mid = CGFloat(n - 1) / 2
            for i in 0..<n {
                dc(i, dx: (CGFloat(i) - mid) * spacing, alpha: alpha, sy: sy, glow: purple, glowR: 16)
            }
        }
    }
}
