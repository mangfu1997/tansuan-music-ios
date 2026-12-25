import Foundation

/// 乐馆：网易云分类歌单 + 海外当地 Apple Music / iTunes / Deezer 榜单（移植安卓 HallApi.kt / HallRegional.kt）
enum HallApi {
    static let categories: [HallCategory] = [
        HallCategory(id: "douyin", label: "抖音热门", neCat: "", query: "抖音热门", playlistId: "", group: "热门精选", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "zh", label: "华语", neCat: "华语", query: "", playlistId: "", group: "热门精选", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "yue", label: "粤语", neCat: "粤语", query: "", playlistId: "", group: "热门精选", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "minnan", label: "闽南语", neCat: "", query: "闽南语", playlistId: "", group: "热门精选", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "en", label: "欧美", neCat: "欧美", query: "", playlistId: "", group: "热门精选", countries: ["us", "gb"], dzQuery: "top hits", regional: true),
        HallCategory(id: "jp", label: "日语", neCat: "日语", query: "", playlistId: "", group: "热门精选", countries: ["jp"], dzQuery: "j-pop", regional: true),
        HallCategory(id: "kr", label: "韩语", neCat: "韩语", query: "", playlistId: "", group: "热门精选", countries: ["kr"], dzQuery: "k-pop", regional: true),
        HallCategory(id: "nostalgia", label: "怀旧经典", neCat: "怀旧", query: "", playlistId: "", group: "热门精选", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "ost", label: "影视原声", neCat: "影视原声", query: "", playlistId: "", group: "热门精选", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "acg", label: "ACG/动漫", neCat: "ACG", query: "", playlistId: "", group: "热门精选", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "lang_en", label: "英语 (英美)", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["us", "gb"], dzQuery: "pop hits english", regional: true),
        HallCategory(id: "de", label: "德语", neCat: "", query: "德语歌曲", playlistId: "", group: "世界各国语言", countries: ["de"], dzQuery: "deutsch", regional: true),
        HallCategory(id: "fr", label: "法语", neCat: "", query: "法语歌曲", playlistId: "", group: "世界各国语言", countries: ["fr"], dzQuery: "français", regional: true),
        HallCategory(id: "es", label: "西班牙语", neCat: "", query: "西班牙语歌曲", playlistId: "", group: "世界各国语言", countries: ["es"], dzQuery: "éxitos españa", regional: true),
        HallCategory(id: "latin", label: "拉丁美洲 (墨西哥/哥伦比亚)", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["mx", "co"], dzQuery: "reggaeton", regional: true),
        HallCategory(id: "it", label: "意大利语", neCat: "", query: "意大利语歌曲", playlistId: "", group: "世界各国语言", countries: ["it"], dzQuery: "italiana", regional: true),
        HallCategory(id: "ru", label: "俄语", neCat: "", query: "俄语歌曲", playlistId: "", group: "世界各国语言", countries: ["ru"], dzQuery: "русские хиты", regional: true),
        HallCategory(id: "pt", label: "葡萄牙语 (巴西/葡萄牙)", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["br", "pt"], dzQuery: "brasil", regional: true),
        HallCategory(id: "ar", label: "阿拉伯语 (中东)", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["ae", "eg", "sa"], dzQuery: "arabic", regional: true),
        HallCategory(id: "hi", label: "印地语 (印度)", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["in"], dzQuery: "bollywood", regional: true),
        HallCategory(id: "tr", label: "土耳其语 (土耳其)", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["tr"], dzQuery: "türkçe", regional: true),
        HallCategory(id: "th", label: "泰语", neCat: "", query: "泰语歌曲", playlistId: "", group: "世界各国语言", countries: ["th"], dzQuery: "thai", regional: true),
        HallCategory(id: "vn", label: "越南语 (越南)", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["vn"], dzQuery: "v-pop", regional: true),
        HallCategory(id: "id", label: "印尼语 (印尼)", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["id"], dzQuery: "indonesia", regional: true),
        HallCategory(id: "my", label: "马来语 (马来西亚)", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["my"], dzQuery: "malaysia", regional: true),
        HallCategory(id: "ph", label: "菲律宾语 (菲律宾)", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["ph"], dzQuery: "opm", regional: true),
        HallCategory(id: "pl", label: "波兰语 (波兰)", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["pl"], dzQuery: "polskie", regional: true),
        HallCategory(id: "nl", label: "荷兰语 (荷兰)", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["nl"], dzQuery: "nederlands", regional: true),
        HallCategory(id: "nordic", label: "瑞典语 (北欧)", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["se", "no", "fi"], dzQuery: "svensk", regional: true),
        HallCategory(id: "ua", label: "乌克兰语 (乌克兰)", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["ua"], dzQuery: "українська", regional: true),
        HallCategory(id: "gr", label: "希腊语 (希腊)", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["gr"], dzQuery: "ελληνικά", regional: true),
        HallCategory(id: "cz", label: "捷克/中欧", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["cz"], dzQuery: "české", regional: true),
        HallCategory(id: "afro", label: "非洲流行 (Afrobeats)", neCat: "", query: "", playlistId: "", group: "世界各国语言", countries: ["ng", "za"], dzQuery: "afrobeats", regional: true),
        HallCategory(id: "minor", label: "小语种", neCat: "", query: "小语种歌曲", playlistId: "", group: "世界各国语言", countries: ["de", "se", "tr"], dzQuery: "world", regional: true),
        HallCategory(id: "pop", label: "流行", neCat: "流行", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "rock", label: "摇滚", neCat: "摇滚", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "edm", label: "电子", neCat: "电子", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "rap", label: "说唱", neCat: "说唱", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "rnb", label: "R&B/Soul", neCat: "R&B/Soul", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "folk", label: "民谣", neCat: "民谣", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "jazz", label: "爵士", neCat: "爵士", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "classical", label: "古典", neCat: "古典", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "light", label: "轻音乐", neCat: "轻音乐", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "gufeng", label: "国风", neCat: "古风", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "workout", label: "运动", neCat: "运动", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "sleep", label: "助眠", neCat: "", query: "助眠", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "study", label: "学习/工作", neCat: "学习", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "drive", label: "开车", neCat: "驾车", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "heal", label: "治愈", neCat: "治愈", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "metal", label: "金属", neCat: "金属", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "punk", label: "朋克", neCat: "朋克", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "blues", label: "蓝调", neCat: "蓝调", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "postrock", label: "后摇", neCat: "后摇", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "dj", label: "DJ舞曲", neCat: "舞曲", query: "", playlistId: "", group: "曲风与场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "60s", label: "60后", neCat: "", query: "60后经典老歌", playlistId: "", group: "年代", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "70s", label: "70后", neCat: "70后", query: "", playlistId: "", group: "年代", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "80s", label: "80后", neCat: "80后", query: "", playlistId: "", group: "年代", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "90s", label: "90后", neCat: "90后", query: "", playlistId: "", group: "年代", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "00s", label: "00后", neCat: "00后", query: "", playlistId: "", group: "年代", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "classic", label: "经典老歌", neCat: "经典", query: "", playlistId: "", group: "年代", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "new2526", label: "2025/2026新歌", neCat: "", query: "2026新歌", playlistId: "", group: "年代", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "night", label: "夜晚", neCat: "夜晚", query: "", playlistId: "", group: "场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "cafe", label: "咖啡馆", neCat: "下午茶", query: "", playlistId: "", group: "场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "travel", label: "旅行", neCat: "旅行", query: "", playlistId: "", group: "场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "bar", label: "酒吧/派对", neCat: "酒吧", query: "", playlistId: "", group: "场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "afternoon", label: "午后", neCat: "午休", query: "", playlistId: "", group: "场景", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "sad", label: "伤感", neCat: "伤感", query: "", playlistId: "", group: "情感", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "emo", label: "emo", neCat: "", query: "emo", playlistId: "", group: "情感", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "happy", label: "快乐", neCat: "快乐", query: "", playlistId: "", group: "情感", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "romantic", label: "浪漫", neCat: "浪漫", query: "", playlistId: "", group: "情感", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "quiet", label: "安静", neCat: "安静", query: "", playlistId: "", group: "情感", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "excited", label: "兴奋", neCat: "兴奋", query: "", playlistId: "", group: "情感", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "lonely", label: "孤独", neCat: "孤独", query: "", playlistId: "", group: "情感", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "chart_hot", label: "热歌榜", neCat: "", query: "", playlistId: "3778678", group: "排行", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "chart_soar", label: "飙升榜", neCat: "", query: "", playlistId: "19723756", group: "排行", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "chart_new", label: "新歌榜", neCat: "", query: "", playlistId: "3779629", group: "排行", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "chart_douyin", label: "抖音热歌榜", neCat: "", query: "抖音热歌榜", playlistId: "", group: "排行", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "chart_west", label: "欧美热歌榜", neCat: "", query: "", playlistId: "2809513713", group: "排行", countries: ["us"], dzQuery: "top hits", regional: true),
        HallCategory(id: "chart_jp", label: "日语热歌榜", neCat: "", query: "日语热歌榜", playlistId: "", group: "排行", countries: ["jp"], dzQuery: "j-pop", regional: true),
        HallCategory(id: "chart_kr", label: "韩语热歌榜", neCat: "", query: "韩语热歌榜", playlistId: "", group: "排行", countries: ["kr"], dzQuery: "k-pop", regional: true),
        HallCategory(id: "chart_de", label: "德语热歌榜", neCat: "", query: "", playlistId: "", group: "排行", countries: ["de"], dzQuery: "deutsch", regional: true),
        HallCategory(id: "chart_rap", label: "说唱榜", neCat: "", query: "说唱榜", playlistId: "", group: "排行", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "chart_edm", label: "电音榜", neCat: "", query: "电音榜", playlistId: "", group: "排行", countries: [], dzQuery: "", regional: false),
        HallCategory(id: "chart_classic", label: "经典老歌榜", neCat: "", query: "经典老歌榜", playlistId: "", group: "排行", countries: [], dzQuery: "", regional: false),
    ]

    static let quickIds = ["douyin", "zh", "en", "jp", "kr", "yue"]
    static let groupOrder = ["热门精选", "世界各国语言", "曲风与场景", "年代", "场景", "情感", "排行"]
    static let ref = ["Referer": "https://music.163.com/"]

    static func card(_ p: JSON) -> PlaylistCard? {
        guard p.dict != nil else { return nil }
        let idNum = p["id"].int64
        if idNum == 0 { return nil }
        let cover = Http.https(p["coverImgUrl"].string.ifEmpty(p["picUrl"].string))
        return PlaylistCard(id: String(idNum), name: p["name"].string, coverUrl: cover, creator: p["creator"]["nickname"].string,
                            playCount: p["playCount"].int64, trackCount: p["trackCount"].int, source: Platforms.netease)
    }

    static func playlists(_ cat: HallCategory, limit: Int = 24) -> [PlaylistCard] {
        if cat.regional {
            let regional = HallRegional.playlists(cat)
            if !regional.isEmpty { return regional }
        }
        var out: [PlaylistCard] = []
        if !cat.playlistId.isEmpty {
            if let pl = Http.json(Http.get("https://music.163.com/api/v6/playlist/detail?id=" + cat.playlistId + "&n=1", headers: ref))?["playlist"],
               var c = card(pl) {
                c.name = cat.label
                out.append(c)
            }
        }
        if !cat.neCat.isEmpty {
            if let arr = Http.json(Http.get("https://music.163.com/api/playlist/list?cat=" + Http.enc(cat.neCat) + "&order=hot&limit=\(limit)&offset=0", headers: ref))?["playlists"], arr.array != nil {
                for p in arr.items {
                    if let c = card(p), !out.contains(where: { $0.id == c.id }) { out.append(c) }
                }
            }
        }
        if out.count < 4 {
            let q = cat.query.ifEmpty(cat.label)
            var j = Http.json(Http.get("https://music.163.com/api/cloudsearch/pc?s=" + Http.enc(q) + "&type=1000&limit=\(limit)&offset=0", headers: ref))
            if j == nil {
                j = Http.json(Http.postForm("https://music.163.com/api/cloudsearch/pc", ["s": q, "type": "1000", "limit": String(limit), "offset": "0"], headers: ref))
            }
            if let arr = j?["result"]["playlists"], arr.array != nil {
                for p in arr.items {
                    if let c = card(p), !out.contains(where: { $0.id == c.id }) { out.append(c) }
                }
            }
        }
        if out.isEmpty && !cat.regional {
            let cc = cat.id == "yue" ? "hk" : (cat.id == "minnan" ? "tw" : "cn")
            var c2 = cat
            c2.countries = [cc]
            c2.dzQuery = cat.label
            c2.regional = true
            return HallRegional.playlists(c2)
        }
        return out
    }

    static func neteaseSong(_ s: JSON) -> Song {
        let al = s["al"]
        var cover = al["picUrl"].string
        if !cover.isEmpty { cover = Http.https(cover) + (cover.contains("?") ? "&" : "?") + "param=400y400" }
        return Song(id: "ne_" + String(s["id"].int64), title: s["name"].string, artist: SourceEngine.joinNames(s["ar"]),
                    album: al["name"].string, durationMs: s["dt"].int64, coverUrl: cover, platform: Platforms.netease)
    }

    static func tracks(_ playlistId: String, limit: Int = 100) -> (PlaylistCard?, [Song]) {
        if playlistId.hasPrefix("am:") || playlistId.hasPrefix("it:") || playlistId.hasPrefix("dz:") {
            return HallRegional.tracks(playlistId, limit: limit)
        }
        guard let pl = Http.json(Http.get("https://music.163.com/api/v6/playlist/detail?id=" + Http.enc(playlistId) + "&n=\(limit)", headers: ref))?["playlist"],
              pl.dict != nil else { return (nil, []) }
        var out: [Song] = []
        let tracks = pl["tracks"]
        if tracks.array != nil {
            for s in tracks.items where s.dict != nil { out.append(neteaseSong(s)) }
        }
        let trackIds = pl["trackIds"]
        if out.count < min(limit, trackIds.count) {
            let have = Set(out.map { $0.id })
            let missing = (0..<min(limit, trackIds.count)).map { trackIds[$0]["id"].int64 }
                .filter { $0 != 0 && !have.contains("ne_" + String($0)) }
            var i = 0
            while i < missing.count {
                let chunk = Array(missing[i..<min(missing.count, i + 50)])
                i += 50
                let c = "[" + chunk.map { "{\"id\":\($0)}" }.joined(separator: ",") + "]"
                guard let d = Http.json(Http.get("https://music.163.com/api/v3/song/detail?c=" + Http.enc(c), headers: ref))?["songs"], d.array != nil else { continue }
                for s in d.items where s.dict != nil { out.append(neteaseSong(s)) }
            }
        }
        return (card(pl), out)
    }
}

enum HallRegional {
    static let ttl: Double = 15 * 60
    static let lock = NSLock()
    static var songsCache: [String: (Double, [Song])] = [:]
    static var cardsCache: [String: (Double, [PlaylistCard])] = [:]

