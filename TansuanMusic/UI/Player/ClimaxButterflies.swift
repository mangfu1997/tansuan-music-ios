import SwiftUI

/// 简单可复现随机数
struct BFRandom {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Float {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Float(state >> 40) / Float(1 << 24)
    }
    mutating func int(_ n: Int) -> Int { min(n - 1, Int(next() * Float(n))) }
}

final class BFFly {
    let idx: Int
    var palette: String
    var depth: Float
    let side: Float
    let pattern: Int
    let phase: Float
    var speed: Float = 0
    var flapHz: Float = 0
    var flapPhase: Float
    var hueOff: Float
    let delay: Float
    var age: Float = 0
    var x: Float = 0, y: Float = 0, px: Float = 0, py: Float = 0
    var heading: Float = -90
    var bank: Float = 0
    var alpha: Float = 0
    var state = "wait"
    var enterT: Float = 0
    var leaveT: Float = 0
    var sx: Float = 0, sy: Float = 0, ex: Float = 0, ey: Float = 0
    var emitAcc: Float = 0

    init(_ idx: Int, _ count: Int, _ rng: inout BFRandom) {
        self.idx = idx
        let palettes = ["cyber_blue", "gold_pink", "prism_rainbow"]
        palette = palettes[idx % 3]
        var d = min(1, max(0, Float(idx) / Float(max(1, count - 1))))
        side = idx % 2 == 0 ? -1 : 1
        pattern = idx % 3
        phase = rng.next() * 2 * Float.pi
        flapPhase = rng.next() * 14
        hueOff = rng.next()
        delay = Float(idx) * 0.28 + rng.next() * 0.15
        d = min(1, max(0, d + rng.next() * 0.16 - 0.08))
        depth = d
        speed = (0.55 + rng.next() * 0.30) * (0.85 + 0.3 * d)
        flapHz = (5.5 + rng.next() * 3) * (1.1 - 0.2 * d)
    }

    func sizePx(_ h: Float) -> Float {
        let base = min(96, max(40, h * 0.078))
        return base * (0.60 + 0.58 * depth)
    }
}

struct BFDust {
    var x: Float, y: Float, vx: Float, vy: Float
    let life0: Float
    var life: Float
    let size: Float
    let color: Color
    let star: Bool
    var rot: Float
    let spin: Float
    let depth: Float
}

/// 高潮蝶舞：只在实时能量判定进入高潮后出现
final class ButterflySwarm: ObservableObject {
    let detector = ClimaxDetector()
    var flies: [BFFly] = []
    var parts: [BFDust] = []
    var rng = BFRandom(seed: 20261224)
    var clock: Float = 0
    var lastDate: Date? = nil
    var track = ""
    var swarmActive = false
    var swarmW: Float = 390
    var swarmH: Float = 844

    func step(date: Date, hub: PlayerHub, size: CGSize) {
        if size.width > 1 { swarmW = Float(size.width); swarmH = Float(size.height) }
        var dt: Float = 1.0 / 60.0
        if let l = lastDate { dt = Float(min(0.05, max(0, date.timeIntervalSince(l)))) }
        lastDate = date
        clock += dt
        let id = hub.current?.id ?? ""
        if id != track {
            track = id
            detector.reset()
            for f in flies where f.state == "wait" || f.state == "enter" || f.state == "fly" {
                startLeave(f, swarmW, swarmH)
            }
        }
        let bus = AudioEnergyBus.shared
        bus.decayIfStale()
        let playing = hub.isPlaying
        let real = bus.hasSignal || bus.energy > 0.01
        let climax = detector.update(dt: dt, playing: playing, energy: bus.energy, realSpectrum: real && playing,
                                     positionMs: hub.positionMs, durationMs: hub.durationMs)
        stepSwarm(dt, clock, climax && playing)
    }

    func startLeave(_ b: BFFly, _ w: Float, _ h: Float) {
        if b.state == "leave" || b.state == "gone" { return }
        if b.state == "wait" { b.state = "gone"; return }
        b.state = "leave"
        b.leaveT = 0
        b.sx = b.x; b.sy = b.y
        let dl = b.x; let dr = w - b.x; let dt = b.y
        let m = min(dl, min(dr, dt))
        let s = b.sizePx(h)
        if m == dt && dt < h * 0.35 {
            b.ex = b.x + (rng.next() - 0.5) * 0.2 * w; b.ey = -s * 2.2
        } else if dl < dr {
            b.ex = -s * 2.2; b.ey = b.y - h * (0.05 + rng.next() * 0.20)
        } else {
            b.ex = w + s * 2.2; b.ey = b.y - h * (0.05 + rng.next() * 0.20)
        }
    }

