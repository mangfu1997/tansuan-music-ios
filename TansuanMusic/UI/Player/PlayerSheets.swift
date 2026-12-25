import SwiftUI

private let pinkSlider = Theme.neonPink

struct SheetTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 18, weight: .bold)).foregroundColor(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SwitchRowView: View {
    let label: String
    @Binding var value: Bool
    var onChange: (Bool) -> Void = { _ in }
    var body: some View {
        Toggle(isOn: Binding(get: { value }, set: { value = $0; onChange($0) })) {
            Text(label).font(.system(size: 15)).foregroundColor(.white)
        }
        .tint(Theme.neonPink)
        .padding(.vertical, 4)
    }
}

// MARK: - 特效

struct FxSheet: View {
    @EnvironmentObject var hub: PlayerHub
    @EnvironmentObject var prefs: Prefs

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                SheetTitle(text: "特效")
                Text("底图背景").font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.neonCyan).padding(.top, 6)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach([("artist", "歌手写真（5秒轮播）"), ("album", "专辑封面"), ("off", "纯黑暗夜（关）")], id: \.0) { item in
                            Chip(label: item.1, selected: prefs.bgMode == item.0) { prefs.bgMode = item.0 }
                        }
                    }
                }
                SwitchRowView(label: "毛玻璃模糊", value: $prefs.fxBlurBg)
                if prefs.fxBlurBg {
                    Text("模糊强度：\(Int(prefs.bgBlurStrength))").font(.system(size: 12)).foregroundColor(Theme.textDim)
                    Slider(value: $prefs.bgBlurStrength, in: 0...60).tint(pinkSlider)
                }
                Text("叠加特效").font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.neonCyan).padding(.top, 6)
                SwitchRowView(label: "酒吧双射灯（霓虹射灯）", value: $prefs.fxLights)
                if prefs.fxLights {
                    Text("射灯宽度 \(Int(prefs.spotlightWidth * 100))%").font(.system(size: 12)).foregroundColor(Theme.textDim)
                    Slider(value: $prefs.spotlightWidth, in: 0.4...2.0).tint(pinkSlider)
                    Text("射灯长度 \(Int(prefs.spotlightLength * 100))%").font(.system(size: 12)).foregroundColor(Theme.textDim)
                    Slider(value: $prefs.spotlightLength, in: 0.5...1.6).tint(pinkSlider)
                    Text("射灯亮度 \(Int(prefs.spotlightBrightness * 100))%").font(.system(size: 12)).foregroundColor(Theme.textDim)
                    Slider(value: $prefs.spotlightBrightness, in: 0.3...2.0).tint(pinkSlider)
                    Button {
                        prefs.spotlightWidth = 1
                        prefs.spotlightLength = 1
                        prefs.spotlightBrightness = 1
                    } label: {
                        Text("重置默认").foregroundColor(Theme.neonCyan)
                    }
                }
                SwitchRowView(label: "高潮发光蝴蝶（蝴蝶特效）", value: $prefs.fxButterflies)
                SwitchRowView(label: "律动波形", value: $prefs.fxWave)
                if prefs.fxWave {
                    HStack(spacing: 8) {
                        ForEach(Array(["流光柱状", "柔和波浪", "环形声波"].enumerated()), id: \.offset) { i, label in
                            Chip(label: label, selected: prefs.waveStyle == i) { prefs.waveStyle = i }
                        }
                    }
                    .padding(.bottom, 6)
                }
                SwitchRowView(label: "黑胶流光", value: $prefs.fxVinylGlow)
            }
            .padding(20)
        }
        .background(Theme.cardBg.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}

// MARK: - 音效

struct SoundSheet: View {
    @EnvironmentObject var hub: PlayerHub
    @EnvironmentObject var prefs: Prefs

