import SwiftUI

struct SectionCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 17, weight: .semibold)).foregroundColor(.white)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBg.opacity(0.85))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.glass, lineWidth: 0.8))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.vertical, 8)
    }
}

struct SettingsScreen: View {
    @EnvironmentObject var hub: PlayerHub
    @ObservedObject private var prefs = Prefs.shared

    @State private var savedCustom: [String] = []
    @State private var order: [String] = []
    @State private var quality: Quality = .high
    @State private var days = 30
    @State private var cacheSize: Int64 = 0
    @State private var fontSp: Double = 20
    @State private var hi: UInt32 = 0xFFFF5FD2
    @State private var base: UInt32 = 0xB3FFFFFF
    @State private var trans = true
    @State private var policy = "auto"
    @State private var loaded = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("设置").font(.system(size: 24, weight: .bold)).foregroundColor(.white).padding(.vertical, 16)
                priorityCard
                cacheCard
                lyricCard
                Text("碳酸Music iOS 版 v1.0.0 · hdxruanjian.com")
                    .font(.system(size: 12)).foregroundColor(Theme.textDim)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            }
            .padding(.horizontal, 16)
        }
        .onAppear(perform: load)
    }

    private var regionText: String {
        switch policy {
        case "china": return "国内"
        case "overseas": return "海外"
        default:
            if hub.detectedCountry.isEmpty { return "自动（检测中）" }
            return hub.isCnRegion ? "自动 · 国内" : "自动 · 海外（\(hub.detectedCountry)）"
        }
    }

    private var priorityCard: some View {
        SectionCard(title: "音乐源优先排序") {
            Text("当前地区：" + regionText + (savedCustom.isEmpty ? " · 使用地区默认顺序" : " · 使用自定义顺序"))
                .font(.system(size: 12)).foregroundColor(Theme.textDim)
            HStack(spacing: 8) {
                ForEach([("auto", "自动"), ("china", "国内"), ("overseas", "海外")], id: \.0) { k, label in
                    Chip(label: label, selected: policy == k) {
                        policy = k
                        prefs.regionPolicy = k
                        hub.isCnRegion = RegionDetect.isChina(k, hub.detectedCountry)
                        if savedCustom.isEmpty { order = SourcePriority.defaultOrder(hub.isCnRegion) }
                    }
                }
            }
            VStack(spacing: 6) {
                ForEach(Array(order.enumerated()), id: \.element) { i, p in
                    HStack(spacing: 12) {
                        Text("\(i + 1)")
                            .font(.system(size: 13, weight: .bold)).foregroundColor(.white)
                            .frame(width: 28, height: 28)
                            .background(LinearGradient(colors: [Theme.neonPink, Theme.neonPurple], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .clipShape(Circle())
                        SourceBadge(platform: p)
                        Text(Platforms.label(p)).font(.system(size: 15)).foregroundColor(.white).lineLimit(1)
                        Spacer()
                        Button { order = SourcePriority.pinTop(order, i) } label: {
                            Image(systemName: "arrow.up.to.line").foregroundColor(i > 0 ? Theme.neonCyan : Theme.textDim.opacity(0.3)).frame(width: 34, height: 36)
                        }.disabled(i == 0)
                        Button { order = SourcePriority.move(order, i, -1) } label: {
                            Image(systemName: "chevron.up").foregroundColor(i > 0 ? .white : Theme.textDim.opacity(0.3)).frame(width: 34, height: 36)
                        }.disabled(i == 0)
                        Button { order = SourcePriority.move(order, i, 1) } label: {
                            Image(systemName: "chevron.down").foregroundColor(i < order.count - 1 ? .white : Theme.textDim.opacity(0.3)).frame(width: 34, height: 36)
                        }.disabled(i >= order.count - 1)
                    }
                    .padding(.leading, 10).padding(.vertical, 4)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            Text("排在前面的音源优先解析；播放失败时自动按此顺序切换下一个音源。")
                .font(.system(size: 11)).foregroundColor(Theme.textDim)
            HStack(spacing: 10) {
                Button {
                    prefs.customPriority = order
                    savedCustom = prefs.customPriority
                    hub.priorityVersion += 1
                    hub.message = "✓ 播放源排序更新成功"
                } label: {
                    Text("保存").font(.system(size: 16, weight: .bold)).foregroundColor(.white)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background(Theme.neonPink)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                Button {
                    prefs.customPriority = []
                    savedCustom = []
                    order = SourcePriority.defaultOrder(hub.isCnRegion)
                    hub.priorityVersion += 1
                    hub.message = "已恢复默认顺序"
                } label: {
                    Text("恢复默认顺序").foregroundColor(Theme.neonCyan)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.neonCyan.opacity(0.6), lineWidth: 1))
                }
            }
            .padding(.top, 4)
        }
    }

    private var cacheCard: some View {
        SectionCard(title: "音质与缓存") {
            Text("默认音质").font(.system(size: 13)).foregroundColor(Theme.textDim)
            HStack(spacing: 8) {
                ForEach(Quality.allCases, id: \.self) { q in
                    Chip(label: q.label, selected: quality == q) { quality = q; prefs.quality = q }
                }
            }
            Text("目标音质不可用时会自动回退到可播放音质").font(.system(size: 11)).foregroundColor(Theme.textDim)
            Text("在线缓存占用：" + fmtSize(cacheSize)).font(.system(size: 14)).foregroundColor(.white).padding(.top, 8)
            Text("自动清理：按最后播放时间计算的滑动窗口").font(.system(size: 13)).foregroundColor(Theme.textDim)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach([(7, "7 天"), (15, "15 天"), (30, "30 天"), (90, "90 天"), (0, "永久")], id: \.0) { d, label in
                        Chip(label: label, selected: days == d) { days = d; prefs.cacheExpireDays = d }
                    }
                }
            }
            Text(days <= 0 ? "永久保留，不自动清理" : "超过 \(days) 天未播放的缓存会自动清理")
                .font(.system(size: 12)).foregroundColor(Theme.textDim)
            HStack(spacing: 10) {
                Button {
                    DispatchQueue.global(qos: .utility).async {
                        let n = AudioCache.shared.cleanupExpired(prefs.cacheExpireDays)
                        let s = AudioCache.shared.sizeBytes()
                        DispatchQueue.main.async { cacheSize = s; hub.message = "已清理 \(n) 个过期缓存" }
                    }
                } label: {
                    Text("清理过期缓存").foregroundColor(Theme.neonCyan)
                        .padding(.horizontal, 14).frame(height: 40)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.neonCyan.opacity(0.6), lineWidth: 1))
                }
                Button {
                    DispatchQueue.global(qos: .utility).async {
                        AudioCache.shared.clearAll()
                        let s = AudioCache.shared.sizeBytes()
                        DispatchQueue.main.async { cacheSize = s; hub.libraryVersion += 1; hub.message = "已清空在线缓存" }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "trash")
                        Text("一键清空缓存")
                    }
                    .foregroundColor(Theme.neonPink)
                    .padding(.horizontal, 14).frame(height: 40)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.neonPink.opacity(0.6), lineWidth: 1))
                }
            }
        }
    }

    private var lyricCard: some View {
        SectionCard(title: "歌词外观") {
            Text("歌词字号：" + String(Int(fontSp))).font(.system(size: 14)).foregroundColor(.white)
            Slider(value: $fontSp, in: 14...32, step: 1, onEditingChanged: { _ in prefs.lyricFontSp = fontSp })
                .tint(Theme.neonPink)
                .onChange(of: fontSp) { v in prefs.lyricFontSp = v }
            Text("高亮填充色").font(.system(size: 13)).foregroundColor(Theme.textDim)
            colorChoices(selected: hi) { hi = $0; prefs.lyricHighlight = $0 }
            Text("基础文字色").font(.system(size: 13)).foregroundColor(Theme.textDim)
            colorChoices(selected: base) { base = $0; prefs.lyricBase = $0 }
            Toggle(isOn: $trans) {
                Text("默认显示中文翻译").foregroundColor(.white)
            }
            .tint(Theme.neonPink)
            .onChange(of: trans) { v in hub.setShowTranslation(v) }
        }
    }

    private func colorChoices(selected: UInt32, onPick: @escaping (UInt32) -> Void) -> some View {
        let colors: [UInt32] = [0xFFFF5FD2, 0xFF35E0FF, 0xFFB388FF, 0xFFFFD54F, 0xFF69F0AE, 0xFFFFFFFF, 0xB3FFFFFF, 0x80FFFFFF]
        return HStack(spacing: 10) {
            ForEach(colors, id: \.self) { c in
                Circle().fill(Color(hex: c))
                    .frame(width: 30, height: 30)
                    .overlay(Circle().stroke(selected == c ? Theme.neonPink : Theme.glass, lineWidth: selected == c ? 3 : 1))
                    .onTapGesture { onPick(c) }
            }
        }
        .padding(.vertical, 4)
    }

    private func load() {
        if !loaded {
            loaded = true
            savedCustom = prefs.customPriority
            order = SourcePriority.effective(savedCustom, hub.isCnRegion)
            quality = prefs.quality
            days = prefs.cacheExpireDays
            fontSp = prefs.lyricFontSp
            hi = prefs.lyricHighlight
            base = prefs.lyricBase
            trans = prefs.showTranslation
            policy = prefs.regionPolicy
        }
        DispatchQueue.global(qos: .utility).async {
            let s = AudioCache.shared.sizeBytes()
            DispatchQueue.main.async { cacheSize = s }
        }
    }
}