    static let ccNames: [String: String] = [
        "us": "美国", "gb": "英国", "de": "德国", "fr": "法国", "es": "西班牙",
        "mx": "墨西哥", "co": "哥伦比亚", "it": "意大利", "ru": "俄罗斯",
        "br": "巴西", "pt": "葡萄牙", "ae": "阿联酋", "eg": "埃及", "sa": "沙特",
        "in": "印度", "tr": "土耳其", "th": "泰国", "vn": "越南", "id": "印尼",
        "my": "马来西亚", "ph": "菲律宾", "pl": "波兰", "nl": "荷兰", "se": "瑞典",
        "no": "挪威", "fi": "芬兰", "ua": "乌克兰", "gr": "希腊", "cz": "捷克",
        "ng": "尼日利亚", "za": "南非", "jp": "日本", "kr": "韩国", "cn": "中国",
        "hk": "香港", "tw": "台湾",
    ]

    static func cachedSongs(_ key: String, _ load: () -> [Song]) -> [Song] {
        lock.lock()
        if let hit = songsCache[key], Date().timeIntervalSince1970 - hit.0 < ttl { lock.unlock(); return hit.1 }
        lock.unlock()
        let v = load()
        if v.isEmpty { return v }
        lock.lock(); songsCache[key] = (Date().timeIntervalSince1970, v); lock.unlock()
        return v
    }

