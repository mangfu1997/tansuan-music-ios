import Foundation
import Combine

struct NamedPlaylist: Codable, Hashable, Identifiable {
    var name: String
    var songs: [Song]
    var id: String { name }
}

/// 偏好与资料库持久化（UserDefaults + JSON），对应安卓 Prefs.kt
final class Prefs: ObservableObject {
    static let shared = Prefs()
    private let d = UserDefaults.standard

    private init() {
        registerDefaults()
    }

    private func registerDefaults() {
        d.register(defaults: [
            "cache_days": 30,
            "lyric_font": 20.0,
            "lyric_hi": 0xFFFF5FD2,
            "lyric_base": 0xB3FFFFFF,
            "spotlight_width": 1.0,
            "spotlight_length": 1.0,
            "spotlight_brightness": 1.0,
            "lyric_anim_intensity": 1.0,
            "lyric_wind_wave": true,
            "lyric_trans": true,
            "fx_wave": true,
            "fx_vinyl": true,
            "bg_mode": "artist",
            "bg_blur_strength": 28.0,
            "fx_lights": true,
            "fx_butterflies": true,
            "wave_style": 2,
            "fx_blur": true,
            "fx_preset": "关闭/原声",
        ])
    }

    private func touch() { objectWillChange.send() }

    var quality: Quality {
        get { Quality.from(d.string(forKey: "quality") ?? "high") }
        set { d.set(newValue.rawValue, forKey: "quality"); touch() }
    }

    /// 0 = 永久
    var cacheExpireDays: Int {
        get { d.integer(forKey: "cache_days") }
        set { d.set(newValue, forKey: "cache_days"); touch() }
    }

    var customPriority: [String] {
        get { SourcePriority.parse(d.string(forKey: "music_source_priority_order") ?? "") }
        set {
            if newValue.isEmpty { d.removeObject(forKey: "music_source_priority_order") }
            else { d.set(SourcePriority.serialize(newValue), forKey: "music_source_priority_order") }
            touch()
        }
    }

    var regionPolicy: String {
        get { d.string(forKey: "region_policy") ?? "auto" }
        set { d.set(newValue, forKey: "region_policy"); touch() }
    }

    var detectedCountry: String {
        get { d.string(forKey: "detected_country") ?? "" }
        set { d.set(newValue, forKey: "detected_country") }
    }

    var fxPreset: String {
        get { d.string(forKey: "fx_preset") ?? "关闭/原声" }
        set { d.set(newValue, forKey: "fx_preset"); touch() }
    }

    var lyricFontSp: Double {
        get { d.double(forKey: "lyric_font") }
        set { d.set(newValue, forKey: "lyric_font"); touch() }
    }

    var lyricHighlight: UInt32 {
        get { UInt32(truncatingIfNeeded: d.integer(forKey: "lyric_hi")) }
        set { d.set(Int(newValue), forKey: "lyric_hi"); touch() }
    }

    var lyricBase: UInt32 {
        get { UInt32(truncatingIfNeeded: d.integer(forKey: "lyric_base")) }
        set { d.set(Int(newValue), forKey: "lyric_base"); touch() }
    }

    var spotlightWidth: Double {
        get { d.double(forKey: "spotlight_width") }
        set { d.set(newValue, forKey: "spotlight_width"); touch() }
    }
    var spotlightLength: Double {
        get { d.double(forKey: "spotlight_length") }
        set { d.set(newValue, forKey: "spotlight_length"); touch() }
    }
    var spotlightBrightness: Double {
        get { d.double(forKey: "spotlight_brightness") }
        set { d.set(newValue, forKey: "spotlight_brightness"); touch() }
    }

    var lyricAnimIntensity: Double {
        get { d.double(forKey: "lyric_anim_intensity") }
        set { d.set(newValue, forKey: "lyric_anim_intensity"); touch() }
    }

    /// 「歌词动效」开关（默认开）
    var lyricWindWave: Bool {
        get { d.bool(forKey: "lyric_wind_wave") }
        set { d.set(newValue, forKey: "lyric_wind_wave"); touch() }
    }

    var showTranslation: Bool {
        get { d.bool(forKey: "lyric_trans") }
        set { d.set(newValue, forKey: "lyric_trans"); touch() }
    }