    func startEnter(_ b: BFFly, _ w: Float, _ h: Float, _ t: Float) {
        b.state = "enter"
        b.enterT = 0
        let (tx, ty) = target(b, t, w, h)
        let s = b.sizePx(h)
        let edge = rng.next()
        if edge < 0.4 {
            b.sx = -s * 2; b.sy = ty + (rng.next() - 0.5) * 0.3 * h
        } else if edge < 0.8 {
            b.sx = w + s * 2; b.sy = ty + (rng.next() - 0.5) * 0.3 * h
        } else {
            b.sx = tx + (rng.next() - 0.5) * 0.2 * w; b.sy = -s * 2
        }
        b.x = b.sx; b.y = b.sy; b.px = b.sx; b.py = b.sy
    }

    func avoidX(_ b: BFFly, _ x: Float, _ y: Float, _ w: Float, _ h: Float) -> Float {
        let cy = h * 0.48
        let vy = abs(y - cy) / max(1, h)
        let strength: Float = vy < 0.12 ? 1 : max(0.45, 1 - (vy - 0.12) * 1.6)
        let halfW = w * (0.20 + 0.10 * strength) + b.sizePx(h) * 0.9
        let dx = x - w * 0.5
        if abs(dx) < halfW {
            let tgt: Float = dx >= 0 ? halfW : -halfW
            return x + (tgt - dx) * (0.55 + 0.45 * strength)
        }
        return x
    }

    func target(_ b: BFFly, _ t: Float, _ w: Float, _ h: Float) -> (Float, Float) {
        let tt = t * b.speed + b.phase
        let cxSide = w * (0.5 + b.side * 0.33)
        var x: Float
        var y: Float
        switch b.pattern {
        case 0:
            let band: Float = (b.idx / 2) % 2 == 0 ? 0.20 : 0.80
            x = w * 0.5 + sin(tt * 0.55) * w * 0.44
            y = h * band + sin(tt * 1.1 + b.phase) * h * 0.10 + cos(tt * 0.37) * h * 0.05
        case 1:
            x = cxSide + sin(tt * 0.9) * w * 0.13
            y = h * 0.50 + sin(tt * 1.8) * h * 0.30
        default:
            x = cxSide + cos(tt * 0.8) * w * 0.12
            y = h * 0.50 + sin(tt * 0.8) * h * 0.26 + sin(tt * 0.23) * h * 0.06
        }
        x = avoidX(b, x, y, w, h)
        x += sin(t * 3.1 + b.phase) * w * 0.006
        y += sin(t * 4.3 + b.phase * 1.7) * h * 0.012
        return (x, y)
    }

    static func ease(_ t: Float) -> Float {
        let k = min(1, max(0, t))
        return k * k * (3 - 2 * k)
    }