    static func cachedCards(_ key: String, _ load: () -> [PlaylistCard]) -> [PlaylistCard] {
        lock.lock()
        if let hit = cardsCache[key], Date().timeIntervalSince1970 - hit.0 < ttl { lock.unlock(); return hit.1 }
        lock.unlock()
        let v = load()
        if v.isEmpty { return v }
        lock.lock(); cardsCache[key] = (Date().timeIntervalSince1970, v); lock.unlock()
        return v
    }

    static func parseAppleMostPlayed(_ json: String, _ cc: String) -> [Song] {
        let arr = JSON.parse(json)["feed"]["results"]
        guard arr.array != nil else { return [] }
        var out: [Song] = []
        for o in arr.items {
            let title = o["name"].string
            if title.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            let art = o["artworkUrl100"].string.replacingOccurrences(of: "100x100", with: "600x600")
            out.append(Song(id: "am_" + cc + "_" + o["id"].string, title: title, artist: o["artistName"].string, coverUrl: art, platform: Platforms.apple))
        }
        return out
    }

    static func parseItunesTop(_ json: String, _ cc: String) -> [Song] {
        let feed = JSON.parse(json)["feed"]
        guard feed.dict != nil else { return [] }
        let entry = feed["entry"]
        var arr: [JSON] = []
        if entry.array != nil { arr = entry.items } else if entry.dict != nil { arr = [entry] } else { return [] }
        var out: [Song] = []
        for (i, e) in arr.enumerated() {
            let title = e["im:name"]["label"].string
            if title.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            let artist = e["im:artist"]["label"].string
            let imgs = e["im:image"]
            var art = imgs.count > 0 ? imgs[imgs.count - 1]["label"].string : ""
            art = art.replacingOccurrences(of: "/\\d+x\\d+bb", with: "/600x600bb", options: .regularExpression)
            let id = e["id"]["attributes"]["im:id"].string.ifEmpty(String(i))
            let album = e["im:collection"]["im:name"]["label"].string
            out.append(Song(id: "it_" + cc + "_" + id, title: title, artist: artist, album: album, coverUrl: art, platform: Platforms.apple))
        }
        return out
    }

