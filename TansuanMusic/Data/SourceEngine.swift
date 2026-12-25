import Foundation
import CryptoKit

struct KgCand {
    var hash: String
    var hash320: String
    var title: String
    var artist: String
    var album: String
    var durationMs: Int64
    var privilege: Int
    var cover: String
}

/// 多平台搜索 + 播放地址解析（移植安卓 SourceEngine.kt）
enum SourceEngine {
    static let cnIP = ["X-Real-IP": "211.161.244.70", "X-Forwarded-For": "211.161.244.70"]
    static let neRef = ["Referer": "https://music.163.com/"]
    static var neRefCN: [String: String] {
        var h = neRef
        for (k, v) in cnIP { h[k] = v }
        return h
    }

    static func headersFor(_ platform: String, _ url: String) -> [String: String] {
        var h: [String: String] = ["User-Agent": Http.ua]
        if platform == Platforms.bilibili || url.contains("bilivideo") || url.contains("bilibili") {
            h["Referer"] = "https://www.bilibili.com/"
        } else if platform == Platforms.netease || url.contains("music.126.net") {
            h["Referer"] = "https://music.163.com/"
        } else if platform == Platforms.qq || url.contains("qq.com") {
            h["Referer"] = "https://y.qq.com/"
        } else if platform == Platforms.youtube || url.contains("googlevideo") {
            h["User-Agent"] = "com.google.android.youtube/19.29.1 (Linux; U; Android 14) gzip"
        }
        return h
    }

    static func search(_ platform: String, _ query: String, limit: Int = 20) -> [Song] {
        switch platform {
        case Platforms.netease: return searchNetease(query, limit)
        case Platforms.kugou:
            return searchKugou(query, limit).map {
                Song(id: "kg_" + $0.hash, title: $0.title, artist: $0.artist, album: $0.album, durationMs: $0.durationMs,
                     coverUrl: $0.cover, platform: Platforms.kugou)
            }
        case Platforms.qq: return searchQq(query, limit)
        case Platforms.kuwo: return searchKuwo(query, limit)
        case Platforms.joox: return searchJoox(query, limit)
        case Platforms.bilibili: return searchBilibili(query, limit)
        case Platforms.youtube: return YoutubeEngine.search(query, limit)
        default: return []
        }
    }

    /// 全部：并发搜索各平台并按歌名+歌手去重，按优先顺序交错排列
    static func searchAll(_ query: String, _ order: [String], limit: Int = 20) -> [Song] {
        let lock = NSLock()
        var byPlatform: [String: [Song]] = [:]
        DispatchQueue.concurrentPerform(iterations: order.count) { i in
            let p = order[i]
            let r = search(p, query, limit: limit)
            lock.lock(); byPlatform[p] = r; lock.unlock()
        }
        var seen = Set<String>()
        var out: [Song] = []
        var i = 0
        while out.count < limit * 2 {
            var any = false
            for p in order {
                guard let l = byPlatform[p] else { continue }
                if i < l.count {
                    any = true
                    let s = l[i]
                    if seen.insert(s.songKey).inserted { out.append(s) }
                }
            }
            if !any { break }
            i += 1
        }
        return out
    }

    static func joinNames(_ arr: JSON) -> String {
        guard arr.array != nil else { return "" }
        return arr.items.map { $0["name"].string }.filter { !$0.isEmpty }.joined(separator: "/")
    }

    static func searchNetease(_ query: String, _ limit: Int) -> [Song] {
        let body = Http.postForm("https://music.163.com/api/cloudsearch/pc",
                                 ["s": query, "type": "1", "limit": String(limit), "offset": "0"], headers: neRef)
        guard let songs = Http.json(body)?["result"]["songs"], songs.array != nil else { return [] }
        var out: [Song] = []
        for s in songs.items {
            let al = s["al"]
            var cover = al["picUrl"].string
            if !cover.isEmpty { cover = Http.https(cover) + (cover.contains("?") ? "&" : "?") + "param=400y400" }
            out.append(Song(id: "ne_" + String(s["id"].int64), title: s["name"].string, artist: joinNames(s["ar"]),
                            album: al["name"].string, durationMs: s["dt"].int64, coverUrl: cover, platform: Platforms.netease))
        }
        return out
    }