    func stepSwarm(_ dt: Float, _ t: Float, _ want: Bool) {
        let w = swarmW
        let h = swarmH
        if want && !swarmActive {
            swarmActive = true
            let alive = flies.filter { $0.state != "leave" && $0.state != "gone" }
            if alive.count < 6 {
                let leaving = flies.filter { $0.state == "leave" }
                var fresh: [BFFly] = []
                for i in 0..<6 { fresh.append(BFFly(i, 6, &rng)) }
                flies = alive + Array(fresh.dropFirst(alive.count)) + leaving
            }
            for f in flies where f.state == "leave" { f.state = "fly" }
        } else if !want && swarmActive {
            swarmActive = false
            for f in flies { startLeave(f, w, h) }
        }

        for b in flies {
            if b.state == "gone" { continue }
            b.age += dt
            b.px = b.x; b.py = b.y
            if b.state == "wait" {
                if b.age >= b.delay { startEnter(b, w, h, t) }
                continue
            }
            let (tx, ty) = target(b, t, w, h)
            switch b.state {
            case "enter":
                b.enterT += dt
                let k = ButterflySwarm.ease(b.enterT / 1.6)
                let cx = (b.sx + tx) * 0.5 + (ty - b.sy) * 0.15
                let cy = (b.sy + ty) * 0.5 - (tx - b.sx) * 0.15
                let u = 1 - k
                b.x = u * u * b.sx + 2 * u * k * cx + k * k * tx
                b.y = u * u * b.sy + 2 * u * k * cy + k * k * ty
                b.alpha = min(1, b.enterT / 0.7)
                if k >= 1 { b.state = "fly" }
            case "fly":
                let kk = 1 - exp(-6 * dt)
                b.x += (tx - b.x) * kk
                b.y += (ty - b.y) * kk
                b.alpha = min(1, b.alpha + dt * 2)
            case "leave":
                b.leaveT += dt
                let k = b.leaveT / 1.5
                let ke = min(1, k * k)
                let cx = (b.sx + b.ex) * 0.5
                let cy = min(b.sy, b.ey) - h * 0.08
                let u = 1 - ke
                b.x = u * u * b.sx + 2 * u * ke * cx + ke * ke * b.ex
                b.y = u * u * b.sy + 2 * u * ke * cy + ke * ke * b.ey
                b.alpha = max(0, 1 - max(0, k - 0.45) / 0.55)
                if k >= 1 || b.alpha <= 0 { b.state = "gone"; continue }
            default:
                break
            }
            if b.state == "enter" || b.state == "fly" {
                let ax = avoidX(b, b.x, b.y, w, h)
                b.x += (ax - b.x) * min(1, dt * 3)
            }
            let vx = b.x - b.px
            let vy = b.y - b.py
            if vx * vx + vy * vy > 1e-4 {
                let targetHead = Float(atan2(Double(vy), Double(vx)) * 180 / Double.pi) + 90
                var d = (targetHead - b.heading + 180).truncatingRemainder(dividingBy: 360) - 180
                if d < -180 { d += 360 }
                b.heading += d * min(1, dt * 4)
                b.bank += (min(28, max(-28, d * 0.6)) - b.bank) * min(1, dt * 3)
            }
            let spd: Float = b.state == "leave" ? 2.2 : 1
            b.flapPhase += dt * b.flapHz * spd
            b.emitAcc += dt * (b.depth > 0.5 ? 26 : 18)
            while b.emitAcc >= 1 {
                b.emitAcc -= 1
                emit(b, h, t)
            }
        }
        flies.removeAll { $0.state == "gone" }
        var i = 0
        while i < parts.count {
            parts[i].life -= dt
            if parts[i].life <= 0 { parts.remove(at: i); continue }
            parts[i].x += parts[i].vx * dt
            parts[i].y += parts[i].vy * dt
            parts[i].vy += 6 * dt
            parts[i].vx *= (1 - 0.6 * dt)
            parts[i].rot += parts[i].spin * dt
            i += 1
        }
    }

    func dustColors(_ palette: String, _ hue: Float) -> [Color] {
        switch palette {
        case "gold_pink": return [Color(hex: 0xFFFDE68A), Color(hex: 0xFFFBBF24), Color(hex: 0xFFF9A8D4), Color(hex: 0xFFFFF7ED)]
        case "prism_rainbow": return (0..<5).map { k in Color.hsv(Double((Float(k) / 5 + hue).truncatingRemainder(dividingBy: 1)) * 360, 0.65, 1) }
        default: return [Color(hex: 0xFF67E8F9), Color(hex: 0xFF60A5FA), Color(hex: 0xFFC084FC), Color(hex: 0xFFE0F2FE)]
        }
    }

    func emit(_ b: BFFly, _ h: Float, _ t: Float) {
        if b.alpha <= 0.05 { return }
        let s = b.sizePx(h)
        let cols = dustColors(b.palette, (t * 0.06 + b.hueOff).truncatingRemainder(dividingBy: 1))
        let col = cols[rng.int(cols.count)]
        let star = rng.next() < 0.28
        let vx = b.x - b.px
        let vy = b.y - b.py
        let life: Float = star ? 0.6 + rng.next() * 0.5 : 0.7 + rng.next() * 0.8
        let size: Float = (star ? 7 + rng.next() * 8 : 2.5 + rng.next() * 4) * (0.7 + 0.5 * b.depth)
        parts.append(BFDust(x: b.x + (rng.next() - 0.5) * 0.36 * s,
                            y: b.y + (0.05 + rng.next() * 0.30) * s,
                            vx: -vx * 6 + (rng.next() - 0.5) * 28,
                            vy: -vy * 6 + rng.next() * 24 - 6,
                            life0: life, life: life, size: size, color: col, star: star,
                            rot: rng.next() * 360, spin: (rng.next() - 0.5) * 240, depth: b.depth))
        while parts.count > 160 { parts.removeFirst() }
    }
}

