import Foundation

/// YouTube：原生 Innertube 客户端解析
enum YoutubeEngine {
    struct Client {
        var name: String
        var version: String
        var id: String
        var ua: String
        var extra: [String: Any]
    }

    static let clients: [Client] = [
        Client(name: "ANDROID_VR", version: "1.60.19", id: "28",
               ua: "com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
               extra: ["deviceMake": "Oculus", "deviceModel": "Quest 3", "androidSdkVersion": 32, "osName": "Android", "osVersion": "12L"]),
        Client(name: "IOS", version: "19.45.4", id: "5",
               ua: "com.google.ios.youtube/19.45.4 (iPhone16,2; U; CPU iOS 18_1_0 like Mac OS X;)",
               extra: ["deviceMake": "Apple", "deviceModel": "iPhone16,2", "osName": "iPhone", "osVersion": "18.1.0.22B83"]),
        Client(name: "ANDROID", version: "19.29.1", id: "3",
               ua: "com.google.android.youtube/19.29.1 (Linux; U; Android 14) gzip",
               extra: ["androidSdkVersion": 34, "osName": "Android", "osVersion": "14"]),
    ]

    static func context(_ c: Client) -> [String: Any] {
        var cl: [String: Any] = ["clientName": c.name, "clientVersion": c.version, "hl": "en", "gl": "US"]
        for (k, v) in c.extra { cl[k] = v }
        return ["client": cl]
    }

    static func post(_ endpoint: String, _ c: Client, _ body: [String: Any]) -> JSON? {
        let txt = Http.postJson("https://www.youtube.com/youtubei/v1/" + endpoint + "?prettyPrint=false", JSON.stringify(body),
                                headers: ["User-Agent": c.ua, "X-YouTube-Client-Name": c.id, "X-YouTube-Client-Version": c.version])
        return Http.json(txt)
    }

    static func search(_ query: String, _ limit: Int) -> [Song] {
        let web = Client(name: "WEB", version: "2.20241201.00.00", id: "1", ua: Http.ua, extra: [:])
        let body: [String: Any] = ["context": context(web), "query": query]
        guard let j = post("search", web, body) else { return [] }
        var out: [Song] = []
        walk(j, &out, limit)
        return out
    }

    static func walk(_ node: JSON, _ out: inout [Song], _ limit: Int) {
        if out.count >= limit || !node.exists { return }
        if let d = node.dict {
            let vr = node["videoRenderer"]
            if vr.dict != nil {
                let id = vr["videoId"].string
                if !id.isEmpty && !out.contains(where: { $0.id == "yt_" + id }) {
                    let title = runs(vr["title"])
                    let ownerRaw = runs(vr["ownerText"]).ifEmpty(runs(vr["longBylineText"]))
                    let owner = ownerRaw.hasSuffix(" - Topic") ? String(ownerRaw.dropLast(" - Topic".count)) : ownerRaw
                    let len = vr["lengthText"]["simpleText"].string
                    let thumbs = vr["thumbnail"]["thumbnails"]
                    let cover = thumbs.count > 0 ? thumbs[thumbs.count - 1]["url"].string : ""
                    let (t, a) = SourceEngine.splitTitleArtist(title, owner)
                    out.append(Song(id: "yt_" + id, title: t.ifEmpty(title), artist: a.ifEmpty(owner), durationMs: parseLen(len),
                                    coverUrl: cover, platform: Platforms.youtube))
                }
                return
            }
            for k in d.keys { walk(node[k], &out, limit) }
        } else if node.array != nil {
            for item in node.items { walk(item, &out, limit) }
        }
    }

    static func runs(_ o: JSON) -> String {
        let simple = o["simpleText"].string
        if !simple.isEmpty { return simple }
        let r = o["runs"]
        guard r.array != nil else { return "" }
        return r.items.map { $0["text"].string }.joined()
    }

    static func parseLen(_ s: String) -> Int64 {
        if s.isEmpty { return 0 }
        var sec: Int64 = 0
        for p in s.components(separatedBy: ":") { sec = sec * 60 + (Int64(p.trimmingCharacters(in: .whitespaces)) ?? 0) }
        return sec * 1000
    }

    static func audioUrl(_ videoId: String) -> String? {
        for c in clients {
            let body: [String: Any] = ["context": context(c), "videoId": videoId, "contentCheckOk": true, "racyCheckOk": true]
            guard let j = post("player", c, body) else { continue }
            let status = j["playabilityStatus"]["status"].string
            if !status.isEmpty && status != "OK" { continue }
            let formats = j["streamingData"]["adaptiveFormats"]
            guard formats.array != nil else { continue }
            var best: JSON? = nil
            for f in formats.items {
                if !f["mimeType"].string.hasPrefix("audio/") { continue }
                if f["url"].string.isEmpty { continue }
                if best == nil || f["bitrate"].int64 > best!["bitrate"].int64 { best = f }
            }
            if let u = best?["url"].string, !u.isEmpty { return u }
        }
        return nil
    }
}
