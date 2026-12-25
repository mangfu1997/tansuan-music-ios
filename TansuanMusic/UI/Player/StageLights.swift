import SwiftUI
import UIKit

/// 体积光纹理模板（与安卓 BeamTemplate 一致）：边缘羽化，无硬边三角形
enum BeamTemplate {
    static let tw = 128
    static let th = 256
    static let w0: Float = 0.020
    static let w1: Float = 0.36
    static let peak: Float = 0.84

    static let data: (inten: [Float], white: [Float]) = build()

    static func smooth(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
        let t = min(1, max(0, (x - e0) / (e1 - e0)))
        return t * t * (3 - 2 * t)
    }

    static func build() -> ([Float], [Float]) {
        var inten = [Float](repeating: 0, count: tw * th)
        var white = [Float](repeating: 0, count: tw * th)
        var seed: UInt64 = 20261224
        func rnd() -> Float {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Float(seed >> 40) / Float(1 << 24)
        }
        for j in 0..<th {
            let v = (Float(j) + 0.5) / Float(th)
            let half = w0 + (w1 - w0) * v
            let lon = pow(1 / (1 + 2.4 * v), 1.15)
            let fade = pow(smooth(1, 0, v), 1.4)
            let tv = smooth(1, 0, v / 0.16)
            for i in 0..<tw {
                let x = (Float(i) + 0.5) / Float(tw)
                let u = abs(x - 0.5) / half
                let lat = 0.62 * exp(-4.8 * u * u) + 0.38 * exp(-1.65 * u * u)
                let env = smooth(1, 0.55, u)
                var a = peak * lat * env * lon * fade
                if a > 0.002 { a += (rnd() - 0.5) * (0.9 / 255) }
                inten[j * tw + i] = min(1, max(0, a))
                white[j * tw + i] = 0.55 * tv * smooth(1, 0, u / 0.50)
            }
        }
        return (inten, white)
    }
}

final class BeamTintCache {
    static let shared = BeamTintCache()
    private var cache: [Int: Image] = [:]

    func image(hueQ: Int, brightQ: Int) -> Image? {
        let key = hueQ * 100 + brightQ
        if let c = cache[key] { return c }
        guard let cg = tint(hue: Float(hueQ * 6), bright: Float(brightQ) / 10) else { return nil }
        let img = Image(decorative: cg, scale: 1)
        if cache.count > 80 { cache.removeAll() }
        cache[key] = img
        return img
    }