struct ClimaxButterflies: View {
    @EnvironmentObject var hub: PlayerHub
    @StateObject private var swarm = ButterflySwarm()

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                swarm.step(date: tl.date, hub: hub, size: size)
                ButterflyPainter.draw(ctx: ctx, size: size, swarm: swarm)
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

struct BFPal {
    var glow: Color
    var glow2: Color
    var vein: Color
    var rim: Color
    var body: Color
    var accent: Color
}

enum ButterflyPainter {
    static func circle(_ c: CGPoint, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }

    static func draw(ctx: GraphicsContext, size: CGSize, swarm: ButterflySwarm) {
        let h = Float(size.height)
        for p in swarm.parts {
            let k = min(1, max(0, p.life / p.life0))
            let a = Double(k * k * 0.9) * Double(0.55 + 0.45 * p.depth)
            if a < 0.02 { continue }
            let sz = CGFloat(p.size)
            let c = CGPoint(x: CGFloat(p.x), y: CGFloat(p.y))
            if p.star {
                var g = ctx
                g.translateBy(x: c.x, y: c.y)
                g.rotate(by: .degrees(Double(p.rot)))
                drawStar(&g, .zero, sz, p.color, a)
            } else {
                let grad = Gradient(colors: [Color.white.opacity(a), p.color.opacity(a * 0.75), .clear])
                ctx.fill(circle(c, sz), with: .radialGradient(grad, center: c, startRadius: 0, endRadius: sz))
            }
        }
        for b in swarm.flies.sorted(by: { $0.depth < $1.depth }) {
            if b.state == "wait" || b.state == "gone" || b.alpha <= 0.01 { continue }
            let s = CGFloat(b.sizePx(h))
            let flapT = (b.flapPhase.truncatingRemainder(dividingBy: 14)) / 14
            let flap = CGFloat(pow(0.5 - 0.5 * cos(2 * Float.pi * flapT), 0.6))
            let hue = (swarm.clock * 0.06 + b.hueOff).truncatingRemainder(dividingBy: 1)
            let depthA = 0.62 + 0.38 * b.depth
            let bob = CGFloat(1 + 0.03 * sin(b.flapPhase * Float.pi / 14 * 2))
            var g = ctx
            g.translateBy(x: CGFloat(b.x), y: CGFloat(b.y))
            g.rotate(by: .degrees(Double(b.heading + b.bank * 0.35)))
            g.scaleBy(x: bob, y: bob)
            drawButterfly(&g, s, flap, b.palette, hue, Double(b.alpha * depthA))
        }
    }

