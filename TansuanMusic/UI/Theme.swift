import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32) {
        let a = Double((hex >> 24) & 0xFF) / 255.0
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    /// HSV（h: 0..360）
    static func hsv(_ h: Double, _ s: Double, _ v: Double, alpha: Double = 1) -> Color {
        var hh = h.truncatingRemainder(dividingBy: 360)
        if hh < 0 { hh += 360 }
        let c = v * s
        let x = c * (1 - abs((hh / 60).truncatingRemainder(dividingBy: 2) - 1))
        let m = v - c
        var r = 0.0, g = 0.0, b = 0.0
        switch hh {
        case 0..<60: r = c; g = x
        case 60..<120: r = x; g = c
        case 120..<180: g = c; b = x
        case 180..<240: g = x; b = c
        case 240..<300: r = x; b = c
        default: r = c; b = x
        }
        return Color(.sRGB, red: r + m, green: g + m, blue: b + m, opacity: alpha)
    }
}

enum Theme {
    static let bgDark = Color(hex: 0xFF0B0714)
    static let cardBg = Color(hex: 0xFF17112A)
    static let neonPink = Color(hex: 0xFFFF5FD2)
    static let neonCyan = Color(hex: 0xFF35E0FF)
    static let neonPurple = Color(hex: 0xFFB388FF)
    static let glass = Color(hex: 0x22FFFFFF)
    static let textDim = Color(hex: 0xFFA9A3BD)

    static let pinkPurple = LinearGradient(colors: [neonPink, neonPurple], startPoint: .leading, endPoint: .trailing)
    static let brandGradient = LinearGradient(colors: [neonPink, neonPurple, neonCyan], startPoint: .leading, endPoint: .trailing)
}

func fmtTime(_ ms: Int64) -> String {
    if ms <= 0 { return "00:00" }
    let s = ms / 1000
    return String(format: "%02d:%02d", s / 60, s % 60)
}

func fmtSize(_ b: Int64) -> String {
    if b >= 1024 * 1024 * 1024 { return String(format: "%.2f GB", Double(b) / 1024.0 / 1024 / 1024) }
    if b >= 1024 * 1024 { return String(format: "%.1f MB", Double(b) / 1024.0 / 1024) }
    if b >= 1024 { return String(format: "%.0f KB", Double(b) / 1024.0) }
    return "\(b) B"
}

func platformColor(_ p: String) -> Color {
    switch p {
    case Platforms.netease: return Color(hex: 0xFFE53935)
    case Platforms.kugou: return Color(hex: 0xFF2196F3)
    case Platforms.joox: return Color(hex: 0xFF00C853)
    case Platforms.qq: return Color(hex: 0xFF31C27C)
    case Platforms.kuwo: return Color(hex: 0xFFFF9800)
    case Platforms.bilibili: return Color(hex: 0xFFFB7299)
    case Platforms.youtube: return Color(hex: 0xFFFF3D3D)
    default: return Theme.neonPurple
    }
}

// MARK: - 图片加载缓存

final class ImageStore {
    static let shared = ImageStore()
    private let cache = NSCache<NSString, UIImage>()
    private let lock = NSLock()
    private var inflight: [String: [(UIImage?) -> Void]] = [:]

    private init() { cache.countLimit = 300 }

    func cached(_ url: String) -> UIImage? { cache.object(forKey: url as NSString) }

    func load(_ url: String, completion: @escaping (UIImage?) -> Void) {
        if url.isEmpty { completion(nil); return }
        if let img = cached(url) { completion(img); return }
        lock.lock()
        if inflight[url] != nil {
            inflight[url]?.append(completion)
            lock.unlock()
            return
        }
        inflight[url] = [completion]
        lock.unlock()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            var img: UIImage? = nil
            if url.hasPrefix("/") || url.hasPrefix("file:") {
                if let p = LocalFiles.path(for: url) { img = UIImage(contentsOfFile: p) }
            } else if let data = Http.getData(url, timeoutSec: 15) {
                img = UIImage(data: data)
            }
            if let i = img { self.cache.setObject(i, forKey: url as NSString) }
            self.lock.lock()
            let cbs = self.inflight[url] ?? []
            self.inflight[url] = nil
            self.lock.unlock()
            DispatchQueue.main.async { for cb in cbs { cb(img) } }
        }
    }
}

/// 异步网络图片
struct RemoteImage: View {
    let url: String
    var contentMode: ContentMode = .fill
    @State private var image: UIImage? = nil

    var body: some View {
        ZStack {
            if let img = image ?? ImageStore.shared.cached(url) {
                Image(uiImage: img).resizable().aspectRatio(contentMode: contentMode)
            } else {
                Color.clear
            }
        }
        .onAppear { fetch() }
        .onChange(of: url) { _ in image = nil; fetch() }
    }

    private func fetch() {
        let u = url
        ImageStore.shared.load(u) { img in
            if u == url { image = img }
        }
    }
}

struct BrandLogo: View {
    var body: some View {
        Image("BrandLogo").resizable().aspectRatio(contentMode: .fit)
    }
}

struct Cover: View {
    let url: String
    var radius: CGFloat = 10

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0xFF3A1C71), Color(hex: 0xFF1F4068)], startPoint: .topLeading, endPoint: .bottomTrailing)
            if url.isEmpty || (ImageStore.shared.cached(url) == nil && false) {
                BrandLogo().padding(6)
            }
            if !url.isEmpty {
                RemoteImage(url: url)
            } else {
                BrandLogo().scaleEffect(0.7)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

struct SourceBadge: View {
    let platform: String
    var body: some View {
        if !platform.isEmpty {
            let c = platformColor(platform)
            Text(Platforms.label(platform))
                .font(.system(size: 10))
                .foregroundColor(c)
                .lineLimit(1)
                .padding(.horizontal, 5).padding(.vertical, 1)
                .background(c.opacity(0.16))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(c.opacity(0.5), lineWidth: 0.6))
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }
}

struct Chip: View {
    let label: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13))
                .foregroundColor(selected ? .white : Theme.textDim)
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(selected ? AnyShapeStyleCompat.pinkPurple : AnyShapeStyleCompat.glass)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

enum AnyShapeStyleCompat {
    static var pinkPurple: LinearGradient { Theme.pinkPurple }
    static var glass: LinearGradient { LinearGradient(colors: [Theme.glass, Theme.glass], startPoint: .leading, endPoint: .trailing) }
}

/// 简易流式布局（搜索历史 / 分类）
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 320
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxW {
                x = 0
                y += rowH + spacing
                rowH = 0
            }
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
        return CGSize(width: maxW, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX {
                x = bounds.minX
                y += rowH + spacing
                rowH = 0
            }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}
