import SwiftUI

private struct LineFrameKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue()) { _, n in n }
    }
}

/// 歌词列表：当前句居中、上下渐隐、手动滑动后出现「回到当前」
struct LyricsListView: View {
    @EnvironmentObject var hub: PlayerHub
    @EnvironmentObject var prefs: Prefs
    let immersive: Bool

    @State private var browsing = false
    @State private var frames: [Int: CGRect] = [:]
    @State private var resumeWork: DispatchWorkItem? = nil
    @State private var backTick = 0

    var body: some View {
        let lines = hub.lyrics.lines
        let active = LrcParser.activeIndex(lines, hub.positionMs, hub.lyricOffsetMs)
        GeometryReader { geo in
            let h = geo.size.height
            ZStack(alignment: .bottom) {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: max(16, CGFloat(prefs.lyricFontSp) * 0.72)) {
                            ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                                LyricLineRow(line: line, index: i, isActive: active == i,
                                             nextStart: i + 1 < lines.count ? lines[i + 1].timeMs : nil)
                                    .background(
                                        GeometryReader { g in
                                            Color.clear.preference(key: LineFrameKey.self, value: [i: g.frame(in: .named("lyricsViewport"))])
                                        }
                                    )
                                    .id(i)
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.vertical, h * 0.42)
                    }
                    .coordinateSpace(name: "lyricsViewport")
                    .mask(
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black, location: 0.14),
                            .init(color: .black, location: 0.84),
                            .init(color: .clear, location: 1),
                        ], startPoint: .top, endPoint: .bottom)
                    )
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 6)
                            .onChanged { _ in
                                browsing = true
                                resumeWork?.cancel()
                            }
                            .onEnded { _ in
                                scheduleResume(proxy: proxy, active: active)
                            }
                    )
                    .onPreferenceChange(LineFrameKey.self) { frames = $0 }
                    .onChange(of: active) { a in
                        if !browsing { scrollTo(proxy, a, animated: true) }
                    }
                    .onChange(of: immersive) { _ in
                        if !browsing { scrollTo(proxy, active, animated: false) }
                    }
                    .onChange(of: backTick) { _ in
                        scrollTo(proxy, active, animated: true)
                    }
                    .onChange(of: hub.current?.songKey ?? "") { _ in
                        browsing = false
                        resumeWork?.cancel()
                    }
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                            scrollTo(proxy, active, animated: false)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if showBack(active: active, height: h, count: lines.count) {
                            Button {
                                browsing = false
                                resumeWork?.cancel()
                                backTick += 1
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "location.fill").font(.system(size: 13)).foregroundColor(Theme.neonPink)
                                    Text("回到当前").font(.system(size: 13, weight: .semibold)).foregroundColor(.white)
                                }
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(Color(hex: 0xCC1A1428))
                                .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.8))
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .padding(.bottom, 10)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                    .animation(.easeOut(duration: 0.22), value: showBack(active: active, height: h, count: lines.count))
                }
            }
        }
    }

    private func showBack(active: Int, height: CGFloat, count: Int) -> Bool {
        if count == 0 { return false }
        if browsing { return true }
        let target = max(0, active)
        guard let f = frames[target] else { return active >= 0 }
        let threshold = CGFloat(prefs.lyricFontSp) * 1.5 * 1.5
        return abs(f.midY - height / 2) > threshold
    }

    private func scrollTo(_ proxy: ScrollViewProxy, _ active: Int, animated: Bool) {
        let target = max(0, active)
        if animated {
            withAnimation(.easeInOut(duration: 0.45)) { proxy.scrollTo(target, anchor: .center) }
        } else {
            proxy.scrollTo(target, anchor: .center)
        }
    }

    private func scheduleResume(proxy: ScrollViewProxy, active: Int) {
        resumeWork?.cancel()
        let work = DispatchWorkItem {
            browsing = false
            scrollTo(proxy, LrcParser.activeIndex(hub.lyrics.lines, hub.positionMs, hub.lyricOffsetMs), animated: true)
        }
        resumeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: work)
    }
}

struct LyricLineRow: View {
    @EnvironmentObject var hub: PlayerHub
    @EnvironmentObject var prefs: Prefs
    let line: LyricLine
    let index: Int
    let isActive: Bool
    let nextStart: Int64?

    @State private var entered = false
    @State private var breeze = false