    static func parseDeezerPlaylists(_ json: String) -> [PlaylistCard] {
        let arr = JSON.parse(json)["data"]
        guard arr.array != nil else { return [] }
        var out: [PlaylistCard] = []
        for p in arr.items {
            let idNum = p["id"].int64
            if idNum == 0 { continue }
            let title = p["title"].string
            if title.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            let cover = p["picture_big"].string.ifEmpty(p["picture_medium"].string)
            let creator = p["user"]["name"].string.ifEmpty("Deezer")
            out.append(PlaylistCard(id: "dz:" + String(idNum), name: title, coverUrl: cover, creator: creator, trackCount: p["nb_tracks"].int, source: "deezer"))
        }
        return out
    }

    static func parseDeezerTracks(_ json: String) -> [Song] {
        let arr = JSON.parse(json)["data"]
        guard arr.array != nil else { return [] }
        var out: [Song] = []
        for t in arr.items {
            let title = t["title"].string
            if title.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            let artist = t["artist"]["name"].string
            let al = t["album"]
            let cover = al["cover_big"].string.ifEmpty(al["cover_medium"].string)
            out.append(Song(id: "dz_" + String(t["id"].int64), title: title, artist: artist, album: al["title"].string,
                            durationMs: t["duration"].int64 * 1000, coverUrl: cover, platform: "deezer"))
        }
        return out
    }

