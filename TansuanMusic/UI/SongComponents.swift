import SwiftUI

struct PlayingBars: View {
    let playing: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !playing)) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSinceReferenceDate * (2 * Double.pi / 0.9)
                for k in 0..<3 {
                    let h = playing ? size.height * (0.3 + 0.7 * abs(sin(t + Double(k) * 1.3))) : size.height * 0.35
                    let x = size.width * (0.2 + Double(k) * 0.3)
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: size.height))
                    p.addLine(to: CGPoint(x: x, y: size.height - h))
                    ctx.stroke(p, with: .color(Theme.neonPink), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                }
            }
        }
        .frame(width: 22, height: 18)
    }
}

struct SheetAction: View {
    let label: String
    let symbol: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 18) {
                Image(systemName: symbol).font(.system(size: 19)).foregroundColor(.white).frame(width: 24)
                Text(label).font(.system(size: 15)).foregroundColor(.white)
                Spacer()
            }
            .padding(.horizontal, 22)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct SongSheetHeader: View {
    let song: Song
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                Cover(url: song.coverUrl, radius: 8).frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title).font(.system(size: 16, weight: .semibold)).foregroundColor(.white).lineLimit(1)
                    Text(song.artist).font(.system(size: 12)).foregroundColor(Theme.textDim).lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 20).padding(.top, 18)
            Divider().overlay(Theme.glass).padding(.vertical, 4)
        }
    }
}

/// 歌曲行（主流手机音乐 App 风格）
struct SongRow: View {
    @EnvironmentObject var hub: PlayerHub
    let song: Song
    var onTap: () -> Void
    var onAddPlaylist: (Song) -> Void
    @State private var menu = false
    @State private var detail = false

    var body: some View {
        let playing = hub.current?.songKey == song.songKey
        let fav = { let _ = hub.favoritesVersion; return hub.isFavorite(song) }()
        HStack(spacing: 12) {
            ZStack {
                Cover(url: song.coverUrl, radius: 10)
                if playing {
                    RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.53))
                    PlayingBars(playing: hub.isPlaying)
                }
            }
            .frame(width: 50, height: 50)
            VStack(alignment: .leading, spacing: 3) {
                Text(song.title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(playing ? Theme.neonPink : .white)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    SourceBadge(platform: song.platform)
                    Text(song.artist + (song.album.isEmpty ? "" : " · " + song.album))
                        .font(.system(size: 12)).foregroundColor(Theme.textDim).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Button { hub.toggleFavorite(song) } label: {
                Image(systemName: fav ? "heart.fill" : "heart")
                    .font(.system(size: 19))
                    .foregroundColor(fav ? Theme.neonPink : Theme.textDim)
                    .frame(width: 40, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { menu = true } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 19))
                    .foregroundColor(Theme.textDim)
                    .frame(width: 36, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .sheet(isPresented: $menu) {
            VStack(spacing: 0) {
                SongSheetHeader(song: song)
                SheetAction(label: "下一首播放", symbol: "text.line.first.and.arrowtriangle.forward") { hub.playNextInQueue(song); menu = false }
                SheetAction(label: "加入播放队列", symbol: "list.bullet") { hub.addToQueue(song); menu = false }
                SheetAction(label: "加入歌单", symbol: "text.badge.plus") { menu = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onAddPlaylist(song) } }
                if !song.isLocal {
                    SheetAction(label: "下载", symbol: "arrow.down.circle") { hub.download(song); menu = false }
                }
                SheetAction(label: fav ? "取消喜欢" : "添加到喜欢", symbol: fav ? "heart.fill" : "heart") { hub.toggleFavorite(song); menu = false }
                SheetAction(label: "歌曲详情", symbol: "info.circle") { menu = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { detail = true } }
                Spacer()
            }
            .background(Theme.cardBg.ignoresSafeArea())
            .presentationDetents([.medium, .large])
        }
        .alert("歌曲详情", isPresented: $detail) {
            Button("关闭", role: .cancel) {}
        } message: {
            Text("歌名：" + song.title + "\n歌手：" + song.artist + "\n专辑：" + (song.album.isEmpty ? "—" : song.album) + "\n来源：" + Platforms.label(song.platform) + "\n时长：" + fmtTime(song.durationMs))
        }
    }
}

/// 加入歌单
struct AddToPlaylistSheet: View {
    @EnvironmentObject var hub: PlayerHub
    let song: Song
    @Environment(\.dismiss) private var dismiss
    @State private var lists: [NamedPlaylist] = []
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(lists) { pl in
                        Button {
                            hub.prefs.addToPlaylist(pl.name, song)
                            hub.libraryVersion += 1
                            hub.message = "已加入歌单「\(pl.name)」"
                            dismiss()
                        } label: {
                            HStack {
                                Image(systemName: "music.note.list").foregroundColor(Theme.neonPurple)
                                Text(pl.name).foregroundColor(.white)
                                Spacer()
                                Text("\(pl.songs.count) 首").font(.system(size: 12)).foregroundColor(Theme.textDim)
                            }
                        }
                    }
                }
                Section {
                    HStack {
                        TextField("新建歌单", text: $newName).foregroundColor(.white)
                        Button("新建并加入") {
                            let n = newName.trimmingCharacters(in: .whitespaces)
                            if !n.isEmpty {
                                hub.prefs.addToPlaylist(n, song)
                                hub.libraryVersion += 1
                                hub.message = "已加入歌单「\(n)」"
                            }
                            dismiss()
                        }
                        .foregroundColor(Theme.neonPink)
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.cardBg)
            .navigationTitle("加入歌单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }.foregroundColor(Theme.textDim)
                }
            }
        }
        .onAppear { lists = hub.prefs.playlists() }
        .presentationDetents([.medium, .large])
    }
}

struct PlaylistHeaderView: View {
    let card: PlaylistCard
    let tracks: [Song]
    let onBack: () -> Void
    let onPlayAll: () -> Void

    var body: some View {
        ZStack {
            if !card.coverUrl.isEmpty {
                RemoteImage(url: card.coverUrl).blur(radius: 40).opacity(0.45).clipped()
            }
            LinearGradient(colors: [Color(hex: 0x663A1C71), Theme.bgDark], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 0) {
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold)).foregroundColor(.white)
                            .frame(width: 48, height: 44)
                    }
                    Text("歌单").foregroundColor(.white).font(.system(size: 16))
                    Spacer()
                }
                HStack(spacing: 14) {
                    Cover(url: card.coverUrl, radius: 16).frame(width: 112, height: 112)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(card.name).font(.system(size: 18, weight: .bold)).foregroundColor(.white).lineLimit(2)
                        Text(card.creator.isEmpty ? Platforms.label(card.source) : card.creator)
                            .font(.system(size: 12)).foregroundColor(Theme.textDim).lineLimit(1)
                        Text("\(tracks.count) 首").font(.system(size: 12)).foregroundColor(Theme.textDim)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16).padding(.vertical, 6)
                Button(action: onPlayAll) {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                        Text("播放全部").font(.system(size: 16, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Theme.neonPink)
                    .clipShape(Capsule())
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
            }
        }
        .clipped()
    }
}
