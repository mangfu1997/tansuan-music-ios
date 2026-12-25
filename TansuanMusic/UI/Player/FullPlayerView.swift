import SwiftUI
import UIKit

enum PlayerSheet: String, Identifiable {
    case fx, sound, lyrics, lyricTools, more, source
    var id: String { rawValue }
}

struct FullPlayerView: View {
    @EnvironmentObject var hub: PlayerHub
    @EnvironmentObject var prefs: Prefs
    @Environment(\.dismiss) private var dismiss
    let onQueue: () -> Void

    @State private var immersive = false
    @State private var sheet: PlayerSheet? = nil
    @State private var pendingSheet: PlayerSheet? = nil
    @State private var addSong: Song? = nil
    @State private var pendingAdd: Song? = nil
    @State private var detailDialog = false
    @State private var photos: [String] = []
    @State private var dragFraction: Double? = nil
    @State private var modeMenu = false

    var body: some View {
        let song = hub.current
        let noLyrics = hub.lyricsLoading || hub.lyrics.isEmpty
        ZStack {
            PlayerBackdrop(mode: prefs.bgMode, photos: photos, cover: song?.coverUrl ?? "",
                           blurOn: prefs.fxBlurBg, blurStrength: prefs.bgBlurStrength)
            if prefs.fxLights {
                StageLights(widthMul: prefs.spotlightWidth, lengthMul: prefs.spotlightLength, brightMul: prefs.spotlightBrightness)
                    .allowsHitTesting(false)
            }
            if prefs.fxButterflies {
                ClimaxButterflies().allowsHitTesting(false)
            }
            if prefs.fxWave && prefs.waveStyle == 2 {
                CenterRingWave(playing: hub.isPlaying).allowsHitTesting(false)
            }

            VStack(spacing: 0) {
                topBar(song)
                stage(noLyrics: noLyrics)
                if prefs.fxWave && prefs.waveStyle != 2 {
                    RhythmWave(playing: hub.isPlaying, style: prefs.waveStyle)
                        .frame(height: 30)
                        .padding(.horizontal, 28)
                        .opacity(0.8)
                }
                songInfo(song)
                seekArea
                controls
                toolBar
            }
        }
        .background(Theme.bgDark)
        .preferredColorScheme(.dark)
        .sheet(item: $sheet, onDismiss: {
            if let p = pendingSheet { pendingSheet = nil; sheet = p }
            if let a = pendingAdd { pendingAdd = nil; addSong = a }
        }) { s in
            sheetContent(s)
        }
        .sheet(item: $addSong) { s in
            AddToPlaylistSheet(song: s)
                .environmentObject(hub)
                .presentationDetents([.medium, .large])
        }
        .alert("歌曲详情", isPresented: $detailDialog) {
            Button("复制") {
                UIPasteboard.general.string = detailText
                hub.message = "已复制歌曲详情"
            }
            Button("关闭", role: .cancel) {}
        } message: {
            Text(detailText)
        }
        .task(id: (song?.artist ?? "") + "|" + prefs.bgMode) {
            photos = []
            let artist = song?.artist ?? ""
            guard prefs.bgMode == "artist", !artist.isEmpty else { return }
            let list: [String] = await withCheckedContinuation { cont in
                DispatchQueue.global(qos: .utility).async {
                    cont.resume(returning: ArtistPhotoRepository.shared.photos(artist))
                }
            }
            if !Task.isCancelled { photos = list }
        }
    }

    // MARK: 顶部