    static func drawStar(_ ctx: inout GraphicsContext, _ c: CGPoint, _ sz: CGFloat, _ color: Color, _ a: Double) {
        let grad = Gradient(colors: [Color.white.opacity(a), color.opacity(a * 0.8), .clear])
        ctx.fill(circle(c, sz), with: .radialGradient(grad, center: c, startRadius: 0, endRadius: sz))
        var path = Path()
        let R = sz * 0.92
        let r = sz * 0.13
        for k in 0..<8 {
            let ang = -CGFloat.pi / 2 + CGFloat(k) * CGFloat.pi / 4
            let rad = k % 2 == 0 ? R : r
            let pt = CGPoint(x: c.x + cos(ang) * rad, y: c.y + sin(ang) * rad)
            if k == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        ctx.fill(path, with: .color(Color.white.opacity(a * 0.92)))
    }

    static func frontWing() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0.05, y: -0.30))
        p.addCurve(to: CGPoint(x: 1.30, y: -0.86), control1: CGPoint(x: 0.30, y: -0.78), control2: CGPoint(x: 0.92, y: -1.08))
        p.addCurve(to: CGPoint(x: 1.16, y: -0.16), control1: CGPoint(x: 1.52, y: -0.72), control2: CGPoint(x: 1.40, y: -0.36))
        p.addCurve(to: CGPoint(x: 0.07, y: 0.00), control1: CGPoint(x: 0.92, y: 0.05), control2: CGPoint(x: 0.48, y: 0.10))
        p.closeSubpath()
        return p
    }

    static func hindWing() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0.06, y: -0.02))
        p.addCurve(to: CGPoint(x: 1.08, y: 0.36), control1: CGPoint(x: 0.52, y: -0.02), control2: CGPoint(x: 1.02, y: 0.06))
        p.addCurve(to: CGPoint(x: 0.74, y: 0.92), control1: CGPoint(x: 1.12, y: 0.60), control2: CGPoint(x: 0.92, y: 0.80))
        p.addCurve(to: CGPoint(x: 0.50, y: 1.36), control1: CGPoint(x: 0.70, y: 1.08), control2: CGPoint(x: 0.62, y: 1.26))
        p.addCurve(to: CGPoint(x: 0.36, y: 1.02), control1: CGPoint(x: 0.50, y: 1.18), control2: CGPoint(x: 0.44, y: 1.08))
        p.addCurve(to: CGPoint(x: 0.05, y: 0.24), control1: CGPoint(x: 0.16, y: 0.92), control2: CGPoint(x: 0.06, y: 0.62))
        p.closeSubpath()
        return p
    }

    static func pal(_ name: String, _ hue: Float) -> BFPal {
        switch name {
        case "gold_pink":
            return BFPal(glow: Color(hex: 0xFFF9A8D4), glow2: Color(hex: 0xFFFBBF24), vein: Color(hex: 0xFFFFF8E1),
                         rim: Color(hex: 0xFFFFF3C4), body: Color(hex: 0xFFFFF1F2), accent: Color(hex: 0xFFF472B6))
        case "prism_rainbow":
            let h = Double(hue)
            return BFPal(glow: Color.hsv(((0.52 + h).truncatingRemainder(dividingBy: 1)) * 360, 0.75, 1),
                         glow2: Color.hsv(((0.85 + h).truncatingRemainder(dividingBy: 1)) * 360, 0.7, 1),
                         vein: Color(hex: 0xFFF8FAFC), rim: .white, body: Color(hex: 0xFFF8FAFC),
                         accent: Color.hsv(((0.15 + h).truncatingRemainder(dividingBy: 1)) * 360, 0.6, 1))
        default:
            return BFPal(glow: Color(hex: 0xFF22D3EE), glow2: Color(hex: 0xFFA855F7), vein: Color(hex: 0xFFE0F7FF),
                         rim: Color(hex: 0xFFA5F3FC), body: Color(hex: 0xFFECFEFF), accent: Color(hex: 0xFFA855F7))
        }
    }

    static func wingShading(_ name: String) -> GraphicsContext.Shading {
        switch name {
        case "prism_rainbow":
            return .conicGradient(Gradient(stops: [
                .init(color: Color(hex: 0xD722D3EE), location: 0.00), .init(color: Color(hex: 0xD7A855F7), location: 0.16),
                .init(color: Color(hex: 0xD7EC4899), location: 0.33), .init(color: Color(hex: 0xD7FBBF24), location: 0.50),
                .init(color: Color(hex: 0xD734D399), location: 0.66), .init(color: Color(hex: 0xD73B82F6), location: 0.83),
                .init(color: Color(hex: 0xD722D3EE), location: 1.00),
            ]), center: CGPoint(x: 0.1, y: -0.1))
        case "gold_pink":
            return .linearGradient(Gradient(stops: [
                .init(color: Color(hex: 0xE1FFF7DC), location: 0.00), .init(color: Color(hex: 0xDCFDE68A), location: 0.22),
                .init(color: Color(hex: 0xCDF59E0B), location: 0.48), .init(color: Color(hex: 0xD2F472B6), location: 0.74),
                .init(color: Color(hex: 0xD7FBCFE8), location: 1.00),
            ]), startPoint: CGPoint(x: 0.05, y: 0.1), endPoint: CGPoint(x: 1.35, y: -0.8))
        default:
            return .linearGradient(Gradient(stops: [
                .init(color: Color(hex: 0xDCE0FBFF), location: 0.00), .init(color: Color(hex: 0xD722D3EE), location: 0.22),
                .init(color: Color(hex: 0xCD3B82F6), location: 0.52), .init(color: Color(hex: 0xD2A855F7), location: 0.80),
                .init(color: Color(hex: 0xD7D8B4FE), location: 1.00),
            ]), startPoint: CGPoint(x: 0.05, y: 0.1), endPoint: CGPoint(x: 1.35, y: -0.8))
        }
    }

    static func drawButterfly(_ ctx: inout GraphicsContext, _ s: CGFloat, _ flap: CGFloat, _ palette: String, _ hue: Float, _ alpha: Double) {
        let cols = pal(palette, hue)
        var g = ctx
        g.scaleBy(x: s, y: s)
        drawHalf(&g, flap, palette, cols, alpha)
        var m = g
        m.scaleBy(x: -1, y: 1)
        drawHalf(&m, flap, palette, cols, alpha)

        var body = Path()
        body.move(to: CGPoint(x: 0, y: -0.50))
        body.addCurve(to: CGPoint(x: 0.045, y: 0.18), control1: CGPoint(x: 0.075, y: -0.42), control2: CGPoint(x: 0.07, y: -0.10))
        body.addCurve(to: CGPoint(x: 0, y: 0.74), control1: CGPoint(x: 0.03, y: 0.46), control2: CGPoint(x: 0.02, y: 0.62))
        body.addCurve(to: CGPoint(x: -0.045, y: 0.18), control1: CGPoint(x: -0.02, y: 0.62), control2: CGPoint(x: -0.03, y: 0.46))
        body.addCurve(to: CGPoint(x: 0, y: -0.50), control1: CGPoint(x: -0.07, y: -0.10), control2: CGPoint(x: -0.075, y: -0.42))
        body.closeSubpath()
        var plus = g
        plus.blendMode = .plusLighter
        let bc = CGPoint(x: 0, y: 0.05)
        plus.fill(circle(bc, 0.55), with: .radialGradient(Gradient(colors: [cols.body.opacity(0.47 * alpha), .clear]), center: bc, startRadius: 0, endRadius: 0.55))
        g.fill(body, with: .linearGradient(Gradient(colors: [Color.white.opacity(0.96 * alpha), cols.body.opacity(0.90 * alpha), cols.accent.opacity(0.78 * alpha)]),
                                           startPoint: CGPoint(x: 0, y: -0.5), endPoint: CGPoint(x: 0, y: 0.74)))
        let hc = CGPoint(x: 0, y: -0.54)
        g.fill(circle(hc, 0.065), with: .radialGradient(Gradient(colors: [Color.white.opacity(alpha), cols.body.opacity(0.82 * alpha)]),
                                                       center: CGPoint(x: -0.015, y: -0.55), startRadius: 0, endRadius: 0.09))
        for sgn in [CGFloat(-1), CGFloat(1)] {
            var an = Path()
            an.move(to: CGPoint(x: sgn * 0.02, y: -0.58))
            an.addCurve(to: CGPoint(x: sgn * 0.34, y: -0.90), control1: CGPoint(x: sgn * 0.06, y: -0.78), control2: CGPoint(x: sgn * 0.20, y: -0.92))
            plus.stroke(an, with: .color(cols.vein.opacity(0.27 * alpha)), style: StrokeStyle(lineWidth: 0.05, lineCap: .round))
            g.stroke(an, with: .color(Color.white.opacity(0.82 * alpha)), style: StrokeStyle(lineWidth: 0.016, lineCap: .round))
            let ac = CGPoint(x: sgn * 0.34, y: -0.90)
            plus.fill(circle(ac, 0.07), with: .radialGradient(Gradient(colors: [Color.white.opacity(alpha), cols.accent.opacity(0.67 * alpha), .clear]),
                                                             center: ac, startRadius: 0, endRadius: 0.07))
        }
    }

    static func drawHalf(_ ctx: inout GraphicsContext, _ flap: CGFloat, _ palette: String, _ cols: BFPal, _ alpha: Double) {
        let front = frontWing()
        let hind = hindWing()
        let sx = 0.16 + 0.84 * flap
        let tipLift = (1 - flap) * 0.05
        var g = ctx
        g.scaleBy(x: sx, y: 1 - tipLift)
        var plus = g
        plus.blendMode = .plusLighter
        for path in [front, hind] {
            for (wdt, al) in [(CGFloat(0.30), 22.0), (CGFloat(0.18), 34.0), (CGFloat(0.09), 52.0)] {
                plus.stroke(path, with: .color(cols.glow.opacity(al / 255 * alpha)), style: StrokeStyle(lineWidth: wdt, lineJoin: .round))
            }
            plus.stroke(path, with: .color(cols.glow2.opacity(26.0 / 255 * alpha)), style: StrokeStyle(lineWidth: 0.24, lineJoin: .round))
        }
        let brush = wingShading(palette)
        g.opacity = alpha
        g.fill(front, with: brush, style: FillStyle())
        g.opacity = 0.80 * alpha
        // redraw with opacity applied
        g.fill(hind, with: brush)
        g.opacity = 1

        var clip = g
        var cp = Path()
        cp.addPath(front)
        cp.addPath(hind)
        clip.clip(to: cp)
        var clipPlus = clip
        clipPlus.blendMode = .plusLighter
        let rc = CGPoint(x: 0.18, y: -0.05)
        clipPlus.fill(Path(CGRect(x: -0.2, y: -1.3, width: 2.0, height: 2.9)),
                      with: .radialGradient(Gradient(colors: [Color.white.opacity(0.47 * alpha), Color.white.opacity(0.11 * alpha), .clear]),
                                            center: rc, startRadius: 0, endRadius: 0.95))
        for (rr, al) in [(CGFloat(0.55), 55.0), (CGFloat(0.82), 42.0), (CGFloat(1.08), 32.0)] {
            clip.stroke(circle(CGPoint(x: 0.08, y: -0.02), rr), with: .color(cols.vein.opacity(al / 255 * alpha)), lineWidth: 0.018)
        }
        let veins: [(CGPoint, CGPoint, CGPoint)] = [
            (CGPoint(x: 0.06, y: -0.26), CGPoint(x: 0.62, y: -0.70), CGPoint(x: 1.26, y: -0.84)),
            (CGPoint(x: 0.06, y: -0.22), CGPoint(x: 0.78, y: -0.46), CGPoint(x: 1.36, y: -0.50)),
            (CGPoint(x: 0.06, y: -0.12), CGPoint(x: 0.70, y: -0.16), CGPoint(x: 1.18, y: -0.20)),
            (CGPoint(x: 0.06, y: 0.02), CGPoint(x: 0.62, y: 0.30), CGPoint(x: 1.02, y: 0.40)),
            (CGPoint(x: 0.06, y: 0.06), CGPoint(x: 0.46, y: 0.52), CGPoint(x: 0.70, y: 0.90)),
            (CGPoint(x: 0.05, y: 0.08), CGPoint(x: 0.30, y: 0.56), CGPoint(x: 0.50, y: 1.30)),
        ]
        for (a, b, c) in veins {
            var vp = Path()
            vp.move(to: a)
            vp.addQuadCurve(to: c, control: b)
            clipPlus.stroke(vp, with: .color(cols.vein.opacity(40.0 / 255 * alpha)), style: StrokeStyle(lineWidth: 0.075, lineCap: .round))
            clip.stroke(vp, with: .color(cols.vein.opacity(175.0 / 255 * alpha)), style: StrokeStyle(lineWidth: 0.022, lineCap: .round))
        }
        for (nx, ny, nr) in [(CGFloat(0.98), CGFloat(-0.62), CGFloat(0.055)), (CGFloat(1.05), CGFloat(-0.36), CGFloat(0.04)),
                             (CGFloat(0.80), CGFloat(0.50), CGFloat(0.05)), (CGFloat(0.52), CGFloat(0.78), CGFloat(0.035))] {
            let c = CGPoint(x: nx, y: ny)
            clipPlus.fill(circle(c, nr * 3), with: .radialGradient(Gradient(colors: [Color.white.opacity(0.90 * alpha), cols.accent.opacity(0.59 * alpha), .clear]),
                                                                  center: c, startRadius: 0, endRadius: nr * 3))
        }
        for path in [front, hind] {
            plus.stroke(path, with: .color(cols.rim.opacity(70.0 / 255 * alpha)), style: StrokeStyle(lineWidth: 0.07, lineCap: .round, lineJoin: .round))
            plus.stroke(path, with: .color(Color.white.opacity(200.0 / 255 * alpha)), style: StrokeStyle(lineWidth: 0.022, lineCap: .round, lineJoin: .round))
        }
        for (dx, dy) in [(CGFloat(1.30), CGFloat(-0.86)), (CGFloat(1.08), CGFloat(0.36)), (CGFloat(0.50), CGFloat(1.36))] {
            let c = CGPoint(x: dx, y: dy)
            plus.fill(circle(c, 0.11), with: .radialGradient(Gradient(colors: [Color.white.opacity(0.94 * alpha), .clear]), center: c, startRadius: 0, endRadius: 0.11))
        }
    }
}
