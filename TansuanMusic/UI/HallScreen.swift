import SwiftUI

struct HallScreen: View {
    @EnvironmentObject var hub: PlayerHub
    var onSearch: () -> Void

    @State private var cat: HallCategory = HallApi.categories[0]
    @State private var cards: [PlaylistCard] = []
    @State private var loading = true
    @State private var detail: PlaylistCard? = nil
    @State private var tracks: [Song] = []
    @State private var tracksLoading = false
    @State private var featured: PlaylistCard? = nil
    @State private var featuredTracks: [Song] = []
    @State private var featuredLoading = false
    @State private var addSong: Song? = nil
    @State private var allCats = false
    @State private var loadSeq = 0
    @State private var featuredSeq = 0

    var body: some View {
        VStack(spacing: 0) {
            if let d = detail {
                PlaylistHeaderView(card: d, tracks: tracks, onBack: { detail = nil }, onPlayAll: { if !tracks.isEmpty { hub.playList(tracks, 0) } })
                if tracksLoading {
                    Spacer(); ProgressView().tint(Theme.neonPink); Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(tracks.enumerated()), id: \.offset) { i, s in
                                SongRow(song: s, onTap: { hub.playList(tracks, i) }, onAddPlaylist: { addSong = $0 })
                            }
                        }
                        .padding(.bottom, 16)
                    }
                }
            } else {
                header
                searchBar
                categoryBar
                if loading {
                    Spacer(); ProgressView().tint(Theme.neonPink); Spacer()
                } else if cards.isEmpty {
                    Spacer()
                    Text("暂时没有加载到歌单，请检查网络后重试").foregroundColor(Theme.textDim)
                    Button("重试") { loadCategory() }.foregroundColor(Theme.neonPink).padding(.top, 8)
                    Spacer()
                } else {
                    content
                }
            }
        }
        .onAppear { if cards.isEmpty { loadCategory() } }
        .sheet(isPresented: $allCats) { allCategoriesSheet }
        .sheet(item: $addSong) { s in AddToPlaylistSheet(song: s) }
    }

    private var header: some View {
        HStack(spacing: 8) {
            BrandLogo().frame(width: 32, height: 32).clipShape(RoundedRectangle(cornerRadius: 9))
            Text("碳酸Music")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.brandGradient)
            Spacer()
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 8)
    }

    private var searchBar: some View {
        Button(action: onSearch) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundColor(Theme.neonCyan)
                Text("搜索歌曲、歌手、歌单").font(.system(size: 14)).foregroundColor(Theme.textDim)
                Spacer()
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(Theme.cardBg)
            .overlay(Capsule().stroke(Theme.glass, lineWidth: 0.8))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16).padding(.vertical, 4)
    }

    private var categoryBar: some View {
        let quick: [HallCategory] = {
            var q = HallApi.quickIds.compactMap { id in HallApi.categories.first { $0.id == id } }
            if !q.contains(where: { $0.id == cat.id }) { q.insert(cat, at: 0) }
            return q
        }()
        return HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(quick) { c in
                        Button { select(c) } label: {
                            Text(c.label)
                                .font(.system(size: 13))
                                .foregroundColor(c.id == cat.id ? .white : Theme.textDim)
                                .padding(.horizontal, 15).padding(.vertical, 8)
                                .background(c.id == cat.id ? AnyShapeStyleCompat.pinkPurple : AnyShapeStyleCompat.glass)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.leading, 16).padding(.trailing, 4)
            }
            Button { allCats = true } label: {
                HStack(spacing: 4) {
                    Image(systemName: "square.grid.2x2.fill").font(.system(size: 13)).foregroundColor(Theme.neonPink)
                    Text("全部 ▾").font(.system(size: 13, weight: .semibold)).foregroundColor(.white)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(LinearGradient(colors: [Color(hex: 0xFF3A2458), Color(hex: 0xFF2A1B44)], startPoint: .leading, endPoint: .trailing))
                .overlay(Capsule().stroke(Theme.neonPink.opacity(0.55), lineWidth: 0.8))
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 12)
        }
        .padding(.top, 8).padding(.bottom, 6)
    }

    private var content: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("精选歌单").font(.system(size: 18, weight: .bold)).foregroundColor(.white)
                    Spacer()
                    Text(cat.label).font(.system(size: 12)).foregroundColor(Theme.textDim)
                }
                .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 8)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(cards) { c in
                            let sel = featured?.id == c.id
                            VStack(alignment: .leading, spacing: 6) {
                                ZStack(alignment: .bottomTrailing) {
                                    Cover(url: c.coverUrl, radius: 14)
                                        .frame(width: 124, height: 124)
                                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(sel ? Theme.neonPink : Color.clear, lineWidth: 2))
                                    Button { detail = c; loadTracks(c) } label: {
                                        Image(systemName: "play.square.stack")
                                            .font(.system(size: 14)).foregroundColor(.white)
                                            .frame(width: 30, height: 30)
                                            .background(Color.black.opacity(0.6))
                                            .clipShape(Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .padding(6)
                                }
                                Text(c.name)
                                    .font(.system(size: 12))
                                    .foregroundColor(sel ? Theme.neonPink : .white)
                                    .lineLimit(2)
                                    .frame(width: 124, alignment: .leading)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { featured = c; loadFeatured(c) }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("推荐歌曲").font(.system(size: 18, weight: .bold)).foregroundColor(.white)
                        if let f = featured {
                            Text(f.name).font(.system(size: 12)).foregroundColor(Theme.textDim).lineLimit(1)
                        }
                    }
                    Spacer()
                    Button { if !featuredTracks.isEmpty { hub.playList(featuredTracks, 0) } } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "play.circle.fill")
                            Text("播放全部")
                        }
                        .foregroundColor(Theme.neonPink)
                    }
                }
                .padding(.leading, 16).padding(.trailing, 12).padding(.top, 18).padding(.bottom, 4)
                if featuredLoading {
                    HStack { Spacer(); ProgressView().tint(Theme.neonPink); Spacer() }.frame(height: 160)
                } else if featuredTracks.isEmpty {
                    Text("该歌单暂无歌曲，换一个歌单看看").foregroundColor(Theme.textDim).padding(16)
                } else {
                    ForEach(Array(featuredTracks.enumerated()), id: \.offset) { i, s in
                        SongRow(song: s, onTap: { hub.playList(featuredTracks, i) }, onAddPlaylist: { addSong = $0 })
                    }
                }
            }
            .padding(.bottom, 16)
        }
    }

    private var allCategoriesSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("全部分类").font(.system(size: 18, weight: .bold)).foregroundColor(.white)
                Text("当前：" + cat.label).font(.system(size: 12)).foregroundColor(Theme.neonCyan).padding(.top, 4).padding(.bottom, 8)
                ForEach(HallApi.groupOrder, id: \.self) { g in
                    let items = HallApi.categories.filter { $0.group == g }
                    if !items.isEmpty {
                        Text(g).font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.neonPink)
                            .padding(.top, 10).padding(.bottom, 8)
                        FlowLayout(spacing: 8) {
                            ForEach(items) { c in
                                Button {
                                    select(c)
                                    allCats = false
                                } label: {
                                    Text(c.label)
                                        .font(.system(size: 13))
                                        .foregroundColor(c.id == cat.id ? .white : Theme.textDim)
                                        .padding(.horizontal, 14).padding(.vertical, 8)
                                        .background(c.id == cat.id ? AnyShapeStyleCompat.pinkPurple : AnyShapeStyleCompat.glass)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                Spacer().frame(height: 24)
            }
            .padding(.horizontal, 18).padding(.top, 20)
        }
        .background(Theme.cardBg.ignoresSafeArea())
        .presentationDetents([.large])
    }

    private func select(_ c: HallCategory) {
        if c.id == cat.id { return }
        cat = c
        loadCategory()
    }

    private func loadCategory() {
        loadSeq += 1
        let seq = loadSeq
        let c = cat
        loading = true
        featured = nil
        featuredTracks = []
        DispatchQueue.global(qos: .userInitiated).async {
            let r = HallApi.playlists(c)
            DispatchQueue.main.async {
                if seq != loadSeq { return }
                cards = r
                loading = false
                if let f = r.first {
                    featured = f
                    loadFeatured(f)
                }
            }
        }
    }

    private func loadFeatured(_ f: PlaylistCard) {
        featuredSeq += 1
        let seq = featuredSeq
        featuredLoading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let r = HallApi.tracks(f.id).1
            DispatchQueue.main.async {
                if seq != featuredSeq { return }
                featuredTracks = r
                featuredLoading = false
            }
        }
    }

    private func loadTracks(_ c: PlaylistCard) {
        tracksLoading = true
        tracks = []
        DispatchQueue.global(qos: .userInitiated).async {
            let r = HallApi.tracks(c.id).1
            DispatchQueue.main.async {
                tracks = r
                tracksLoading = false
            }
        }
    }
}
