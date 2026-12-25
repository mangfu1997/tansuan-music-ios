import SwiftUI
import UniformTypeIdentifiers

enum LibKind: Hashable {
    case fav, recent, local, playlists, playlist(String)
}

struct LibraryScreen: View {
    @EnvironmentObject var hub: PlayerHub
    @State private var page: LibKind? = nil

    var body: some View {
        Group {
            if let p = page {
                SongListPage(kind: p, back: {
                    if case .playlist = p { page = .playlists } else { page = nil }
                }, open: { page = $0 })
            } else {
                LibraryRoot(open: { page = $0 })
            }
        }
    }
}

struct GridCard: View {
    let title: String
    let sub: String
    let symbol: String
    let colors: [Color]
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 42, height: 42)
                    .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                Text(title).font(.system(size: 16, weight: .semibold)).foregroundColor(.white)
                Text(sub).font(.system(size: 12)).foregroundColor(Theme.textDim).lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.cardBg.opacity(0.9))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.glass, lineWidth: 0.8))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct LibraryRoot: View {
    @EnvironmentObject var hub: PlayerHub
    let open: (LibKind) -> Void
    @State private var playlists: [NamedPlaylist] = []
    @State private var localCount = 0
    @State private var createOpen = false
    @State private var newName = ""

    var body: some View {
        let _ = hub.libraryVersion + hub.favoritesVersion
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    BrandLogo().frame(width: 36, height: 36).clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("我的").font(.system(size: 22, weight: .bold)).foregroundColor(.white)
                        Text("碳酸Music · 我的音乐").font(.system(size: 12)).foregroundColor(Theme.textDim)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)

                HStack(spacing: 12) {
                    GridCard(title: "我喜欢", sub: "\(hub.prefs.favorites().count) 首", symbol: "heart.fill",
                             colors: [Theme.neonPink, Color(hex: 0xFFFF8A65)]) { open(.fav) }
                    GridCard(title: "最近播放", sub: "\(hub.prefs.recents().count) 首", symbol: "clock.arrow.circlepath",
                             colors: [Theme.neonPurple, Color(hex: 0xFF5C6BC0)]) { open(.recent) }
                }
                .padding(.horizontal, 16)
                Spacer().frame(height: 12)
                HStack(spacing: 12) {
                    GridCard(title: "本地下载", sub: "\(localCount) 首", symbol: "arrow.down.circle.fill",
                             colors: [Theme.neonCyan, Color(hex: 0xFF26A69A)]) { open(.local) }
                    GridCard(title: "自建歌单", sub: "\(playlists.count) 个", symbol: "music.note.list",
                             colors: [Color(hex: 0xFFFFB74D), Color(hex: 0xFFFF7043)]) { open(.playlists) }
                }
                .padding(.horizontal, 16)

                HStack {
                    Text("自建歌单（\(playlists.count)）").font(.system(size: 17, weight: .semibold)).foregroundColor(.white)
                    Spacer()
                    Button { newName = ""; createOpen = true } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                            Text("新建歌单")
                        }
                        .foregroundColor(Theme.neonPink)
                    }
                }
                .padding(.leading, 16).padding(.trailing, 16).padding(.top, 20)

                if playlists.isEmpty {
                    Text("还没有自建歌单，点「新建歌单」创建一个吧").foregroundColor(Theme.textDim)
                        .padding(.horizontal, 16).padding(.vertical, 8)
                }
                ForEach(playlists) { pl in
                    Button { open(.playlist(pl.name)) } label: {
                        HStack(spacing: 12) {
                            Cover(url: pl.songs.first?.coverUrl ?? "", radius: 10).frame(width: 52, height: 52)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(pl.name).font(.system(size: 15, weight: .medium)).foregroundColor(.white).lineLimit(1)
                                Text("\(pl.songs.count) 首").font(.system(size: 12)).foregroundColor(Theme.textDim)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundColor(Theme.textDim).font(.system(size: 13))
                        }
                        .padding(.horizontal, 16).padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer().frame(height: 20)
            }
        }
        .onAppear(perform: reload)
        .onChange(of: hub.libraryVersion) { _ in reload() }
        .alert("新建歌单", isPresented: $createOpen) {
            TextField("歌单名称", text: $newName)
            Button("取消", role: .cancel) {}
            Button("创建") {
                let n = newName.trimmingCharacters(in: .whitespaces)
                if !n.isEmpty {
                    var l = hub.prefs.playlists()
                    if !l.contains(where: { $0.name == n }) { l.append(NamedPlaylist(name: n, songs: [])) }
                    hub.prefs.savePlaylists(l)
                    hub.libraryVersion += 1
                }
            }
        }
    }

    private func reload() {
        playlists = hub.prefs.playlists()
        DispatchQueue.global(qos: .utility).async {
            let n = AudioCache.shared.downloadedSongs().count
            DispatchQueue.main.async { localCount = n }
        }
    }
}