    static func appleSongs(_ cc: String) -> [Song] {
        cachedSongs("am:" + cc) {
            let urls = [
                "https://rss.marketingtools.apple.com/api/v2/" + cc + "/music/most-played/50/songs.json",
                "https://rss.applemarketingtools.com/api/v2/" + cc + "/music/most-played/50/songs.json",
            ]
            for u in urls {
                guard let body = Http.get(u, timeoutSec: 6) else { continue }
                let songs = parseAppleMostPlayed(body, cc)
                if !songs.isEmpty { return songs }
            }
            return []
        }
    }

    static func itunesSongs(_ cc: String) -> [Song] {
        cachedSongs("it:" + cc) {
            guard let body = Http.get("https://itunes.apple.com/" + cc + "/rss/topsongs/limit=50/json", timeoutSec: 6) else { return [] }
            return parseItunesTop(body, cc)
        }
    }

    static func deezerSearch(_ q: String) -> [PlaylistCard] {
        cachedCards("dzq:" + q) {
            guard let body = Http.get("https://api.deezer.com/search/playlist?q=" + Http.enc(q) + "&limit=12", timeoutSec: 6) else { return [] }
            return parseDeezerPlaylists(body)
        }
    }

    static func playlists(_ cat: HallCategory) -> [PlaylistCard] {
        let countries = cat.countries.isEmpty ? ["us"] : cat.countries
        let lock2 = NSLock()
        var results: [Int: [PlaylistCard]] = [:]
        let jobs = countries.count * 2 + 1
        DispatchQueue.concurrentPerform(iterations: jobs) { j in
            var part: [PlaylistCard] = []
            if j == jobs - 1 {
                part = deezerSearch(cat.dzQuery.ifEmpty(cat.label))
            } else {
                let cc = countries[j / 2]
                let name = ccNames[cc] ?? cc.uppercased()
                if j % 2 == 0 {
                    let songs = appleSongs(cc)
                    if let f = songs.first {
                        part = [PlaylistCard(id: "am:" + cc + ":songs", name: "Apple Music " + name + "热歌榜 Top \(songs.count)", coverUrl: f.coverUrl,
                                             creator: "Apple Music " + name, trackCount: songs.count, source: Platforms.apple)]
                    }
                } else {
                    let songs = itunesSongs(cc)
                    if let f = songs.first {
                        part = [PlaylistCard(id: "it:" + cc + ":songs", name: "iTunes " + name + "单曲榜 Top \(songs.count)", coverUrl: f.coverUrl,
                                             creator: "iTunes " + name, trackCount: songs.count, source: Platforms.apple)]
                    }
                }
            }
            lock2.lock(); results[j] = part; lock2.unlock()
        }
        var out: [PlaylistCard] = []
        for j in 0..<jobs {
            for c in results[j] ?? [] where !out.contains(where: { $0.id == c.id || $0.name == c.name }) { out.append(c) }
        }
        return out
    }