    var fxWave: Bool {
        get { d.bool(forKey: "fx_wave") }
        set { d.set(newValue, forKey: "fx_wave"); touch() }
    }
    var fxVinylGlow: Bool {
        get { d.bool(forKey: "fx_vinyl") }
        set { d.set(newValue, forKey: "fx_vinyl"); touch() }
    }
    /// artist 歌手写真轮播 / album 专辑封面 / off 纯黑暗夜
    var bgMode: String {
        get { d.string(forKey: "bg_mode") ?? "artist" }
        set { d.set(newValue, forKey: "bg_mode"); touch() }
    }
    var bgBlurStrength: Double {
        get { d.double(forKey: "bg_blur_strength") }
        set { d.set(newValue, forKey: "bg_blur_strength"); touch() }
    }
    var fxLights: Bool {
        get { d.bool(forKey: "fx_lights") }
        set { d.set(newValue, forKey: "fx_lights"); touch() }
    }
    var fxButterflies: Bool {
        get { d.bool(forKey: "fx_butterflies") }
        set { d.set(newValue, forKey: "fx_butterflies"); touch() }
    }
    /// 0 流光柱状 / 1 柔和波浪 / 2 环形声波
    var waveStyle: Int {
        get { d.integer(forKey: "wave_style") }
        set { d.set(newValue, forKey: "wave_style"); touch() }
    }
    var fxBlurBg: Bool {
        get { d.bool(forKey: "fx_blur") }
        set { d.set(newValue, forKey: "fx_blur"); touch() }
    }
    var repeatMode: Int {
        get { d.integer(forKey: "repeat_mode") }
        set { d.set(newValue, forKey: "repeat_mode") }
    }

    // MARK: 搜索历史
    func searchHistory() -> [String] { readStrings("search_history") }
    func addHistory(_ q: String) -> [String] {
        let t = q.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return searchHistory() }
        let l = Array(([t] + searchHistory().filter { $0 != t }).prefix(20))
        writeStrings("search_history", l)
        return l
    }
    func removeHistory(_ q: String) -> [String] {
        let l = searchHistory().filter { $0 != q }
        writeStrings("search_history", l)
        return l
    }
    func clearHistory() { writeStrings("search_history", []) }

    // MARK: 单曲音源锁定 / 歌词绑定（永久）
    func lockedSource(_ songKey: String) -> String? { d.string(forKey: "lock_" + songKey) }
    func setLockedSource(_ songKey: String, _ platform: String?) {
        if let p = platform { d.set(p, forKey: "lock_" + songKey) } else { d.removeObject(forKey: "lock_" + songKey) }
    }
    func lyricBinding(_ songKey: String) -> String? { d.string(forKey: "lrcbind_" + songKey) }
    func setLyricBinding(_ songKey: String, _ lrc: String?) {
        if let l = lrc { d.set(l, forKey: "lrcbind_" + songKey) } else { d.removeObject(forKey: "lrcbind_" + songKey) }
    }
    func lyricOffset(_ songKey: String) -> Int64 { Int64(d.integer(forKey: "lrcoff_" + songKey)) }
    func setLyricOffset(_ songKey: String, _ ms: Int64) { d.set(Int(ms), forKey: "lrcoff_" + songKey) }

    // MARK: 喜欢 / 最近
    func favorites() -> [Song] { readSongs("favorites") }
    func isFavorite(_ song: Song) -> Bool { favorites().contains { $0.songKey == song.songKey } }
    @discardableResult
    func toggleFavorite(_ song: Song) -> Bool {
        var l = favorites()
        let added: Bool
        if let idx = l.firstIndex(where: { $0.songKey == song.songKey }) { l.remove(at: idx); added = false }
        else { l.insert(song, at: 0); added = true }
        writeSongs("favorites", l)
        return added
    }

    func recents() -> [Song] { readSongs("recents") }
    func addRecent(_ song: Song) {
        let l = Array(([song] + recents().filter { $0.songKey != song.songKey }).prefix(200))
        writeSongs("recents", l)
    }
    func clearRecents() { writeSongs("recents", []) }

    // MARK: 自建歌单
    func playlists() -> [NamedPlaylist] {
        guard let data = d.data(forKey: "custom_playlists_ios") else { return [] }
        return (try? JSONDecoder().decode([NamedPlaylist].self, from: data)) ?? []
    }
    func savePlaylists(_ list: [NamedPlaylist]) {
        if let data = try? JSONEncoder().encode(list) { d.set(data, forKey: "custom_playlists_ios") }
        touch()
    }
    func addToPlaylist(_ name: String, _ song: Song) {
        var lists = playlists()
        if let i = lists.firstIndex(where: { $0.name == name }) {
            if !lists[i].songs.contains(where: { $0.songKey == song.songKey }) { lists[i].songs.append(song) }
        } else {
            lists.append(NamedPlaylist(name: name, songs: [song]))
        }
        savePlaylists(lists)
    }

    // MARK: 队列
    func queue() -> [Song] { readSongs("queue") }
    func saveQueue(_ l: [Song]) { writeSongs("queue", l) }
    var queueIndex: Int {
        get { d.integer(forKey: "queue_index") }
        set { d.set(newValue, forKey: "queue_index") }
    }
    var lastPositionMs: Int64 {
        get { Int64(d.integer(forKey: "last_position")) }
        set { d.set(Int(newValue), forKey: "last_position") }
    }

    private func readStrings(_ key: String) -> [String] {
        (d.array(forKey: key) as? [String]) ?? []
    }
    private func writeStrings(_ key: String, _ l: [String]) { d.set(l, forKey: key) }
    private func readSongs(_ key: String) -> [Song] {
        guard let data = d.data(forKey: key + "_ios") else { return [] }
        return (try? JSONDecoder().decode([Song].self, from: data)) ?? []
    }
    private func writeSongs(_ key: String, _ l: [Song]) {
        if let data = try? JSONEncoder().encode(l) { d.set(data, forKey: key + "_ios") }
    }
}