    static func searchKugou(_ query: String, _ limit: Int) -> [KgCand] {
        let url = "http://mobilecdn.kugou.com/api/v3/search/song?format=json&keyword=" + Http.enc(query) + "&page=1&pagesize=\(limit)&showtype=1"
        guard let info = Http.json(Http.get(url))?["data"]["info"], info.array != nil else { return [] }
        var out: [KgCand] = []
        for s in info.items {
            var rows: [JSON] = [s]
            let g = s["group"]
            if g.array != nil { for k in g.items where k.dict != nil { rows.append(k) } }
            for row in rows {
                let h = row["hash"].string.trimmingCharacters(in: .whitespaces)
                if h.isEmpty { continue }
                out.append(KgCand(hash: h, hash320: row["320hash"].string.trimmingCharacters(in: .whitespaces),
                                  title: row["songname"].string.ifEmpty(row["filename"].string),
                                  artist: row["singername"].string, album: row["album_name"].string,
                                  durationMs: Int64(row["duration"].double * 1000), privilege: row["privilege"].int, cover: ""))
            }
        }
        return out
    }

    static func searchQq(_ query: String, _ limit: Int) -> [Song] {
        var out: [Song] = []
        let url = "https://c.y.qq.com/soso/fcgi-bin/client_search_cp?w=" + Http.enc(query) + "&format=json&p=1&n=\(limit)&cr=1&new_json=1"
        var txt = (Http.get(url, headers: ["Referer": "https://y.qq.com/"]) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if txt.hasPrefix("callback(") {
            txt = String(txt.dropFirst("callback(".count))
            if txt.hasSuffix(")") { txt = String(txt.dropLast()) }
        }
        if let list = Http.json(txt)?["data"]["song"]["list"], list.array != nil {
            for s in list.items {
                let mid = s["mid"].string
                if mid.isEmpty { continue }
                let alb = s["album"]
                let amid = alb["mid"].string
                out.append(Song(id: "qq_" + mid, title: s["title"].string.ifEmpty(s["name"].string), artist: joinNames(s["singer"]),
                                album: alb["name"].string, durationMs: s["interval"].int64 * 1000,
                                coverUrl: amid.isEmpty ? "" : "https://y.gtimg.cn/music/photo_new/T002R300x300M000" + amid + ".jpg",
                                platform: Platforms.qq))
            }
        }
        if out.isEmpty {
            let body: [String: Any] = ["req_0": ["module": "music.adaptor.SearchAdaptor", "method": "do_search_v2",
                                                 "param": ["search_type": 0, "query": query, "page_num": 1, "num_per_page": limit]]]
            if let items = Http.json(Http.postJson("https://u.y.qq.com/cgi-bin/musicu.fcg", JSON.stringify(body), headers: ["Referer": "https://y.qq.com/"]))?["req_0"]["data"]["body"]["item_song"]["items"], items.array != nil {
                for s in items.items {
                    let mid = s["mid"].string
                    if mid.isEmpty { continue }
                    let alb = s["album"]
                    let amid = alb["mid"].string
                    out.append(Song(id: "qq_" + mid, title: s["title"].string.ifEmpty(s["name"].string), artist: joinNames(s["singer"]),
                                    album: alb["name"].string, durationMs: s["interval"].int64 * 1000,
                                    coverUrl: amid.isEmpty ? "" : "https://y.gtimg.cn/music/photo_new/T002R300x300M000" + amid + ".jpg",
                                    platform: Platforms.qq))
                }
            }
        }
        return out
    }

    static func unescape(_ s: String) -> String {
        s.replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"").trimmingCharacters(in: .whitespaces)
    }