struct SongListPage: View {
    @EnvironmentObject var hub: PlayerHub
    let kind: LibKind
    let back: () -> Void
    let open: (LibKind) -> Void

    @State private var songs: [Song] = []
    @State private var playlists: [NamedPlaylist] = []
    @State private var loading = false
    @State private var addSong: Song? = nil
    @State private var importer = false
    @State private var createOpen = false
    @State private var newName = ""

    var title: String {
        switch kind {
        case .fav: return "我喜欢"
        case .recent: return "最近播放"
        case .local: return "本地下载"
        case .playlists: return "自建歌单"
        case .playlist(let n): return n
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: back) {
                    Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold)).foregroundColor(.white)
                        .frame(width: 48, height: 44)
                }
                Text(title).font(.system(size: 19, weight: .bold)).foregroundColor(.white).lineLimit(1)
                Spacer()
                if kind == .local {
                    Button { importer = true } label: {
                        Label("导入", systemImage: "square.and.arrow.down").font(.system(size: 14)).foregroundColor(Theme.neonCyan)
                    }
                    .padding(.trailing, 12)
                }
                if kind == .playlists {
                    Button { newName = ""; createOpen = true } label: {
                        Label("新建", systemImage: "plus").font(.system(size: 14)).foregroundColor(Theme.neonPink)
                    }
                    .padding(.trailing, 12)
                }
                if kind == .recent && !songs.isEmpty {
                    Button("清空") { hub.prefs.clearRecents(); hub.libraryVersion += 1; reload() }
                        .foregroundColor(Theme.neonPink).padding(.trailing, 16)
                }
            }
            if kind != .playlists && !songs.isEmpty {
                Button { hub.playList(songs, 0) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                        Text("播放全部（\(songs.count)）").font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundColor(Theme.neonPink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                }
            }
            if kind == .playlists {
                playlistsList
            } else if loading {
                Spacer(); ProgressView().tint(Theme.neonPink); Spacer()
            } else if songs.isEmpty {
                Spacer(); Text("这里还没有歌曲").foregroundColor(Theme.textDim); Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(songs.enumerated()), id: \.offset) { i, s in
                            HStack(spacing: 0) {
                                SongRow(song: s, onTap: { hub.playList(songs, i) }, onAddPlaylist: { addSong = $0 })
                                if case .playlist(let name) = kind {
                                    Button {
                                        var m = hub.prefs.playlists()
                                        if let pi = m.firstIndex(where: { $0.name == name }) {
                                            m[pi].songs.removeAll { $0.songKey == s.songKey }
                                        }
                                        hub.prefs.savePlaylists(m)
                                        hub.libraryVersion += 1
                                        reload()
                                    } label: {
                                        Image(systemName: "minus.circle").foregroundColor(Theme.textDim).frame(width: 36, height: 44)
                                    }
                                }
                                if kind == .local && s.localUri.hasPrefix("下载/") {
                                    Button {
                                        _ = AudioCache.shared.deleteDownload(s)
                                        hub.libraryVersion += 1
                                        reload()
                                    } label: {
                                        Image(systemName: "trash").foregroundColor(Theme.textDim).frame(width: 36, height: 44)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .onAppear(perform: reload)
        .onChange(of: hub.libraryVersion) { _ in reload() }
        .onChange(of: hub.favoritesVersion) { _ in reload() }
        .sheet(item: $addSong) { s in AddToPlaylistSheet(song: s) }
        .fileImporter(isPresented: $importer, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { importFiles(urls) }
        }
        .alert("新建歌单", isPresented: $createOpen) {
            TextField("歌单名称", text: $newName)
            Button("取消", role: .cancel) {}
            Button("创建") {
                let n = newName.trimmingCharacters(in: .whitespaces)
                if !n.isEmpty {
                    var l = hub.prefs.playlists()
                    if !l.contains(where: { $0.name == n }) { l.append(NamedPlaylist(name: n, songs: [])) }
                    hub.prefs.savePlaylists(l)
                    hub.libraryVersion += 1
                    reload()
                }
            }
        }
    }

    private var playlistsList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if playlists.isEmpty {
                    Text("还没有自建歌单").foregroundColor(Theme.textDim).padding(30)
                }
                ForEach(playlists) { pl in
                    Button { open(.playlist(pl.name)) } label: {
                        HStack(spacing: 12) {
                            Cover(url: pl.songs.first?.coverUrl ?? "", radius: 10).frame(width: 52, height: 52)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(pl.name).font(.system(size: 15, weight: .medium)).foregroundColor(.white)
                                Text("\(pl.songs.count) 首").font(.system(size: 12)).foregroundColor(Theme.textDim)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundColor(Theme.textDim).font(.system(size: 13))
                        }
                        .padding(.horizontal, 16).padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) {
                            var l = hub.prefs.playlists()
                            l.removeAll { $0.name == pl.name }
                            hub.prefs.savePlaylists(l)
                            hub.libraryVersion += 1
                            reload()
                        } label: { Label("删除歌单", systemImage: "trash") }
                    }
                }
            }
        }
    }

    private func reload() {
        switch kind {
        case .fav: songs = hub.prefs.favorites()
        case .recent: songs = hub.prefs.recents()
        case .local:
            loading = songs.isEmpty
            DispatchQueue.global(qos: .utility).async {
                let d = AudioCache.shared.downloadedSongs() + importedSongs()
                DispatchQueue.main.async { songs = d; loading = false }
            }
        case .playlists: playlists = hub.prefs.playlists()
        case .playlist(let n): songs = hub.prefs.playlists().first { $0.name == n }?.songs ?? []
        }
    }

    private func importedSongs() -> [Song] {
        let dir = LocalFiles.documents.appendingPathComponent("导入", isDirectory: true)
        let fs = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return fs.filter { !$0.lastPathComponent.hasPrefix(".") }.sorted { $0.lastPathComponent < $1.lastPathComponent }.map { f in
            let base = (f.lastPathComponent as NSString).deletingPathExtension
            let title = base.contains(" - ") ? String(base[base.range(of: " - ")!.upperBound...]) : base
            let artist = base.contains(" - ") ? base.before(" - ") : "本地音乐"
            return Song(id: "imp_" + f.lastPathComponent, title: title, artist: artist, platform: Platforms.local, localUri: "导入/" + f.lastPathComponent)
        }
    }

    private func importFiles(_ urls: [URL]) {
        let dir = LocalFiles.documents.appendingPathComponent("导入", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var n = 0
        for u in urls {
            let access = u.startAccessingSecurityScopedResource()
            let dest = dir.appendingPathComponent(u.lastPathComponent)
            try? FileManager.default.removeItem(at: dest)
            if (try? FileManager.default.copyItem(at: u, to: dest)) != nil { n += 1 }
            if access { u.stopAccessingSecurityScopedResource() }
        }
        hub.message = "已导入 \(n) 首本地音乐"
        hub.libraryVersion += 1
        reload()
    }
}