    private func tint(hue: Float, bright: Float) -> CGImage? {
        let col = UIColor(Color.hsv(Double(hue), 236.0 / 255.0, 1.0))
        var r0: CGFloat = 0, g0: CGFloat = 0, b0: CGFloat = 0, a0: CGFloat = 0
        col.getRed(&r0, green: &g0, blue: &b0, alpha: &a0)
        let tw = BeamTemplate.tw
        let th = BeamTemplate.th
        let bf = min(3.2, max(0.4, bright))
        var px = [UInt8](repeating: 0, count: tw * th * 4)
        let t = BeamTemplate.data
        for k in 0..<(tw * th) {
            let a = min(1, max(0, t.inten[k] * bf))
            let wh = t.white[k]
            let r = (Float(r0) + (1 - Float(r0)) * wh) * a
            let g = (Float(g0) + (1 - Float(g0)) * wh) * a
            let b = (Float(b0) + (1 - Float(b0)) * wh) * a
            // premultiplied
            px[k * 4] = UInt8(min(255, max(0, r * 255)))
            px[k * 4 + 1] = UInt8(min(255, max(0, g * 255)))
            px[k * 4 + 2] = UInt8(min(255, max(0, b * 255)))
            px[k * 4 + 3] = UInt8(min(255, max(0, a * 255)))
        }
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: tw, height: th, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: tw * 4,
                       space: cs, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// 酒吧双射灯：顶部双锥柔边羽化光束 + 灯头光晕，随低频和音乐能量柔和脉动
struct StageLights: View {
    var widthMul: Double = 1
    var lengthMul: Double = 1
    var brightMul: Double = 1

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                let clock = Float(tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100000))
                AudioEnergyBus.shared.decayIfStale()
                StageLightsPainter.draw(ctx: ctx, size: size, clock: clock,
                                        widthMul: Float(widthMul), lengthMul: Float(lengthMul), brightMul: Float(brightMul))
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

enum StageLightsPainter {
    static func draw(ctx: GraphicsContext, size: CGSize, clock: Float, widthMul: Float, lengthMul: Float, brightMul: Float) {
        let w = Float(size.width)
        let h = Float(size.height)
        let bus = AudioEnergyBus.shared
        let playing = bus.hasSignal
        let energy = playing ? min(1, max(0, bus.beat)) : 0
        let bass = playing ? min(1, max(0, bus.bass)) : 0
        let speed: Float = playing ? 1 : 0.55
        let ts = clock * speed
        let pulse = 0.86 + 0.14 * sin(clock * 1.3)
        var bright = playing ? pulse * (1 + 0.28 * energy + 0.12 * bass) : pulse * 0.92
        bright = min(3.2, max(0.4, bright * 1.45 * 1.35 * brightMul))
        let hueL = (clock * 11).truncatingRemainder(dividingBy: 360)
        let hueR = (hueL + 132).truncatingRemainder(dividingBy: 360)
        var angL = 45 + 19 * sin(ts * 0.47) + 6.5 * sin(ts * 1.13 + 1.7)
        var angR = -45 + 19 * sin(ts * 0.39 + 2.1) + 6.5 * sin(ts * 0.97 + 0.4)
        angL = min(72, max(18, angL))
        angR = min(-18, max(-72, angR))
        let scale = min(1.8, max(1, min(w, h) / 640))
        let lxL = w * 0.055
        let lxR = w - max(w * 0.055, 24 * scale)
        drawBeam(ctx, lxL, angL, hueL, w, h, scale, bright, widthMul, lengthMul)
        drawBeam(ctx, lxR, angR, hueR, w, h, scale, bright, widthMul, lengthMul)
        drawLamp(ctx, lxL, angL, hueL, scale, bright)
        drawLamp(ctx, lxR, angR, hueR, scale, bright)
    }

    static func drawBeam(_ context: GraphicsContext, _ lx: Float, _ ang: Float, _ hue: Float, _ w: Float, _ h: Float, _ scale: Float,
                         _ bright: Float, _ widthMul: Float, _ lengthMul: Float) {
        let pivotY = 15 * scale
        let lensY = 17.6 * scale
        let lensR = 9.6 * scale
        let rad = ang * Float.pi / 180
        let dx = sin(rad)
        let dy = cos(rad)
        let lensCx = lx + lensY * dx
        let lensCy = pivotY + lensY * dy
        var length = (h * 1.14 - lensCy) / max(0.2, dy)
        if dx > 0.01 { length = min(length, (w - lensCx + 40) / dx) }
        else if dx < -0.01 { length = min(length, (lensCx + 40) / -dx) }
        length = max(h * 1.05, length) * lengthMul
        var destW = (lensR * 0.96) / BeamTemplate.w0
        let spread = max(1, (length * 0.34) / max(1, destW * BeamTemplate.w1))
        destW *= spread * 1.3 * widthMul
        let hq = Int(((hue.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360) / 6)
        let bq = Int(bright * 10)
        if let img = BeamTintCache.shared.image(hueQ: hq, brightQ: bq) {
            var c = context
            c.blendMode = .plusLighter
            c.translateBy(x: CGFloat(lx), y: CGFloat(pivotY))
            c.rotate(by: .degrees(Double(-ang)))
            c.draw(img, in: CGRect(x: CGFloat(-destW / 2), y: CGFloat(lensY), width: CGFloat(max(1, destW)), height: CGFloat(max(1, length))))
        }
        let col = Color.hsv(Double(hue.truncatingRemainder(dividingBy: 360)), 236.0 / 255.0, 1)
        var g = context
        g.blendMode = .plusLighter
        let gr = CGFloat(lensR * 3.8)
        let center = CGPoint(x: CGFloat(lensCx), y: CGFloat(lensCy))
        let grad = Gradient(colors: [Color.white.opacity(0.62), col.opacity(0.45), Color.clear])
        g.fill(Path(ellipseIn: CGRect(x: center.x - gr, y: center.y - gr, width: gr * 2, height: gr * 2)),
               with: .radialGradient(grad, center: center, startRadius: 0, endRadius: gr))
    }

    static func drawLamp(_ ctx: GraphicsContext, _ lx: Float, _ ang: Float, _ hue: Float, _ s: Float, _ bright: Float) {
        let col = Color.hsv(Double(hue.truncatingRemainder(dividingBy: 360)), 236.0 / 255.0, 1)
        let lxf = CGFloat(lx)
        let sf = CGFloat(s)
        ctx.fill(Path(roundedRect: CGRect(x: lxf - 15 * sf, y: -3 * sf, width: 30 * sf, height: 9 * sf), cornerRadius: 2 * sf),
                 with: .color(Color(hex: 0xFF2A3140)))
        let pivotY = 15 * sf
        for sx in [lxf - 12 * sf, lxf + 12 * sf] {
            var p = Path()
            p.move(to: CGPoint(x: sx, y: 6 * sf))
            p.addLine(to: CGPoint(x: sx, y: pivotY))
            ctx.stroke(p, with: .color(Color(hex: 0xFF3B4354)), style: StrokeStyle(lineWidth: 3.2 * sf, lineCap: .round))
        }
        var bar = Path()
        bar.move(to: CGPoint(x: lxf - 12 * sf, y: 6.5 * sf))
        bar.addLine(to: CGPoint(x: lxf + 12 * sf, y: 6.5 * sf))
        ctx.stroke(bar, with: .color(Color(hex: 0xFF4B5466)), style: StrokeStyle(lineWidth: 3 * sf, lineCap: .round))
        var c = ctx
        c.translateBy(x: lxf, y: pivotY)
        c.rotate(by: .degrees(Double(-ang)))
        c.fill(Path(roundedRect: CGRect(x: -11 * sf, y: -9 * sf, width: 22 * sf, height: 26 * sf), cornerRadius: 4 * sf),
               with: .color(Color(hex: 0xFF232936)))
        let ly = 17.6 * sf
        let r1 = 8.2 * sf
        c.fill(Path(ellipseIn: CGRect(x: -r1, y: ly - r1, width: r1 * 2, height: r1 * 2)), with: .color(col.opacity(0.95)))
        var c2 = c
        c2.blendMode = .plusLighter
        let r2 = 3.4 * sf
        c2.fill(Path(ellipseIn: CGRect(x: -r2, y: ly - r2, width: r2 * 2, height: r2 * 2)),
                with: .color(Color.white.opacity(Double(min(0.9, 0.55 * bright)))))
    }
}