    var body: some View {
        let fontSp = CGFloat(prefs.lyricFontSp)
        let fsize = isActive ? fontSp + 3 : fontSp
        let lh = isActive ? fsize * 1.52 : fsize * 1.45
        let base = Color(hex: prefs.lyricBase)
        let hi = Color(hex: prefs.lyricHighlight)
        VStack(spacing: 4) {
            if isActive && line.timeMs >= 0 {
                let progress = LrcParser.karaokeProgress(line, hub.positionMs + hub.lyricOffsetMs, nextStart)
                if prefs.lyricWindWave {
                    SloganStyleLyricLine(text: line.text, progress: progress, base: base, hi: hi, fontSize: fsize,
                                         playing: hub.isPlaying, lineKey: index, intensity: prefs.lyricAnimIntensity)
                } else {
                    KaraokeWrappedText(text: line.text, progress: progress, base: base, hi: hi, fontSize: fsize, lineHeight: lh)
                }
            } else {
                Text(line.text)
                    .font(.system(size: fsize, weight: isActive ? .bold : .regular))
                    .foregroundColor(isActive ? hi : base.opacity(0.75))
                    .lineSpacing(max(0, lh - fsize * 1.2))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            if hub.showTranslation && !line.translation.trimmingCharacters(in: .whitespaces).isEmpty {
                let ts = max(11, fsize - 5)
                Text(line.translation)
                    .font(.system(size: ts))
                    .foregroundColor(isActive ? Theme.neonCyan : Theme.textDim)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            if line.timeMs >= 0 { hub.seekTo(max(0, line.timeMs - hub.lyricOffsetMs)) }
        }
        .scaleEffect(entered || isActive ? 1 : 0.96)
        .opacity(isActive ? 1 : (entered ? 0.9 : 0.9))
        .offset(x: isActive ? 0 : sin((breeze ? 1.0 : -1.0) * 1.4 + Double(index)) * 6,
                y: isActive ? 0 : sin((breeze ? 1.0 : -1.0) * 2.1 + Double(index)) * 3)
        .rotationEffect(.degrees(isActive ? 0 : sin((breeze ? 1.0 : -1.0) + Double(index)) * 1.2))
        .animation(.easeInOut(duration: 2.6 + Double(index % 5) * 0.18), value: breeze)
        .onAppear {
            entered = true
            withAnimation(.easeInOut(duration: 2.6 + Double(index % 5) * 0.18).repeatForever(autoreverses: true)) {
                breeze = true
            }
        }
    }
}

/// 关闭歌词动效时的静态卡拉OK逐字高亮（居中折行，1.52 倍行高）
struct KaraokeWrappedText: View {
    let text: String
    let progress: Double
    let base: Color
    let hi: Color
    let fontSize: CGFloat
    let lineHeight: CGFloat

    var body: some View {
        GeometryReader { geo in
            Canvas { ctx, size in
                let gp = GlyphPainter(ctx: ctx, fontSize: fontSize, text: text)
                let placed = SloganStyleLyricLine.layout(gp, maxW: size.width)
                let filled = min(1, max(0, progress)) * Double(placed.count)
                for g in placed {
                    let cy = fontSize * 0.3 + CGFloat(g.row) * lineHeight + lineHeight / 2
                    let frac = min(1, max(0, filled - Double(g.index)))
                    gp.draw(g.index, x: g.x, centerY: cy, color: base, karaokeFrac: frac, hi: hi)
                }
            }
        }
        .frame(height: estimatedHeight)
    }

    private var estimatedHeight: CGFloat {
        let gp = GlyphPainter(ctx: GraphicsContext(), fontSize: fontSize, text: text)
        let placed = SloganStyleLyricLine.layout(gp, maxW: UIScreen.main.bounds.width - 48)
        let rows = max(1, (placed.map { $0.row }.max() ?? 0) + 1)
        return CGFloat(rows) * lineHeight + fontSize * 0.6
    }
}

/// 非沉浸模式下封面下方 2~3 行实时预览歌词
struct LyricPreview: View {
    @EnvironmentObject var hub: PlayerHub
    @EnvironmentObject var prefs: Prefs

    var body: some View {
        let lines = hub.lyrics.lines
        let active = max(0, LrcParser.activeIndex(lines, hub.positionMs, hub.lyricOffsetMs))
        let hi = Color(hex: prefs.lyricHighlight)
        VStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { k in
                if active + k < lines.count {
                    let ln = lines[active + k]
                    Text(ln.text)
                        .font(.system(size: k == 0 ? 17 : 14, weight: k == 0 ? .bold : .regular))
                        .foregroundColor(k == 0 ? hi : Color.white.opacity(0.55))
                        .lineLimit(1)
                        .multilineTextAlignment(.center)
                    if k == 0 && hub.showTranslation && !ln.translation.isEmpty {
                        Text(ln.translation).font(.system(size: 13)).foregroundColor(Theme.neonCyan).lineLimit(1)
                    }
                }
            }
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
