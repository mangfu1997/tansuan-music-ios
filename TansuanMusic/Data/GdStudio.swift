import Foundation

/// GDStudio 聚合接口：0.55s 节流 + 10 分钟缓存 + 429 熔断（与安卓 GdStudio.kt 一致）
final class GdStudio {
    static let shared = GdStudio()

    struct Hit {
        var id: String
        var title: String
        var artist: String
        var album: String
    }

    private let api = "https://music-api.gdstudio.xyz/api.php"
    private let minInterval: Double = 0.55
    private let ttl: Double = 600
    private let lock = NSLock()
    private var lastReq: Double = 0
    private var downUntil: Double = 0
    private var failCount = 0
    private var cache: [String: (Double, String)] = [:]

    private func now() -> Double { Date().timeIntervalSince1970 }

    private func get(_ params: [String: String]) -> String? {
        let key = params.keys.sorted().map { $0 + "=" + (params[$0] ?? "") }.joined(separator: "&")
        if let hit = cache[key], now() - hit.0 < ttl { return hit.1 }
        if now() < downUntil { return nil }
        lock.lock()
        defer { lock.unlock() }
        let wait = minInterval - (now() - lastReq)
        if wait > 0 { Thread.sleep(forTimeInterval: min(wait, 0.8)) }
        lastReq = now()
        if let hit = cache[key], now() - hit.0 < ttl { return hit.1 }
        let url = api + "?" + params.map { $0.key + "=" + Http.enc($0.value) }.joined(separator: "&")
        guard let r = Http.getResponse(url, headers: [
            "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36",
            "Accept": "application/json, text/plain, */*",
        ], timeoutSec: 10) else {
            markDown()
            return nil
        }
        switch r.status {
        case 200:
            failCount = 0
            let body = r.text
            if cache.count >= 256 { cache.removeAll() }
            cache[key] = (now(), body)
            return body
        case 429:
            downUntil = now() + 12
            failCount = 0
        default:
            if r.status == 403 || r.status >= 500 { markDown() }
        }
        return nil
    }

    private func markDown() {
        failCount += 1
        if failCount >= 2 { downUntil = now() + 12; failCount = 0 }
    }

    func search(_ source: String, _ query: String, count: Int = 10) -> [Hit] {
        let body = get(["types": "search", "source": source, "name": query, "count": String(count), "pages": "1"])
        guard let arr = Http.jsonArray(body) else { return [] }
        var out: [Hit] = []
        for o in arr.items {
            let id = o["id"].string
            if id.isEmpty { continue }
            let art = o["artist"]
            let artist: String
            if art.array != nil { artist = art.items.map { $0.string }.joined(separator: "/") }
            else { artist = art.string }
            out.append(Hit(id: id, title: o["name"].string, artist: artist, album: o["album"].string))
        }
        return out
    }

    func url(_ source: String, _ id: String, _ br: Int) -> (String, Int)? {
        let body = get(["types": "url", "source": source, "id": id, "br": String(br)])
        guard let o = Http.json(body) else { return nil }
        let u = o["url"].string
        if !u.hasPrefix("http") { return nil }
        return (u, o["br"].int)
    }

    func lyric(_ source: String, _ id: String) -> (String, String)? {
        let body = get(["types": "lyric", "source": source, "id": id])
        guard let o = Http.json(body) else { return nil }
        let l = o["lyric"].string
        if l.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
        return (l, o["tlyric"].string)
    }
}