/// 音乐源优先排序（与安卓 SourcePriority.kt 一致）
enum SourcePriority {
    static let cnDefault = ["kugou", "qq", "netease", "kuwo", "bilibili", "joox", "youtube"]
    static let overseasDefault = ["youtube", "joox", "bilibili", "netease", "qq", "kugou", "kuwo"]

    static func defaultOrder(_ isCn: Bool) -> [String] { isCn ? cnDefault : overseasDefault }

    static func clean(_ seq: [String]?, fill: Bool = true) -> [String] {
        var out: [String] = []
        for x in seq ?? [] {
            let s = norm(x)
            if Platforms.all.contains(s) && !out.contains(s) { out.append(s) }
        }
        if fill && !out.isEmpty { for s in Platforms.all where !out.contains(s) { out.append(s) } }
        return out
    }

    static func parse(_ raw: String?) -> [String] {
        guard let raw = raw, !raw.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        let parts = raw.components(separatedBy: CharacterSet(charactersIn: ",; ")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return clean(parts)
    }

    static func serialize(_ order: [String]) -> String { clean(order).joined(separator: ",") }

    static func norm(_ p: String) -> String {
        var s = p.trimmingCharacters(in: .whitespaces).lowercased()
        if s.hasPrefix("gdstudio:") { s = String(s.dropFirst("gdstudio:".count)).trimmingCharacters(in: .whitespaces) }
        switch s {
        case "ne": return "netease"
        case "kw": return "kuwo"
        case "yt": return "youtube"
        case "bili", "bv": return "bilibili"
        case "kg": return "kugou"
        default: return s
        }
    }

    static func effective(_ custom: [String], _ isCn: Bool) -> [String] {
        let c = clean(custom)
        return c.isEmpty ? defaultOrder(isCn) : c
    }

    static func move(_ order: [String], _ index: Int, _ delta: Int) -> [String] {
        let to = index + delta
        guard order.indices.contains(index), order.indices.contains(to) else { return order }
        var m = order
        let x = m.remove(at: index)
        m.insert(x, at: to)
        return m
    }

    static func pinTop(_ order: [String], _ index: Int) -> [String] {
        guard order.indices.contains(index), index != 0 else { return order }
        var m = order
        let x = m.remove(at: index)
        m.insert(x, at: 0)
        return m
    }
}

/// 网易云音频 CDN 海外高速节点候选
enum NeteaseCdn {
    static func candidates(_ url: String?) -> [String] {
        let u = (url ?? "").trimmingCharacters(in: .whitespaces)
        if u.isEmpty { return [] }
        var out: [String] = []
        func add(_ s: String) { if !out.contains(s) { out.append(s) } }
        if u.contains(".music.126.net/") && (u.hasPrefix("http://") || u.hasPrefix("https://")) {
            guard let r = u.range(of: ".music.126.net/") else { add(u); return out }
            let prefix = String(u[..<r.lowerBound])
            let rest = String(u[r.upperBound...])
            let origHost = (prefix.components(separatedBy: "://").last ?? "").trimmingCharacters(in: .whitespaces).lowercased()
            add("https://m704.music.126.net/" + rest)
            add("https://m702.music.126.net/" + rest)
            add("https://" + origHost + ".music.126.net/" + rest)
            add("http://" + origHost + ".music.126.net/" + rest)
        } else if u.contains("music.126.net/") {
            if u.hasPrefix("https://") { add(u); add("http://" + u.dropFirst(8)) }
            else if u.hasPrefix("http://") { add("https://" + u.dropFirst(7)); add(u) }
            else { add(u) }
        } else { add(u) }
        return out
    }
}

enum CachePolicy {
    static let dayMs: Int64 = 24 * 60 * 60 * 1000
    static func isExpired(_ lastPlayedMs: Int64, _ nowMs: Int64, _ days: Int) -> Bool {
        if days <= 0 { return false }
        return nowMs - lastPlayedMs > Int64(days) * dayMs
    }
}

enum RegionDetect {
    static func detect() -> String {
        if let t = Http.get("https://www.cloudflare.com/cdn-cgi/trace", timeoutSec: 4) {
            for line in t.components(separatedBy: .newlines) where line.hasPrefix("loc=") {
                let v = String(line.dropFirst(4)).trimmingCharacters(in: .whitespaces)
                if v.count == 2 { return v.uppercased() }
            }
        }
        if let j = Http.json(Http.get("https://api.country.is/", timeoutSec: 4)) {
            let v = j["country"].string
            if v.count == 2 { return v.uppercased() }
        }
        if let j = Http.json(Http.get("http://ip-api.com/json/?fields=status,countryCode", timeoutSec: 4)) {
            let v = j["countryCode"].string
            if v.count == 2 { return v.uppercased() }
        }
        return ""
    }

    static func isChina(_ policy: String, _ detected: String) -> Bool {
        switch policy {
        case "china": return true
        case "overseas": return false
        default: return detected.isEmpty || detected == "CN"
        }
    }
}