    static func tracks(_ playlistId: String, limit: Int) -> (PlaylistCard?, [Song]) {
        let parts = playlistId.components(separatedBy: ":")
        switch parts.first ?? "" {
        case "am":
            let cc = parts.count > 1 ? parts[1] : "us"
            let songs = Array(appleSongs(cc).prefix(limit))
            return (PlaylistCard(id: playlistId, name: "Apple Music " + (ccNames[cc] ?? cc) + "热歌榜", coverUrl: songs.first?.coverUrl ?? "",
                                 creator: "Apple Music", trackCount: songs.count, source: Platforms.apple), songs)
        case "it":
            let cc = parts.count > 1 ? parts[1] : "us"
            let songs = Array(itunesSongs(cc).prefix(limit))
            return (PlaylistCard(id: playlistId, name: "iTunes " + (ccNames[cc] ?? cc) + "单曲榜", coverUrl: songs.first?.coverUrl ?? "",
                                 creator: "iTunes", trackCount: songs.count, source: Platforms.apple), songs)
        case "dz":
            guard parts.count > 1 else { return (nil, []) }
            let id = parts[1]
            let songs = cachedSongs("dzt:" + id) {
                guard let body = Http.get("https://api.deezer.com/playlist/" + Http.enc(id) + "/tracks?limit=\(limit)", timeoutSec: 8) else { return [] }
                return parseDeezerTracks(body)
            }
            var card: PlaylistCard? = nil
            if let meta = Http.json(Http.get("https://api.deezer.com/playlist/" + Http.enc(id))), meta.dict != nil {
                card = PlaylistCard(id: playlistId, name: meta["title"].string, coverUrl: meta["picture_big"].string,
                                    creator: meta["creator"]["name"].string, trackCount: songs.count, source: "deezer")
            }
            return (card, Array(songs.prefix(limit)))
        default:
            return (nil, [])
        }
    }
}

enum SuggestApi {
    static func suggest(_ q: String) -> [String] {
        var out: [String] = []
        func add(_ s: String) { if !s.isEmpty && !out.contains(s) { out.append(s) } }
        if let j = Http.json(Http.get("https://music.163.com/api/search/suggest/web?s=" + Http.enc(q), headers: ["Referer": "https://music.163.com/"])) {
            let r = j["result"]
            let songs = r["songs"]
            if songs.array != nil {
                for s in songs.items {
                    let artist = SourceEngine.joinNames(s["artists"])
                    add(s["name"].string + (artist.isEmpty ? "" : " - " + artist))
                }
            }
            let artists = r["artists"]
            if artists.array != nil { for a in artists.items { add(a["name"].string) } }
        }
        if out.count < 3 {
            if let j = Http.json(Http.get("https://c.y.qq.com/splcloud/fcgi-bin/smartbox_new.fcg?format=json&key=" + Http.enc(q), headers: ["Referer": "https://y.qq.com/"])) {
                let a = j["data"]["song"]["itemlist"]
                if a.array != nil { for s in a.items { add(s["name"].string + " - " + s["singer"].string) } }
            }
        }
        return Array(out.prefix(10))
    }
}