    var body: some View {
        let presets = AudioFxPresets.all
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(text: "音效")
            Text("8 套音效预设，点击即时生效").font(.system(size: 12)).foregroundColor(Theme.textDim)
            ForEach(Array(stride(from: 0, to: presets.count, by: 2)), id: \.self) { start in
                HStack(spacing: 10) {
                    ForEach(presets[start..<min(start + 2, presets.count)], id: \.self) { p in
                        let sel = prefs.fxPreset == p
                        Button {
                            hub.applyFxPreset(p)
                            hub.message = "音效已切换为「" + p + "」"
                        } label: {
                            Text(p)
                                .font(.system(size: 15, weight: sel ? .bold : .regular))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(
                                    Group {
                                        if sel { Theme.pinkPurple } else { LinearGradient(colors: [Theme.glass, Theme.glass], startPoint: .leading, endPoint: .trailing) }
                                    }
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Spacer()
        }
        .padding(20)
        .background(Theme.cardBg.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}

// MARK: - 歌词设置

struct LyricSettingsSheet: View {
    @EnvironmentObject var hub: PlayerHub
    @EnvironmentObject var prefs: Prefs
    @Environment(\.dismiss) private var dismiss
    let onSearch: () -> Void

    private let baseColors: [UInt32] = [0xFFFFFFFF, 0xFFB0B0B8, 0xFFB9DCFF, 0xFFF6E7C1, 0xFFD8C4FF, 0xFFB8F2E6]
    private let hiColors: [UInt32] = [0xFFFF5FD2, 0xFFFFD54F, 0xFF35E0FF, 0xFFB388FF, 0xFFFF8A65, 0xFF34D399]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                SheetTitle(text: "歌词设置")
                Text("歌词大小  \(Int(prefs.lyricFontSp))").font(.system(size: 14)).foregroundColor(.white)
                HStack {
                    Button {
                        prefs.lyricFontSp = min(36, max(14, prefs.lyricFontSp - 1))
                    } label: { Text("−").font(.system(size: 22)).foregroundColor(Theme.neonCyan).frame(width: 36) }
                    Slider(value: $prefs.lyricFontSp, in: 14...36, step: 1).tint(pinkSlider)
                    Button {
                        prefs.lyricFontSp = min(36, max(14, prefs.lyricFontSp + 1))
                    } label: { Text("+").font(.system(size: 22)).foregroundColor(Theme.neonCyan).frame(width: 36) }
                }
                SwitchRowView(label: "歌词动效", value: $prefs.lyricWindWave)
                if prefs.lyricWindWave {
                    HStack {
                        Text("动效强度（夸张程度） \(Int(prefs.lyricAnimIntensity * 100))%")
                            .font(.system(size: 14)).foregroundColor(.white)
                        Spacer()
                        Button { prefs.lyricAnimIntensity = 1 } label: { Text("重置").foregroundColor(Theme.neonPink) }
                    }
                    Slider(value: $prefs.lyricAnimIntensity, in: 0.3...2.5).tint(pinkSlider)
                }
                Text("歌词颜色（基础颜色）").font(.system(size: 14)).foregroundColor(.white)
                colorDots(selected: prefs.lyricBase, colors: baseColors) { prefs.lyricBase = $0 }
                Text("填充颜色（读词高亮色）").font(.system(size: 14)).foregroundColor(.white)
                colorDots(selected: prefs.lyricHighlight, colors: hiColors) { prefs.lyricHighlight = $0 }
                offsetRow
                Button(action: onSearch) {
                    Text("搜索歌词").font(.system(size: 15, weight: .semibold)).foregroundColor(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(Theme.neonPink)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            .padding(20)
        }
        .background(Theme.cardBg.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private var offsetRow: some View {
        HStack(spacing: 6) {
            Text("时间偏移：" + offsetLabel).font(.system(size: 14)).foregroundColor(.white)
            Spacer()
            Button { hub.adjustLyricOffset(-500) } label: {
                Text("-0.5s").foregroundColor(Theme.neonCyan).padding(.horizontal, 8).padding(.vertical, 6)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.neonCyan.opacity(0.5)))
            }
            Button { hub.adjustLyricOffset(500) } label: {
                Text("+0.5s").foregroundColor(Theme.neonCyan).padding(.horizontal, 8).padding(.vertical, 6)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.neonCyan.opacity(0.5)))
            }
            Button { hub.resetLyricOffset() } label: { Text("重置").foregroundColor(Theme.neonPink) }
        }
        .padding(.vertical, 4)
    }

    private var offsetLabel: String {
        let v = Double(hub.lyricOffsetMs) / 1000.0
        return (hub.lyricOffsetMs > 0 ? "+" : "") + String(format: "%.1f", v) + "s"
    }

    private func colorDots(selected: UInt32, colors: [UInt32], pick: @escaping (UInt32) -> Void) -> some View {
        HStack(spacing: 12) {
            ForEach(colors, id: \.self) { c in
                Circle()
                    .fill(Color(hex: c))
                    .frame(width: 32, height: 32)
                    .overlay(Circle().stroke(selected == c ? Color.white : Theme.glass, lineWidth: selected == c ? 3 : 1))
                    .onTapGesture { pick(c) }
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - 歌词搜索 / 绑定

struct LyricToolsSheet: View {
    @EnvironmentObject var hub: PlayerHub
    @EnvironmentObject var prefs: Prefs
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var cands: [LyricCandidateItem] = []
    @State private var loading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(text: "歌词")
            HStack(spacing: 6) {
                Text("时间偏移：" + (hub.lyricOffsetMs > 0 ? "+" : "") + String(format: "%.1f", Double(hub.lyricOffsetMs) / 1000.0) + "s")
                    .font(.system(size: 14)).foregroundColor(.white)
                Spacer()
                Button { hub.adjustLyricOffset(-500) } label: { Text("-0.5s").foregroundColor(Theme.neonCyan) }
                Button { hub.adjustLyricOffset(500) } label: { Text("+0.5s").foregroundColor(Theme.neonCyan) }
                Button { hub.resetLyricOffset() } label: { Text("重置").foregroundColor(Theme.neonPink) }
            }
            HStack(spacing: 8) {
                TextField("搜索歌词", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.search)
                    .onSubmit(search)
                Button(action: search) {
                    Text("搜索").foregroundColor(.white).padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Theme.neonPink).clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            if loading { ProgressView().tint(Theme.neonPink).frame(maxWidth: .infinity) }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(cands) { c in
                        Button {
                            guard let song = hub.current else { return }
                            loading = true
                            DispatchQueue.global(qos: .userInitiated).async {
                                let r = hub.lyricsEngine.fetchCandidate(c)
                                DispatchQueue.main.async {
                                    loading = false
                                    if let r = r {
                                        hub.applyLyricCandidate(song, r.1, r.0)
                                        hub.message = "已切换歌词并绑定"
                                        dismiss()
                                    } else {
                                        hub.message = "该候选没有可用歌词"
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                SourceBadge(platform: c.source)
                                Text(c.title + " - " + c.artist).foregroundColor(.white).lineLimit(1)
                                Spacer()
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Button {
                if let s = hub.current {
                    prefs.setLyricBinding(s.songKey, nil)
                    hub.loadLyrics(s)
                }
                hub.message = "已恢复自动匹配歌词"
            } label: {
                Text("恢复自动匹配歌词").foregroundColor(Theme.textDim)
            }
        }
        .padding(20)
        .background(Theme.cardBg.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear {
            if query.isEmpty, let s = hub.current { query = s.title + " " + s.artist }
        }
    }

    private func search() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        loading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let r = hub.lyricsEngine.searchCandidates(q)
            DispatchQueue.main.async {
                cands = r
                loading = false
            }
        }
    }
}

// MARK: - 更多

struct MoreSheet: View {
    @EnvironmentObject var hub: PlayerHub
    @EnvironmentObject var prefs: Prefs
    let onSource: () -> Void
    let onAdd: () -> Void
    let onLyricTools: () -> Void
    let onDetail: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if let sg = hub.current {
                    SongSheetHeader(song: sg)
                    SheetAction(label: "切换音源", symbol: "arrow.left.arrow.right", action: onSource)
                    if !sg.isLocal {
                        SheetAction(label: "下载", symbol: "arrow.down.circle") { hub.download(sg) }
                    }
                    SheetAction(label: "加入歌单", symbol: "text.badge.plus", action: onAdd)
                    SheetAction(label: "歌词搜索与时间偏移", symbol: "text.quote", action: onLyricTools)
                    HStack(spacing: 18) {
                        Image(systemName: "character.book.closed").font(.system(size: 19)).foregroundColor(.white).frame(width: 24)
                        Text("显示中文翻译").font(.system(size: 15)).foregroundColor(.white)
                        Spacer()
                        Toggle("", isOn: Binding(get: { hub.showTranslation }, set: { hub.setShowTranslation($0) }))
                            .labelsHidden()
                            .tint(Theme.neonPink)
                    }
                    .padding(.horizontal, 22)
                    .frame(minHeight: 52)
                    SheetAction(label: "歌曲详情", symbol: "info.circle", action: onDetail)
                } else {
                    Text("未在播放").foregroundColor(Theme.textDim).padding(30)
                }
            }
            .padding(.bottom, 20)
        }
        .background(Theme.cardBg.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}

// MARK: - 切换音源

struct SourceSheet: View {
    @EnvironmentObject var hub: PlayerHub
    @EnvironmentObject var prefs: Prefs
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let locked = hub.current.flatMap { prefs.lockedSource($0.songKey) }
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                SheetTitle(text: "切换音源")
                Text("切换后会永久记住这首歌的音源与歌词绑定").font(.system(size: 12)).foregroundColor(Theme.textDim)
                    .padding(.bottom, 6)
                ForEach(Platforms.all, id: \.self) { p in
                    Button {
                        hub.switchSource(p)
                        dismiss()
                    } label: {
                        HStack {
                            SourceBadge(platform: p)
                            Spacer()
                            if hub.activePlatform == p { Text("当前播放").font(.system(size: 12)).foregroundColor(Theme.neonCyan) }
                            if locked == p {
                                Image(systemName: "lock.fill").font(.system(size: 13)).foregroundColor(Theme.neonPink).padding(.leading, 8)
                            }
                        }
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if locked != nil {
                    Button {
                        if let s = hub.current { prefs.setLockedSource(s.songKey, nil) }
                        hub.message = "已取消该曲音源绑定"
                        dismiss()
                    } label: {
                        Text("取消绑定，恢复按优先排序自动选择").foregroundColor(Theme.neonPink)
                    }
                    .padding(.top, 6)
                }
            }
            .padding(20)
        }
        .background(Theme.cardBg.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}

// MARK: - 播放队列

struct QueueSheet: View {
    @EnvironmentObject var hub: PlayerHub
    @Environment(\.dismiss) private var dismiss
    @State private var modeMenu = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("播放队列（\(hub.queue.count)）").font(.system(size: 18, weight: .bold)).foregroundColor(.white)
                Spacer()
                Button { modeMenu = true } label: {
                    Text(hub.repeatMode.label).foregroundColor(Theme.neonCyan)
                }
                .confirmationDialog("播放模式", isPresented: $modeMenu, titleVisibility: .visible) {
                    ForEach(RepeatMode.menuOrder, id: \.rawValue) { m in
                        Button((hub.repeatMode == m ? "✓ " : "") + m.label) { hub.setRepeat(m) }
                    }
                    Button("取消", role: .cancel) {}
                }
                Button { hub.clearQueue() } label: { Text("清空").foregroundColor(Theme.neonPink) }
                    .padding(.leading, 10)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 8)

            if hub.queue.isEmpty {
                Spacer()
                Text("播放队列为空").foregroundColor(Theme.textDim)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(hub.queue.enumerated()), id: \.offset) { i, s in
                            let cur = i == hub.index
                            HStack(spacing: 8) {
                                if cur {
                                    PlayingBars(playing: hub.isPlaying).frame(width: 22)
                                } else {
                                    Text("\(i + 1)").font(.system(size: 12)).foregroundColor(Theme.textDim).frame(width: 22)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.title).foregroundColor(cur ? Theme.neonPink : .white).lineLimit(1)
                                    Text(s.artist).font(.system(size: 12)).foregroundColor(Theme.textDim).lineLimit(1)
                                }
                                Spacer()
                                SourceBadge(platform: s.platform)
                                Button { hub.removeFromQueue(i) } label: {
                                    Image(systemName: "xmark").font(.system(size: 13)).foregroundColor(Theme.textDim).frame(width: 36, height: 36)
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                            .onTapGesture { hub.playAt(i) }
                        }
                    }
                }
            }
        }
        .background(Theme.cardBg.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}
