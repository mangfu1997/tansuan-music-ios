import SwiftUI

struct SearchScreen: View {
    @EnvironmentObject var hub: PlayerHub
    @State private var query = ""
    @State private var filter = "all"
    @State private var results: [Song] = []
    @State private var searching = false
    @State private var history: [String] = []
    @State private var suggestions: [String] = []
    @State private var searched = ""
    @State private var addSong: Song? = nil
    @State private var searchSeq = 0
    @State private var suggestSeq = 0
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundColor(Theme.neonCyan)
                TextField("", text: $query, prompt: Text("搜索歌曲、歌手").foregroundColor(Theme.textDim))
                    .foregroundColor(.white)
                    .focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .onSubmit { doSearch(query) }
                if !query.isEmpty {
                    Button {
                        query = ""; searched = ""; results = []; suggestions = []
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(Theme.textDim)
                    }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .background(Theme.cardBg)
            .overlay(Capsule().stroke(focused ? Theme.neonPink : Theme.glass, lineWidth: 1))
            .clipShape(Capsule())
            .padding(.horizontal, 14).padding(.vertical, 10)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(["all"] + Platforms.all, id: \.self) { p in
                        let sel = p == filter
                        Button {
                            filter = p
                            if !searched.isEmpty { doSearch(searched) }
                        } label: {
                            Text(p == "all" ? "全部" : Platforms.label(p))
                                .font(.system(size: 13))
                                .foregroundColor(sel ? .white : Theme.textDim)
                                .padding(.horizontal, 13).padding(.vertical, 6)
                                .background(sel ? platformColor(p).opacity(0.55) : Theme.glass)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
            }
            Spacer().frame(height: 6)

            if !suggestions.isEmpty && query != searched {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(suggestions, id: \.self) { s in
                            Button { doSearch(s.before(" - ")) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "magnifyingglass").font(.system(size: 15)).foregroundColor(Theme.textDim)
                                    Text(s).foregroundColor(.white).lineLimit(1)
                                    Spacer()
                                }
                                .padding(.horizontal, 20).padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            } else if searched.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if !history.isEmpty {
                            HStack {
                                Text("搜索历史").font(.system(size: 16, weight: .semibold)).foregroundColor(.white)
                                Spacer()
                                Button("清空") { hub.prefs.clearHistory(); history = [] }.foregroundColor(Theme.neonPink)
                            }
                            FlowLayout(spacing: 8) {
                                ForEach(history, id: \.self) { h in
                                    HStack(spacing: 4) {
                                        Text(h).font(.system(size: 13)).foregroundColor(.white).lineLimit(1)
                                        Button { history = hub.prefs.removeHistory(h) } label: {
                                            Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundColor(Theme.textDim)
                                        }
                                    }
                                    .padding(.leading, 12).padding(.trailing, 8).padding(.vertical, 6)
                                    .background(Theme.glass)
                                    .clipShape(Capsule())
                                    .onTapGesture { doSearch(h) }
                                }
                            }
                        } else {
                            Text("输入关键词开始搜歌").foregroundColor(Theme.textDim).padding(.top, 20)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            } else if searching {
                Spacer(); ProgressView().tint(Theme.neonPink); Spacer()
            } else if results.isEmpty {
                Spacer()
                Text("没有找到相关歌曲，换个来源试试").foregroundColor(Theme.textDim)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(results.enumerated()), id: \.offset) { i, s in
                            SongRow(song: s, onTap: { hub.playList(results, i) }, onAddPlaylist: { addSong = $0 })
                        }
                    }
                }
                .scrollDismissesKeyboard(.immediately)
            }
        }
        .onAppear { history = hub.prefs.searchHistory() }
        .onChange(of: query) { q in scheduleSuggest(q) }
        .sheet(item: $addSong) { s in AddToPlaylistSheet(song: s) }
    }

    private func scheduleSuggest(_ q: String) {
        if q.trimmingCharacters(in: .whitespaces).isEmpty { searched = "" }
        if q.trimmingCharacters(in: .whitespaces).isEmpty || q == searched { suggestions = []; return }
        suggestSeq += 1
        let seq = suggestSeq
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            if seq != suggestSeq { return }
            let t = q.trimmingCharacters(in: .whitespaces)
            DispatchQueue.global(qos: .userInitiated).async {
                let r = SuggestApi.suggest(t)
                DispatchQueue.main.async {
                    if seq == suggestSeq && query == q { suggestions = r }
                }
            }
        }
    }

    private func doSearch(_ q: String) {
        let t = q.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return }
        focused = false
        query = t
        searched = t
        suggestions = []
        history = hub.prefs.addHistory(t)
        searching = true
        searchSeq += 1
        let seq = searchSeq
        let order = hub.effectiveOrder
        let f = filter
        DispatchQueue.global(qos: .userInitiated).async {
            let r = f == "all" ? SourceEngine.searchAll(t, order, limit: 20) : SourceEngine.search(f, t, limit: 30)
            DispatchQueue.main.async {
                if seq != searchSeq { return }
                results = r
                searching = false
            }
        }
    }
}
