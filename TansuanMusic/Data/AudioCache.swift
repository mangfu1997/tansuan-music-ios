import Foundation

/// 在线音频滑动窗口缓存（默认 30 天，按最后播放时间清理）+ 本地下载
final class AudioCache {
    static let shared = AudioCache()
    let dir: URL
    let downloadDir: URL
    private let indexURL: URL
    private let lock = NSLock()

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        dir = caches.appendingPathComponent("online_audio", isDirectory: true)
        indexURL = dir.appendingPathComponent("access_index.json")
        downloadDir = LocalFiles.documents.appendingPathComponent("下载", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: downloadDir, withIntermediateDirectories: true)
    }

    static func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    private func loadIndex() -> [String: Int64] {
        guard let data = try? Data(contentsOf: indexURL) else { return [:] }
        let o = JSON.parse(data)
        var m: [String: Int64] = [:]
        for k in o.keys { m[k] = o[k].int64 }
        return m
    }

    private func saveIndex(_ m: [String: Int64]) {
        try? JSON.stringify(m).write(to: indexURL, atomically: true, encoding: .utf8)
    }

    func keyFor(_ song: Song) -> String {
        let raw = song.platform + "_" + song.id
        return String(raw.map { c -> Character in
            if c.isASCII && (c.isLetter || c.isNumber || c == "_" || c == "-") { return c }
            return "_"
        })
    }

    private func files() -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])) ?? []
    }

    private func size(_ u: URL) -> Int64 {
        let v = try? u.resourceValues(forKeys: [.fileSizeKey])
        return Int64(v?.fileSize ?? 0)
    }

    func cachedFile(_ song: Song) -> URL? {
        let k = keyFor(song)
        return files().first { $0.lastPathComponent.hasPrefix(k + ".") && !$0.lastPathComponent.hasSuffix(".part") && size($0) > 1024 }
    }

    func touch(_ song: Song) {
        lock.lock(); defer { lock.unlock() }
        var m = loadIndex()
        m[keyFor(song)] = AudioCache.nowMs()
        saveIndex(m)
    }

    func extOf(_ url: String, _ platform: String) -> String {
        let path = url.before("?").lowercased()
        if path.hasSuffix(".flac") { return "flac" }
        if path.hasSuffix(".m4a") || path.hasSuffix(".mp4") || platform == Platforms.bilibili || platform == Platforms.youtube { return "m4a" }
        if path.hasSuffix(".ogg") { return "ogg" }
        if path.hasSuffix(".aac") { return "aac" }
        return "mp3"
    }

    /// 下载远程文件到 dest，成功返回 true
    static func download(_ url: String, headers: [String: String], to dest: URL) -> Bool {
        guard let data = Http.getData(url, headers: headers, timeoutSec: 60) else { return false }
        if data.count < 1024 { return false }
        // 排除返回的错误页面
        if let head = String(data: data.prefix(64), encoding: .utf8)?.lowercased(), head.contains("<html") || head.contains("<!doctype") { return false }
        do { try data.write(to: dest, options: .atomic); return true } catch { return false }
    }

    /// 下载到缓存目录
    @discardableResult
    func downloadToCache(_ song: Song, _ resolved: ResolvedAudio) -> URL? {
        let k = keyFor(song)
        if let existing = cachedFile(song) { return existing }
        let cands = resolved.candidates.isEmpty ? [resolved.url] : resolved.candidates
        for u in cands {
            let target = dir.appendingPathComponent(k + "." + extOf(u, resolved.platform))
            let part = dir.appendingPathComponent(k + ".part")
            if AudioCache.download(u, headers: resolved.headers, to: part), size(part) > 16 * 1024 {
                for f in files() where f.lastPathComponent.hasPrefix(k + ".") && f.lastPathComponent != part.lastPathComponent {
                    try? FileManager.default.removeItem(at: f)
                }
                do {
                    try FileManager.default.moveItem(at: part, to: target)
                    touch(song)
                    return target
                } catch {}
            }
            try? FileManager.default.removeItem(at: part)
        }
        return nil
    }

    func cachedSongs() -> [(String, URL, Int64)] {
        files().filter { $0.lastPathComponent != "access_index.json" && !$0.lastPathComponent.hasSuffix(".part") }
            .map { ($0.lastPathComponent, $0, size($0)) }
    }

    func cacheCount() -> Int { cachedSongs().count }

    func sizeBytes() -> Int64 {
        files().filter { $0.lastPathComponent != "access_index.json" }.reduce(0) { $0 + size($1) }
    }

    @discardableResult
    func clearAll() -> Int {
        var n = 0
        for f in files() { if (try? FileManager.default.removeItem(at: f)) != nil { n += 1 } }
        return n
    }

    /// 清理超过 days 天未播放的缓存；days<=0 永久
    @discardableResult
    func cleanupExpired(_ days: Int) -> Int {
        if days <= 0 { return 0 }
        lock.lock(); defer { lock.unlock() }
        var idx = loadIndex()
        let now = AudioCache.nowMs()
        var n = 0
        for f in files() {
            if f.lastPathComponent == "access_index.json" { continue }
            let k = (f.lastPathComponent as NSString).deletingPathExtension
            var last = idx[k]
            if last == nil {
                let d = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
                last = Int64(d.timeIntervalSince1970 * 1000)
            }
            if CachePolicy.isExpired(last ?? now, now, days) {
                if (try? FileManager.default.removeItem(at: f)) != nil { n += 1 }
                idx.removeValue(forKey: k)
            }
        }
        saveIndex(idx)
        return n
    }

    // MARK: 下载到本地（Documents/下载，可在「文件」App 中查看）

    private var metaURL: URL { downloadDir.appendingPathComponent("downloads.json") }

    func downloadedSongs() -> [Song] {
        var map: [String: Song] = [:]
        if let data = try? Data(contentsOf: metaURL), let m = try? JSONDecoder().decode([String: Song].self, from: data) { map = m }
        let fs = (try? FileManager.default.contentsOfDirectory(at: downloadDir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        var out: [(Date, Song)] = []
        for f in fs {
            let name = f.lastPathComponent
            if name.hasSuffix(".json") || name.hasSuffix(".lrc") { continue }
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: f.path, isDirectory: &isDir)
            if isDir.boolValue { continue }
            let base = (name as NSString).deletingPathExtension
            var song: Song
            if let m = map[name] { song = m }
            else {
                let title = base.contains(" - ") ? String(base[base.range(of: " - ")!.upperBound...]) : base
                let artist = base.contains(" - ") ? base.before(" - ") : ""
                song = Song(id: "dl_" + name, title: title, artist: artist, platform: Platforms.local)
            }
            song.platform = Platforms.local
            song.localUri = "下载/" + name
            let d = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date.distantPast
            out.append((d, song))
        }
        return out.sorted { $0.0 > $1.0 }.map { $0.1 }
    }

    func safeName(_ s: String) -> String {
        let bad = CharacterSet(charactersIn: "\\/:*?\"<>|")
        let cleaned = s.components(separatedBy: bad).joined(separator: "_").trimmingCharacters(in: .whitespaces)
        return String(cleaned.prefix(80))
    }

    func downloadSong(_ song: Song, _ resolved: ResolvedAudio) -> String? {
        let ext = extOf(resolved.url, resolved.platform)
        let name = safeName(song.artist + " - " + song.title) + "." + ext
        let dest = downloadDir.appendingPathComponent(name)
        var ok = false
        if let cached = cachedFile(song) {
            try? FileManager.default.removeItem(at: dest)
            if (try? FileManager.default.copyItem(at: cached, to: dest)) != nil { ok = true }
        }
        if !ok {
            for u in (resolved.candidates.isEmpty ? [resolved.url] : resolved.candidates) {
                if AudioCache.download(u, headers: resolved.headers, to: dest), size(dest) > 16 * 1024 { ok = true; break }
            }
        }
        if !ok { try? FileManager.default.removeItem(at: dest); return nil }
        var map: [String: Song] = [:]
        if let data = try? Data(contentsOf: metaURL), let m = try? JSONDecoder().decode([String: Song].self, from: data) { map = m }
        map[name] = song
        if let data = try? JSONEncoder().encode(map) { try? data.write(to: metaURL) }
        return dest.path
    }

    func deleteDownload(_ song: Song) -> Bool {
        guard let p = LocalFiles.path(for: song.localUri) else { return false }
        let f = URL(fileURLWithPath: p)
        guard f.path.hasPrefix(downloadDir.path) else { return false }
        if let data = try? Data(contentsOf: metaURL), var m = try? JSONDecoder().decode([String: Song].self, from: data) {
            m.removeValue(forKey: f.lastPathComponent)
            if let d = try? JSONEncoder().encode(m) { try? d.write(to: metaURL) }
        }
        return (try? FileManager.default.removeItem(at: f)) != nil
    }
}