    static func searchKuwo(_ query: String, _ limit: Int) -> [Song] {
        let url = "http://search.kuwo.cn/r.s?all=" + Http.enc(query) + "&ft=music&itemset=web_2013&client=kt&pn=0&rn=\(limit)&rformat=json&encoding=utf8"
        let raw = (Http.get(url) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var data = Http.json(raw)
        if data == nil && !raw.isEmpty { data = Http.json(raw.replacingOccurrences(of: "'", with: "\"")) }
        guard let list = data?["abslist"], list.array != nil else { return [] }
        var out: [Song] = []
        for it in list.items {
            let rid = it["MUSICRID"].string.replacingOccurrences(of: "MUSIC_", with: "").trimmingCharacters(in: .whitespaces)
            let name = unescape(it["SONGNAME"].string.ifEmpty(it["NAME"].string))
            if rid.isEmpty || name.isEmpty { continue }
            out.append(Song(id: "kw_" + rid, title: name, artist: unescape(it["ARTIST"].string), album: unescape(it["ALBUM"].string),
                            durationMs: Int64(Double(it["DURATION"].string) ?? 0) * 1000, platform: Platforms.kuwo))
        }
        return out
    }

    static func searchJoox(_ query: String, _ limit: Int) -> [Song] {
        var out: [Song] = []
        let url = "https://cache.api.joox.com/openjoox/v3/search?country=hk&lang=zh_tw&keyword=" + Http.enc(query) + "&type=all"
        if let secs = Http.json(Http.get(url))?["section_list"], secs.array != nil {
            outer: for a in secs.items {
                let items = a["item_list"]
                guard items.array != nil else { continue }
                for b in items.items {
                    let songs = b["song"]
                    guard songs.array != nil else { continue }
                    for c in songs.items {
                        let si = c["song_info"]
                        guard si.dict != nil else { continue }
                        let sid = si["id"].string
                        let name = si["name"].string
                        if sid.isEmpty || name.isEmpty { continue }
                        var cover = ""
                        var imgs = si["image_list"]
                        if imgs.array == nil { imgs = si["images"] }
                        if imgs.count > 0 { cover = imgs[imgs.count - 1]["url"].string }
                        let dur = Int64(si["play_duration"].double(si["duration"].double) * 1000)
                        out.append(Song(id: "jx_" + sid, title: name, artist: joinNames(si["artist_list"]), album: si["album_name"].string,
                                        durationMs: dur, coverUrl: Http.https(cover), platform: Platforms.joox))
                        if out.count >= limit { break outer }
                    }
                }
            }
        }
        if out.isEmpty {
            for it in GdStudio.shared.search("joox", query, count: limit) {
                out.append(Song(id: "jx_" + it.id, title: it.title, artist: it.artist, album: it.album, platform: Platforms.joox))
            }
        }
        return out
    }

    static func biliDuration(_ s: String) -> Int64 {
        var sec: Int64 = 0
        for p in s.components(separatedBy: ":") {
            if let v = Int64(p.trimmingCharacters(in: .whitespaces)) { sec = sec * 60 + v }
        }
        return sec * 1000
    }

    static func searchBilibili(_ query: String, _ limit: Int) -> [Song] {
        let url = "https://api.bilibili.com/x/web-interface/search/type?search_type=video&keyword=" + Http.enc(query) + "&page=1&page_size=\(max(limit, 10))"
        guard let res = Http.json(Http.get(url, headers: ["Referer": "https://search.bilibili.com/", "Cookie": "buvid3=infoc;"]))?["data"]["result"],
              res.array != nil else { return [] }
        var out: [Song] = []
        for it in res.items {
            let bvid = it["bvid"].string
            if bvid.isEmpty { continue }
            let rawT = it["title"].string.strippedTags
            let author = it["author"].string
            let (t, a) = splitTitleArtist(rawT, author)
            out.append(Song(id: "bili_" + bvid, title: t.ifEmpty(rawT), artist: a.ifEmpty(author), durationMs: biliDuration(it["duration"].string),
                            coverUrl: Http.https(it["pic"].string), platform: Platforms.bilibili))
            if out.count >= limit { break }
        }
        return out
    }

    static func splitTitleArtist(_ raw: String, _ fallbackArtist: String) -> (String, String) {
        let t = raw.replacingOccurrences(of: "[【\\[].*?[】\\]]", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        let chars = Array(t)
        for sep in [" - ", "-", " — ", "–"] {
            if let r = t.range(of: sep) {
                let idx = t.distance(from: t.startIndex, to: r.lowerBound)
                if idx > 0 && idx < chars.count - sep.count {
                    let title = String(t[r.upperBound...]).trimmingCharacters(in: .whitespaces)
                    let artist = String(t[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
                    return (title, artist)
                }
            }
        }
        return (t, fallbackArtist)
    }

    // MARK: 匹配打分

    static func norm(_ s: String) -> String { s.lowercased().filter { !$0.isWhitespace } }

    static let badVersion = try? NSRegularExpression(pattern: "dj|live|现场|remix|伴奏|片段|铃声|cover|翻自|加速|慢速|0\\.8x|1\\.1x|钢琴|纯音乐|karaoke", options: [.caseInsensitive])

    static func badVersionMatch(_ s: String) -> String? {
        guard let re = badVersion else { return nil }
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, options: [], range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: m.range)
    }

    static func score(_ candTitle: String, _ candArtist: String, _ title: String, _ artist: String) -> Double? {
        let ct = norm(candTitle); let t = norm(title)
        if ct.isEmpty || t.isEmpty { return nil }
        var sc: Double
        if ct == t { sc = 60 }
        else if ct.hasPrefix(t) || t.hasPrefix(ct) { sc = 48 }
        else if ct.contains(t) || t.contains(ct) { sc = 40 }
        else { return nil }
        let ca = norm(candArtist)
        let primary = norm(artist.components(separatedBy: CharacterSet(charactersIn: "/&、")).first ?? "")
        if !primary.isEmpty {
            if ca.contains(primary) || (!ca.isEmpty && primary.contains(ca)) { sc += 30 }
            else if ct.contains(primary) { sc += 15 }
            else { sc -= 10 }
        }
        return sc
    }

    static func durationPenalty(_ cand: Int64, _ want: Int64) -> Double? {
        if want >= 60000 && cand > 0 {
            let diff = abs(Double(cand - want)) / 1000.0
            if diff > max(20.0, Double(want) / 1000.0 * 0.18) { return nil }
            if diff <= 5 { return -12.0 }
        }
        return 0.0
    }

    // MARK: 解析

    static func resolve(_ song: Song, _ quality: Quality, _ order: [String], forcePlatform: String? = nil, locked: String? = nil) -> ResolvedAudio? {
        if song.isLocal { return ResolvedAudio(url: song.localUri.ifEmpty(song.id), platform: Platforms.local, sourceId: song.id, qualityLabel: "本地") }
        var attempts: [String] = []
        if let first = forcePlatform ?? locked { attempts.append(first) }
        else if Platforms.all.contains(song.platform) { attempts.append(song.platform) }
        for p in order where !attempts.contains(p) { attempts.append(p) }
        for p in attempts {
            if let r = resolveOn(p, song, quality) { return r }
        }
        return nil
    }

    static func resolveOn(_ platform: String, _ song: Song, _ quality: Quality) -> ResolvedAudio? {
        switch platform {
        case Platforms.netease: return resolveNetease(song, quality)
        case Platforms.kugou: return resolveKugou(song, quality)
        case Platforms.joox: return resolveGd("joox", song, quality)
        case Platforms.qq: return resolveQq(song, quality)
        case Platforms.kuwo: return resolveKuwo(song)
        case Platforms.bilibili: return resolveBilibili(song)
        case Platforms.youtube: return resolveYoutube(song)
        default: return nil
        }
    }

    static func brChain(_ q: Quality) -> [Int] {
        switch q {
        case .lossless: return [740, 320, 128]
        case .high: return [320, 128]
        case .standard: return [128, 320]
        }
    }

    static func qLabel(_ br: Int) -> String {
        if br >= 700 { return "无损" }
        if br >= 256 { return "高清 320k" }
        if br > 0 { return "标清 \(br)k" }
        return ""
    }

    static func resolveNetease(_ song: Song, _ quality: Quality) -> ResolvedAudio? {
        var ids: [String] = []
        if song.platform == Platforms.netease && song.id.hasPrefix("ne_") { ids.append(song.id.removingPrefix("ne_")) }
        if ids.isEmpty { ids.append(contentsOf: neteaseOfficialIds(song)) }
        for br in brChain(quality) {
            for sid in ids.prefix(3) {
                let u = neteaseDirectUrl(sid, br)
                if !u.isEmpty {
                    let c = NeteaseCdn.candidates(u)
                    return ResolvedAudio(url: c.first ?? u, platform: Platforms.netease, sourceId: "ne_" + sid, qualityLabel: qLabel(br),
                                         headers: headersFor(Platforms.netease, u), candidates: c)
                }
            }
        }
        var gdIds: [String] = []
        if song.platform == Platforms.netease && song.id.hasPrefix("ne_") { gdIds.append(song.id.removingPrefix("ne_")) }
        if gdIds.isEmpty {
            let hits = GdStudio.shared.search("netease", (song.title + " " + song.artist).trimmingCharacters(in: .whitespaces))
            let scored = hits.compactMap { h -> (Double, String)? in
                guard let s = score(h.title, h.artist, song.title, song.artist) else { return nil }
                return (s, h.id)
            }.filter { $0.0 >= 35 }.sorted { $0.0 > $1.0 }.prefix(2)
            for s in scored { gdIds.append(s.1) }
        }
        for br in brChain(quality) {
            for sid in gdIds {
                guard let r = GdStudio.shared.url("netease", sid, br) else { continue }
                let c = NeteaseCdn.candidates(r.0)
                return ResolvedAudio(url: c.first ?? r.0, platform: Platforms.netease, sourceId: "ne_" + sid,
                                     qualityLabel: qLabel(r.1 > 0 ? r.1 : br), headers: headersFor(Platforms.netease, r.0), candidates: c)
            }
        }
        return nil
    }

    static func neteaseOfficialIds(_ song: Song) -> [String] {
        let q = (song.title + " " + song.artist).trimmingCharacters(in: .whitespaces)
        let body = Http.get("https://music.163.com/api/search/get/web?s=" + Http.enc(q) + "&type=1&limit=10&offset=0", headers: neRefCN)
        guard let songs = Http.json(body)?["result"]["songs"], songs.array != nil else { return [] }
        var scored: [(Double, String)] = []
        for (i, s) in songs.items.enumerated() {
            let artist = joinNames(s["artists"])
            guard var sc = score(s["name"].string, artist, song.title, song.artist) else { continue }
            if sc < 35 { continue }
            guard let dp = durationPenalty(s["duration"].int64, song.durationMs) else { continue }
            sc -= dp
            let fee = s["fee"].int
            if fee == 0 || fee == 8 { sc += 4 }
            scored.append((sc - Double(i) * 0.5, String(s["id"].int64)))
        }
        var seen = Set<String>()
        return scored.sorted { $0.0 > $1.0 }.map { $0.1 }.filter { seen.insert($0).inserted }.prefix(3).map { $0 }
    }

    static func neteaseDirectUrl(_ sid: String, _ br: Int) -> String {
        if sid.isEmpty || !sid.allSatisfy({ $0.isNumber }) { return "" }
        let body = Http.get("https://music.163.com/api/song/enhance/player/url?ids=[\(sid)]&br=\(br * 1000)", headers: neRefCN)
        guard let d0 = Http.json(body)?["data"][0], d0.dict != nil else { return "" }
        let u = d0["url"].string
        if u.hasPrefix("http") && d0["freeTrialInfo"].isNull {
            let size = d0["size"].int64
            let time = d0["time"].int64
            if time >= 1 && time <= 35000 && size < 1_500_000 { return "" }
            return u
        }
        return ""
    }

    static func md5Hex(_ s: String) -> String {
        Insecure.MD5.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func resolveKugou(_ song: Song, _ quality: Quality) -> ResolvedAudio? {
        var cands: [KgCand] = []
        if song.platform == Platforms.kugou && song.id.hasPrefix("kg_") {
            cands.append(KgCand(hash: song.id.removingPrefix("kg_"), hash320: "", title: song.title, artist: song.artist,
                                album: song.album, durationMs: song.durationMs, privilege: 0, cover: ""))
        }
        var rows: [KgCand] = []
        var queries: [String] = []
        for q in [(song.title + " " + song.artist).trimmingCharacters(in: .whitespaces), song.title] where !queries.contains(q) { queries.append(q) }
        for q in queries {
            for c in searchKugou(q, 20) where !rows.contains(where: { $0.hash.lowercased() == c.hash.lowercased() }) { rows.append(c) }
            if rows.count >= 8 { break }
        }
        let want = (song.title + " " + song.artist).lowercased()
        var scored: [(Double, Int, KgCand)] = []
        for (idx, c) in rows.enumerated() {
            guard var sc = score(c.title, c.artist, song.title, song.artist) else { continue }
            if sc < 35 { continue }
            if let bad = badVersionMatch(c.title + " " + c.artist), !want.contains(bad.lowercased()) { continue }
            if c.durationMs >= 1 && c.durationMs < 60000 { continue }
            guard let dp = durationPenalty(c.durationMs, song.durationMs) else { continue }
            sc -= dp
            if c.privilege == 0 || c.privilege == 8 { sc += 25 }
            scored.append((sc, -idx, c))
        }
        let sorted = scored.sorted { a, b in a.0 != b.0 ? a.0 > b.0 : a.1 > b.1 }.prefix(5)
        for t in sorted where !cands.contains(where: { $0.hash == t.2.hash }) { cands.append(t.2) }
        for c in cands {
            let hashes = (quality != .standard && !c.hash320.isEmpty) ? [c.hash320, c.hash] : [c.hash]
            for h in hashes {
                var u = kugouTracker(h)
                if u.isEmpty { u = kugouPlayInfo(h) }
                if !u.isEmpty {
                    return ResolvedAudio(url: u, platform: Platforms.kugou, sourceId: "kg_" + c.hash,
                                         qualityLabel: h == c.hash320 ? "高清 320k" : "标准", headers: headersFor(Platforms.kugou, u))
                }
            }
        }
        return resolveGd("kugou", song, quality)
    }

    static func kugouTracker(_ hash: String) -> String {
        let h = hash.lowercased()
        let body = Http.get("http://trackercdn.kugou.com/i/?cmd=4&hash=" + h + "&key=" + md5Hex(h + "kgcloud") + "&pid=1")
        guard let j = Http.json(body) else { return "" }
        if j["status"].string == "1" || j["status"].int == 1 {
            var u = j["url"].string
            if u.isEmpty { u = j["backup_url"][0].string }
            if u.hasPrefix("http") { return u }
        }
        return ""
    }

    static func kugouPlayInfo(_ hash: String) -> String {
        guard let j = Http.json(Http.get("https://m.kugou.com/app/i/getSongInfo.php?cmd=playInfo&hash=" + hash.lowercased())) else { return "" }
        if j["privilege"].int == 10 || j["error"].string.contains("付费") { return "" }
        var u = j["url"].string
        if u.isEmpty { u = j["backup_url"][0].string }
        return u.hasPrefix("http") ? u : ""
    }

    static func resolveGd(_ source: String, _ song: Song, _ quality: Quality) -> ResolvedAudio? {
        var ids: [String] = []
        if source == "joox" && song.platform == Platforms.joox && song.id.hasPrefix("jx_") { ids.append(song.id.removingPrefix("jx_")) }
        if ids.isEmpty {
            let hits = GdStudio.shared.search(source, (song.title + " " + song.artist).trimmingCharacters(in: .whitespaces))
            let scored = hits.compactMap { h -> (Double, String)? in
                guard let s = score(h.title, h.artist, song.title, song.artist) else { return nil }
                return (s, h.id)
            }.filter { $0.0 >= 35 }.sorted { $0.0 > $1.0 }.prefix(2)
            for s in scored { ids.append(s.1) }
        }
        for br in brChain(quality) {
            for id in ids {
                guard let r = GdStudio.shared.url(source, id, br) else { continue }
                let c = source == "netease" ? NeteaseCdn.candidates(r.0) : [r.0]
                return ResolvedAudio(url: c.first ?? r.0, platform: source, sourceId: (source == "joox" ? "jx_" : "") + id,
                                     qualityLabel: qLabel(r.1 > 0 ? r.1 : br), headers: headersFor(source, r.0), candidates: c)
            }
        }
        return nil
    }

    static func resolveQq(_ song: Song, _ quality: Quality) -> ResolvedAudio? {
        var mids: [String] = []
        if song.platform == Platforms.qq && song.id.hasPrefix("qq_") && !song.id.hasPrefix("qq_jx_") { mids.append(song.id.removingPrefix("qq_")) }
        if mids.isEmpty {
            let hits = searchQq((song.title + " " + song.artist).trimmingCharacters(in: .whitespaces), 10)
            let scored = hits.compactMap { s -> (Double, Song)? in
                guard let sc = score(s.title, s.artist, song.title, song.artist) else { return nil }
                return (sc, s)
            }.filter { $0.0 >= 35 && $0.1.id.hasPrefix("qq_") && !$0.1.id.hasPrefix("qq_jx_") }
                .sorted { $0.0 > $1.0 }.prefix(2)
            for s in scored { mids.append(s.1.id.removingPrefix("qq_")) }
        }
        for m in mids {
            let u = qqStream(m, quality)
            if !u.isEmpty { return ResolvedAudio(url: u, platform: Platforms.qq, sourceId: "qq_" + m, qualityLabel: "", headers: headersFor(Platforms.qq, u)) }
        }
        return nil
    }

    static func qqPayload(_ mid: String, _ guid: String, _ file: String?) -> String {
        var param: [String: Any] = ["guid": guid, "songmid": [mid], "songtype": [0], "uin": "0", "loginflag": 1, "platform": "20"]
        if let f = file { param["filename"] = [f] }
        let body: [String: Any] = [
            "req_0": ["module": "vkey.GetVkeyServer", "method": "CgiGetVkey", "param": param],
            "comm": ["uin": "0", "format": "json", "ct": 24, "cv": 0],
        ]
        return JSON.stringify(body)
    }

    static func qqExtract(_ body: String?) -> String {
        guard let d = Http.json(body)?["req_0"]["data"], d.dict != nil else { return "" }
        let sipArr = d["sip"]
        guard sipArr.array != nil else { return "" }
        guard let sip = sipArr.items.map({ $0.string }).first(where: { !$0.isEmpty }) else { return "" }
        let infos = d["midurlinfo"]
        guard infos.array != nil else { return "" }
        for info in infos.items {
            let purl = info["purl"].string
            if !purl.isEmpty { return sip + purl }
        }
        return ""
    }

    static func qqStream(_ mid: String, _ q: Quality) -> String {
        let guid = String(1_000_000_000 + Int64(Double.random(in: 0..<1) * 8_999_999_999))
        let prefixes: [String]
        switch q {
        case .lossless: prefixes = ["F000", "M800", "M500"]
        case .high: prefixes = ["M800", "M500"]
        case .standard: prefixes = ["M500", "M800"]
        }
        let ref = ["Referer": "https://y.qq.com/"]
        for pre in prefixes {
            let ext = pre == "F000" ? "flac" : "mp3"
            let u = qqExtract(Http.postJson("https://u.y.qq.com/cgi-bin/musicu.fcg", qqPayload(mid, guid, pre + mid + mid + "." + ext), headers: ref))
            if !u.isEmpty { return u }
        }
        return qqExtract(Http.postJson("https://u.y.qq.com/cgi-bin/musicu.fcg", qqPayload(mid, guid, nil), headers: ref))
    }

    static func resolveKuwo(_ song: Song) -> ResolvedAudio? {
        var rids: [String] = []
        if song.platform == Platforms.kuwo && song.id.hasPrefix("kw_") { rids.append(song.id.removingPrefix("kw_")) }
        if rids.isEmpty {
            let hits = searchKuwo((song.title + " " + song.artist).trimmingCharacters(in: .whitespaces), 10)
            let scored = hits.compactMap { s -> (Double, Song)? in
                guard let sc = score(s.title, s.artist, song.title, song.artist) else { return nil }
                return (sc, s)
            }.filter { $0.0 >= 35 }.sorted { $0.0 > $1.0 }.prefix(2)
            for s in scored { rids.append(s.1.id.removingPrefix("kw_")) }
        }
        for rid in rids {
            let u = (Http.get("http://antiserver.kuwo.cn/anti.s?type=convert_url&rid=" + rid + "&format=mp3&response=url") ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if u.hasPrefix("http") && u.contains("kuwo.cn") {
                return ResolvedAudio(url: u, platform: Platforms.kuwo, sourceId: "kw_" + rid, qualityLabel: "", headers: headersFor(Platforms.kuwo, u))
            }
        }
        return nil
    }

    static func resolveBilibili(_ song: Song) -> ResolvedAudio? {
        var bvids: [String] = []
        if song.platform == Platforms.bilibili && song.id.hasPrefix("bili_") { bvids.append(song.id.removingPrefix("bili_")) }
        if bvids.isEmpty {
            for s in searchBilibili((song.title + " " + song.artist).trimmingCharacters(in: .whitespaces), 8).prefix(2) {
                bvids.append(s.id.removingPrefix("bili_"))
            }
        }
        for b in bvids {
            let u = bilibiliAudio(b)
            if !u.isEmpty { return ResolvedAudio(url: u, platform: Platforms.bilibili, sourceId: "bili_" + b, qualityLabel: "高清", headers: headersFor(Platforms.bilibili, u)) }
        }
        return nil
    }

    static func bilibiliAudio(_ bvid: String) -> String {
        let hdr = ["Referer": "https://www.bilibili.com/video/" + bvid + "/", "Cookie": "buvid3=infoc;"]
        guard let pages = Http.json(Http.get("https://api.bilibili.com/x/player/pagelist?bvid=" + bvid, headers: hdr))?["data"], pages.array != nil else { return "" }
        let cid = pages[0]["cid"].int64
        if cid == 0 { return "" }
        guard let dash = Http.json(Http.get("https://api.bilibili.com/x/player/playurl?bvid=\(bvid)&cid=\(cid)&fnval=16", headers: hdr))?["data"]["dash"],
              dash.dict != nil else { return "" }
        var audios: [JSON] = []
        let a = dash["audio"]
        if a.array != nil { for x in a.items where x.dict != nil { audios.append(x) } }
        let flac = dash["flac"]["audio"]
        if flac.dict != nil { audios.append(flac) }
        guard let best = audios.sorted(by: { $0["bandwidth"].int64 > $1["bandwidth"].int64 }).first else { return "" }
        return best["baseUrl"].string.ifEmpty(best["base_url"].string)
    }

    static func resolveYoutube(_ song: Song) -> ResolvedAudio? {
        var ids: [String] = []
        if song.platform == Platforms.youtube && song.id.hasPrefix("yt_") { ids.append(song.id.removingPrefix("yt_")) }
        if ids.isEmpty {
            for s in YoutubeEngine.search((song.title + " " + song.artist).trimmingCharacters(in: .whitespaces), 5).prefix(2) {
                ids.append(s.id.removingPrefix("yt_"))
            }
        }
        for id in ids {
            if let u = YoutubeEngine.audioUrl(id), !u.isEmpty {
                return ResolvedAudio(url: u, platform: Platforms.youtube, sourceId: "yt_" + id, qualityLabel: "", headers: headersFor(Platforms.youtube, u))
            }
        }
        return nil
    }
}
