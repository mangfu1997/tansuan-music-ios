import Foundation

/// 同步歌词 + 中文翻译 + 永久绑定（移植安卓 LyricsEngine.kt）
final class LyricsEngine {
    static let shared = LyricsEngine()
    let dir: URL
    let transDir: URL

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        dir = base.appendingPathComponent("lyrics", isDirectory: true)
        transDir = base.appendingPathComponent("lyric_trans", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: transDir, withIntermediateDirectories: true)
    }

    func fileFor(_ song: Song) -> URL { dir.appendingPathComponent(SourceEngine.md5Hex(song.songKey) + ".lrc") }

    func cached(_ song: Song) -> ParsedLyrics? {
        let f = fileFor(song)
        guard let data = try? Data(contentsOf: f) else { return nil }
        let o = JSON.parse(data)
        guard o.dict != nil else { return nil }
        var p = LrcParser.parse(o["lrc"].string, source: o["source"].string)
        let t = o["tlyric"].string
        if !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { p = LrcParser.mergeTranslations(p, LrcParser.parse(t)) }
        return p
    }

    func store(_ song: Song, _ lrc: String, _ tlyric: String, _ source: String) {
        let s = JSON.stringify(["lrc": lrc, "tlyric": tlyric, "source": source])
        try? s.write(to: fileFor(song), atomically: true, encoding: .utf8)
    }

    /// 手动绑定的原始 JSON -> 歌词
    static func parseBound(_ raw: String) -> ParsedLyrics? {
        let o = JSON.parse(raw)
        guard o.dict != nil else { return nil }
        var p = LrcParser.parse(o["lrc"].string, source: "手动选择")
        let t = o["tlyric"].string
        if !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { p = LrcParser.mergeTranslations(p, LrcParser.parse(t)) }
        return p.isEmpty ? nil : p
    }

    /// 按绑定优先：手动选择的歌词 > 当前播放源 > 网易云 > 酷狗 > QQ > LRCLIB
    func load(_ song: Song, _ playedPlatform: String, boundRaw: String?) -> ParsedLyrics {
        if let b = boundRaw, let p = LyricsEngine.parseBound(b) { return withTranslation(song, p) }
        if let c = cached(song), !c.isEmpty { return withTranslation(song, c) }
        if song.isLocal, let path = LocalFiles.path(for: song.localUri) {
            let side = (path as NSString).deletingPathExtension + ".lrc"
            if let txt = try? String(contentsOfFile: side, encoding: .utf8) {
                return withTranslation(song, LrcParser.parse(txt, source: "本地歌词"))
            }
        }
        var order: [String] = []
        for p in [playedPlatform, Platforms.netease, Platforms.kugou, Platforms.qq] where !order.contains(p) { order.append(p) }
        for p in order {
            if let r = fetchFrom(p, song), !r.0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                var parsed = LrcParser.parse(r.0, source: Platforms.label(p))
                if !parsed.isEmpty && parsed.synced {
                    store(song, r.0, r.1, Platforms.label(p))
                    if !r.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        parsed = LrcParser.mergeTranslations(parsed, LrcParser.parse(r.1))
                    }
                    return withTranslation(song, parsed)
                }
            }
        }
        if let lr = lrclib(song), !lr.isEmpty { return withTranslation(song, lr) }
        return ParsedLyrics()
    }

    func fetchFrom(_ p: String, _ song: Song) -> (String, String)? {
        let q = (song.title + " " + song.artist).trimmingCharacters(in: .whitespaces)
        switch p {
        case Platforms.netease:
            var id: String? = nil
            if song.platform == Platforms.netease && song.id.hasPrefix("ne_") { id = song.id.removingPrefix("ne_") }
            else {
                let hits = SourceEngine.searchNetease(q, 5)
                let best = hits.max { (SourceEngine.score($0.title, $0.artist, song.title, song.artist) ?? -1) < (SourceEngine.score($1.title, $1.artist, song.title, song.artist) ?? -1) }
                id = best?.id.removingPrefix("ne_")
            }
            guard let i = id, !i.isEmpty else { return nil }
            return neteaseLyric(i)
        case Platforms.kugou:
            var hash: String? = nil
            if song.platform == Platforms.kugou && song.id.hasPrefix("kg_") { hash = song.id.removingPrefix("kg_") }
            else { hash = SourceEngine.searchKugou(q, 5).first?.hash }
            guard let h = hash, !h.isEmpty else { return nil }
            guard let l = kugouLyric(h, song.durationMs) else { return nil }
            return (l, "")
        case Platforms.qq:
            var mid: String? = nil
            if song.platform == Platforms.qq && song.id.hasPrefix("qq_") && !song.id.hasPrefix("qq_jx_") { mid = song.id.removingPrefix("qq_") }
            else { mid = SourceEngine.searchQq(q, 5).first?.id.removingPrefix("qq_") }
            guard let m = mid, !m.isEmpty else { return nil }
            return qqLyric(m)
        case Platforms.joox:
            if song.platform == Platforms.joox { return GdStudio.shared.lyric("joox", song.id.removingPrefix("jx_")) }
            return nil
        default:
            return nil
        }
    }

    func neteaseLyric(_ id: String) -> (String, String)? {
        guard let j = Http.json(Http.get("https://music.163.com/api/song/lyric?id=" + id + "&lv=1&kv=1&tv=-1",
                                         headers: ["Referer": "https://music.163.com/", "Cookie": "appver=2.0.2"])) else { return nil }
        let lrc = j["lrc"]["lyric"].string
        let tl = j["tlyric"]["lyric"].string
        return lrc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : (lrc, tl)
    }

    func kugouLyric(_ hash: String, _ durationMs: Int64) -> String? {
        guard let j = Http.json(Http.get("http://krcs.kugou.com/search?ver=1&man=yes&client=mobi&keyword=&duration=\(max(0, durationMs))&hash=" + hash)) else { return nil }
        let c0 = j["candidates"][0]
        guard c0.dict != nil else { return nil }
        guard let d = Http.json(Http.get("http://lyrics.kugou.com/download?ver=1&client=pc&id=" + c0["id"].string + "&accesskey=" + c0["accesskey"].string + "&fmt=lrc&charset=utf8")) else { return nil }
        let b64 = d["content"].string
        if b64.isEmpty { return nil }
        guard let data = Data(base64Encoded: b64, options: [.ignoreUnknownCharacters]) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func qqLyric(_ mid: String) -> (String, String)? {
        guard let j = Http.json(Http.get("https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg?songmid=" + mid + "&format=json&nobase64=0&g_tk=5381",
                                         headers: ["Referer": "https://y.qq.com/"])) else { return nil }
        func dec(_ s: String) -> String {
            guard let d = Data(base64Encoded: s, options: [.ignoreUnknownCharacters]) else { return "" }
            return String(data: d, encoding: .utf8) ?? ""
        }
        let l = dec(j["lyric"].string)
        return l.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : (l, dec(j["trans"].string))
    }

    func lrclib(_ song: Song) -> ParsedLyrics? {
        let url = "https://lrclib.net/api/search?track_name=" + Http.enc(song.title) + "&artist_name=" + Http.enc(song.artist.before("/"))
        guard let arr = Http.jsonArray(Http.get(url, headers: ["User-Agent": "TansuanMusic/1.0 (https://hdxruanjian.com)"])) else { return nil }
        for o in arr.items {
            let synced = o["syncedLyrics"].string
            if !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return LrcParser.parse(synced, source: "LRCLIB") }
        }
        for o in arr.items {
            let plain = o["plainLyrics"].string
            if !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return LrcParser.parse(plain, source: "LRCLIB") }
        }
        return nil
    }

    /// 手动搜索歌词候选
    func searchCandidates(_ query: String) -> [LyricCandidateItem] {
        var out: [LyricCandidateItem] = []
        for s in SourceEngine.searchNetease(query, 10) {
            out.append(LyricCandidateItem(source: Platforms.netease, id: s.id.removingPrefix("ne_"), title: s.title, artist: s.artist))
        }
        for c in SourceEngine.searchKugou(query, 8) {
            out.append(LyricCandidateItem(source: Platforms.kugou, id: c.hash, title: c.title, artist: c.artist, extra: String(c.durationMs)))
        }
        for s in SourceEngine.searchQq(query, 8) where !s.id.hasPrefix("qq_jx_") {
            out.append(LyricCandidateItem(source: Platforms.qq, id: s.id.removingPrefix("qq_"), title: s.title, artist: s.artist))
        }
        return out
    }

    func fetchCandidate(_ c: LyricCandidateItem) -> (ParsedLyrics, String)? {
        var r: (String, String)? = nil
        switch c.source {
        case Platforms.netease: r = neteaseLyric(c.id)
        case Platforms.kugou:
            if let l = kugouLyric(c.id, Int64(c.extra) ?? 0) { r = (l, "") }
        case Platforms.qq: r = qqLyric(c.id)
        default: break
        }
        guard let rr = r else { return nil }
        var p = LrcParser.parse(rr.0, source: Platforms.label(c.source))
        if !rr.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { p = LrcParser.mergeTranslations(p, LrcParser.parse(rr.1)) }
        let raw = JSON.stringify(["lrc": rr.0, "tlyric": rr.1])
        return (p, raw)
    }

    func bindRaw(_ song: Song, _ raw: String) {
        let o = JSON.parse(raw)
        guard o.dict != nil else { return }
        store(song, o["lrc"].string, o["tlyric"].string, "手动选择")
    }

    // MARK: 翻译

    func withTranslation(_ song: Song, _ p: ParsedLyrics) -> ParsedLyrics {
        if p.lines.isEmpty || p.lines.contains(where: { !$0.translation.trimmingCharacters(in: .whitespaces).isEmpty }) { return p }
        if !LrcParser.needsChineseTranslation(p.lines) { return p }
        let f = transDir.appendingPathComponent(SourceEngine.md5Hex(song.songKey) + ".json")
        var translated: [String]? = nil
        if let data = try? Data(contentsOf: f) {
            let a = JSON.parse(data)
            if a.array != nil { translated = a.items.map { $0.string } }
        }
        if translated == nil || translated!.count != p.lines.count {
            translated = translateLines(p.lines.map { $0.text })
            if let t = translated { try? JSON.stringify(t).write(to: f, atomically: true, encoding: .utf8) }
        }
        guard let tr = translated, tr.count == p.lines.count else { return p }
        var out = p
        out.lines = p.lines.enumerated().map { (i, l) in
            var x = l
            x.translation = tr[i] != l.text ? tr[i] : ""
            return x
        }
        return out
    }

    func translateLines(_ lines: [String]) -> [String]? {
        if lines.isEmpty { return nil }
        // clients5：整批
        let q = lines.joined(separator: "\n")
        let url = "https://clients5.google.com/translate_a/t?client=dict-chrome-ex&sl=auto&tl=zh-CN&q=" + Http.enc(q)
        if let body = Http.get(url), let text = extractClients5(body) {
            let parts = text.components(separatedBy: "\n")
            if parts.count == lines.count { return parts.map { $0.trimmingCharacters(in: .whitespaces) } }
        }
        // gtx 逐段
        var out: [String] = []
        var idx = 0
        while idx < lines.count {
            let chunk = Array(lines[idx..<min(lines.count, idx + 12)])
            idx += 12
            let cq = chunk.joined(separator: "\n")
            guard let body = Http.get("https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=zh-CN&dt=t&q=" + Http.enc(cq)) else { return nil }
            let arr = JSON.parse(body)
            let segs = arr[0]
            guard segs.array != nil else { return nil }
            let sb = segs.items.map { $0[0].string }.joined()
            let parts = sb.components(separatedBy: "\n")
            if parts.count != chunk.count { return nil }
            out.append(contentsOf: parts.map { $0.trimmingCharacters(in: .whitespaces) })
        }
        return out.count == lines.count ? out : nil
    }

    func extractClients5(_ body: String) -> String? {
        let a = JSON.parse(body)
        guard let arr = a.array, let first = arr.first else { return nil }
        if let s = first as? String { return s }
        if first is [Any] { return JSON(first)[0].string }
        return nil
    }
}

/// 本地文件路径工具：存储相对路径，避免沙盒路径变化
enum LocalFiles {
    static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
    }

    /// localUri 可能是 "file:///..."、绝对路径或相对 Documents 的路径
    static func path(for localUri: String) -> String? {
        if localUri.isEmpty { return nil }
        if localUri.hasPrefix("file://") { return URL(string: localUri)?.path ?? localUri.removingPrefix("file://") }
        if localUri.hasPrefix("/") { return localUri }
        return documents.appendingPathComponent(localUri).path
    }

    static func url(for localUri: String) -> URL? {
        guard let p = path(for: localUri) else { return nil }
        return URL(fileURLWithPath: p)
    }
}
