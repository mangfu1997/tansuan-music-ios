import Foundation

/// 歌手写真多源拉取（网易云 → Deezer → iTunes）+ 本地缓存
final class ArtistPhotoRepository {
    static let shared = ArtistPhotoRepository()
    private let dir: URL
    private let lock = NSLock()
    private var mem: [String: [String]] = [:]

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        dir = base.appendingPathComponent("artist_photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    func primaryArtist(_ artist: String) -> String {
        var s = artist
        for sep in [" feat.", " ft."] { s = s.before(sep) }
        let first = s.components(separatedBy: CharacterSet(charactersIn: "/&、,，;；")).first?.trimmingCharacters(in: .whitespaces) ?? ""
        return first.isEmpty ? artist.trimmingCharacters(in: .whitespaces) : first
    }

    func norm(_ s: String) -> String {
        s.lowercased().filter { !($0.isWhitespace || "·.-_'’".contains($0)) }
    }

    func photos(_ artist: String) -> [String] {
        let name = primaryArtist(artist)
        if name.isEmpty || name == "未知歌手" { return [] }
        let key = norm(name)
        lock.lock()
        if let m = mem[key] { lock.unlock(); return m }
        lock.unlock()
        let f = dir.appendingPathComponent(SourceEngine.md5Hex(key) + ".json")
        if let attrs = try? FileManager.default.attributesOfItem(atPath: f.path),
           let mod = attrs[.modificationDate] as? Date, Date().timeIntervalSince(mod) < 7 * 24 * 3600,
           let data = try? Data(contentsOf: f) {
            let a = JSON.parse(data)
            if a.array != nil {
                let l = a.items.map { $0.string }
                lock.lock(); mem[key] = l; lock.unlock()
                return l
            }
        }
        var urls: [String] = []
        func addAll(_ l: [String]) { for u in l where !urls.contains(u) { urls.append(u) } }
        addAll(netease(name))
        addAll(deezer(name))
        if urls.count < 3 { addAll(itunes(name)) }
        let out = Array(urls.filter { $0.hasPrefix("http") }.prefix(12))
        lock.lock(); mem[key] = out; lock.unlock()
        if !out.isEmpty { try? JSON.stringify(out).write(to: f, atomically: true, encoding: .utf8) }
        return out
    }

    private func netease(_ name: String) -> [String] {
        var out: [String] = []
        guard let j = Http.json(Http.postForm("https://music.163.com/api/cloudsearch/pc",
                                              ["s": name, "type": "100", "limit": "6", "offset": "0"],
                                              headers: ["Referer": "https://music.163.com/"])) else { return out }
        let artists = j["result"]["artists"]
        guard artists.array != nil else { return out }
        var aid: Int64 = 0
        for a in artists.items {
            let an = a["name"].string
            let aliasArr = a["alias"]
            let alias = aliasArr.array != nil ? aliasArr.items.map { $0.string } : []
            if norm(an) == norm(name) || alias.contains(where: { norm($0) == norm(name) }) { aid = a["id"].int64; break }
        }
        if aid == 0 { return out }
        guard let d = Http.json(Http.get("https://music.163.com/api/artist/\(aid)", headers: ["Referer": "https://music.163.com/"])) else { return out }
        let art = d["artist"]
        for k in ["picUrl", "img1v1Url"] {
            let u = art[k].string
            if u.hasPrefix("http") && !u.contains("5639395138885805") { out.append(Http.https(u) + "?param=1080y1080") }
        }
        let hot = d["hotSongs"]
        var seen = Set<Int64>()
        if hot.array != nil {
            for h in hot.items {
                let al = h["album"]
                guard al.dict != nil else { continue }
                let alid = al["id"].int64
                if alid == 0 || seen.contains(alid) { continue }
                seen.insert(alid)
                let credited = al["artists"]
                var ok = credited.array == nil
                if let arr = credited.array {
                    for c in arr.map({ JSON($0) }) {
                        if c["id"].int64 == aid || norm(c["name"].string) == norm(name) { ok = true; break }
                    }
                }
                if !ok { continue }
                let u = al["picUrl"].string
                if u.hasPrefix("http") { out.append(Http.https(u) + "?param=1080y1080") }
                if seen.count >= 8 { break }
            }
        }
        return out
    }

    private func deezer(_ name: String) -> [String] {
        var out: [String] = []
        guard let j = Http.json(Http.get("https://api.deezer.com/search/artist?q=" + Http.enc(name) + "&limit=5")) else { return out }
        let data = j["data"]
        guard data.array != nil else { return out }
        var id: Int64 = 0
        var pic = ""
        for a in data.items {
            if norm(a["name"].string) == norm(name) { id = a["id"].int64; pic = a["picture_xl"].string; break }
        }
        if id == 0 { return out }
        if pic.hasPrefix("http") && !pic.contains("/artist//") { out.append(pic) }
        let albums = Http.json(Http.get("https://api.deezer.com/artist/\(id)/albums?limit=8"))?["data"] ?? JSON(nil)
        if albums.array != nil {
            for al in albums.items {
                let u = al["cover_xl"].string
                if u.hasPrefix("http") && !u.contains("/cover//") { out.append(u) }
            }
        }
        return out
    }

    private func itunes(_ name: String) -> [String] {
        var out: [String] = []
        guard let j = Http.json(Http.get("https://itunes.apple.com/search?media=music&entity=album&limit=10&term=" + Http.enc(name))) else { return out }
        let res = j["results"]
        guard res.array != nil else { return out }
        for o in res.items {
            if norm(o["artistName"].string) != norm(name) { continue }
            let u = o["artworkUrl100"].string
            if u.hasPrefix("http") { out.append(u.replacingOccurrences(of: "100x100bb", with: "1000x1000bb")) }
        }
        return out
    }
}