    private func topBar(_ song: Song?) -> some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 48, height: 48)
            }
            VStack(spacing: 3) {
                if !immersive {
                    Text(song?.title ?? "碳酸Music").font(.system(size: 16, weight: .semibold)).foregroundColor(.white).lineLimit(1)
                    Text(song?.artist ?? "").font(.system(size: 12)).foregroundColor(Theme.textDim).lineLimit(1)
                } else {
                    HStack(spacing: 6) {
                        if !hub.activePlatform.isEmpty { SourceBadge(platform: hub.activePlatform) }
                        if !hub.qualityLabel.isEmpty {
                            Text(hub.qualityLabel)
                                .font(.system(size: 10))
                                .foregroundColor(Theme.neonCyan)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.neonCyan.opacity(0.6), lineWidth: 0.8))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            Button { sheet = .more } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 48, height: 48)
            }
        }
        .padding(.horizontal, 6)
    }

    // MARK: 主视觉

    private func stage(noLyrics: Bool) -> some View {
        ZStack {
            if immersive {
                if noLyrics {
                    SloganCarousel(active: true)
                } else {
                    LyricsListView(immersive: immersive)
                }
            } else {
                VStack(spacing: 6) {
                    VinylView(cover: hub.current?.coverUrl ?? "", playing: hub.isPlaying, glow: prefs.fxVinylGlow)
                        .frame(maxHeight: .infinity)
                        .padding(.top, 8)
                    ZStack {
                        if noLyrics { SloganCarousel(active: true) } else { LyricPreview() }
                    }
                    .frame(height: noLyrics ? 110 : 118)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.easeInOut(duration: 0.25)) { immersive.toggle() } }
        .gesture(
            DragGesture(minimumDistance: 30)
                .onEnded { v in
                    if v.translation.height > 120 && abs(v.translation.width) < v.translation.height { dismiss() }
                }
        )
    }

    // MARK: 歌曲信息

    private func songInfo(_ song: Song?) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(song?.title ?? "未在播放").font(.system(size: 21, weight: .bold)).foregroundColor(.white).lineLimit(1)
                Text(song?.artist ?? "").font(.system(size: 14)).foregroundColor(Theme.textDim).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { if song != nil { detailDialog = true } }
            let fav = song.map { hub.isFavorite($0) } ?? false
            Button { if let s = song { _ = hub.toggleFavorite(s) } } label: {
                Image(systemName: fav ? "heart.fill" : "heart")
                    .font(.system(size: 22))
                    .foregroundColor(fav ? Theme.neonPink : .white)
                    .frame(width: 48, height: 48)
            }
            Button { addSong = song } label: {
                Image(systemName: "text.badge.plus")
                    .font(.system(size: 21))
                    .foregroundColor(.white)
                    .frame(width: 48, height: 48)
            }
        }
        .padding(.leading, 24)
        .padding(.trailing, 10)
        .padding(.top, 6)
        .id(hub.favoritesVersion)
    }

    // MARK: 进度

    private var seekArea: some View {
        let dur = max(1, hub.durationMs)
        let pos: Int64 = dragFraction.map { Int64($0 * Double(dur)) } ?? hub.positionMs
        return VStack(spacing: 2) {
            GlowSeekBar(positionMs: hub.positionMs, durationMs: hub.durationMs,
                        onSeek: { hub.seekTo($0) }, onDragFraction: { dragFraction = $0 })
                .padding(.horizontal, 24)
            HStack {
                Text(fmtTime(pos))
                Spacer()
                Text(fmtTime(hub.durationMs))
            }
            .font(.system(size: 11))
            .foregroundColor(Theme.textDim)
            .padding(.horizontal, 26)
        }
    }

    // MARK: 控制

    private var controls: some View {
        HStack {
            Button { modeMenu = true } label: {
                Image(systemName: hub.repeatMode.symbol)
                    .font(.system(size: 22))
                    .foregroundColor(Theme.neonCyan)
                    .frame(width: 52, height: 52)
            }
            .confirmationDialog("播放模式", isPresented: $modeMenu, titleVisibility: .visible) {
                ForEach(RepeatMode.menuOrder, id: \.rawValue) { m in
                    Button((hub.repeatMode == m ? "✓ " : "") + m.label) { hub.setRepeat(m) }
                }
                Button("取消", role: .cancel) {}
            }
            Spacer()
            Button { hub.previous() } label: {
                Image(systemName: "backward.end.fill").font(.system(size: 30)).foregroundColor(.white).frame(width: 60, height: 60)
            }
            Spacer()
            Button { hub.togglePlay() } label: {
                ZStack {
                    Circle().fill(LinearGradient(colors: [Color(hex: 0xFFF472B6), Color(hex: 0xFFA855F7)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    if hub.resolving {
                        ProgressView().tint(.white).scaleEffect(1.2)
                    } else {
                        Image(systemName: hub.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 32))
                            .foregroundColor(.white)
                    }
                }
                .frame(width: 74, height: 74)
                .shadow(color: Theme.neonPink.opacity(0.45), radius: 14)
            }
            Spacer()
            Button { hub.next() } label: {
                Image(systemName: "forward.end.fill").font(.system(size: 30)).foregroundColor(.white).frame(width: 60, height: 60)
            }
            Spacer()
            Button(action: onQueue) {
                Image(systemName: "list.bullet").font(.system(size: 24)).foregroundColor(.white).frame(width: 52, height: 52)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }

    // MARK: 底部工具：特效 → 音效 → 歌词 → 更多

    private var toolBar: some View {
        HStack {
            toolBtn("特效", "sparkles") { sheet = .fx }
            Spacer()
            toolBtn("音效", "slider.vertical.3") { sheet = .sound }
            Spacer()
            toolBtn("歌词", "text.quote") { sheet = .lyrics }
            Spacer()
            toolBtn("更多", "ellipsis") { sheet = .more }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 4)
        .padding(.bottom, 4)
    }

    private func toolBtn(_ label: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 19))
                Text(label).font(.system(size: 11))
            }
            .foregroundColor(.white.opacity(0.9))
            .frame(width: 56, height: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var detailText: String {
        guard let song = hub.current else { return "" }
        return "歌名：" + song.title + "\n歌手：" + song.artist + "\n专辑：" + (song.album.isEmpty ? "—" : song.album) +
            "\n来源：" + Platforms.label(song.platform) + "\n当前播放音源：" + Platforms.label(hub.activePlatform) +
            "\n时长：" + fmtTime(hub.durationMs > 0 ? hub.durationMs : song.durationMs)
    }

    // MARK: 面板

    @ViewBuilder
    private func sheetContent(_ s: PlayerSheet) -> some View {
        switch s {
        case .fx:
            FxSheet().environmentObject(hub).environmentObject(prefs)
                .presentationDetents([.medium, .large])
        case .sound:
            SoundSheet().environmentObject(hub).environmentObject(prefs)
                .presentationDetents([.medium])
        case .lyrics:
            LyricSettingsSheet(onSearch: { pendingSheet = .lyricTools; sheet = nil })
                .environmentObject(hub).environmentObject(prefs)
                .presentationDetents([.medium, .large])
        case .lyricTools:
            LyricToolsSheet().environmentObject(hub).environmentObject(prefs)
                .presentationDetents([.medium, .large])
        case .more:
            MoreSheet(onSource: { pendingSheet = .source; sheet = nil },
                      onAdd: { if let c = hub.current { pendingAdd = c }; sheet = nil },
                      onLyricTools: { pendingSheet = .lyricTools; sheet = nil },
                      onDetail: { sheet = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { detailDialog = true } })
                .environmentObject(hub).environmentObject(prefs)
                .presentationDetents([.medium, .large])
        case .source:
            SourceSheet().environmentObject(hub).environmentObject(prefs)
                .presentationDetents([.medium, .large])
        }
    }
}
