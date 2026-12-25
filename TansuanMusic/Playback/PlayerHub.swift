import Foundation
import AVFoundation
import MediaPlayer
import UIKit
import Combine
import MediaToolbox

/// 播放中枢：队列、音源解析、歌词、锁屏/耳机控制、缓存（对应安卓 PlayerHub.kt）
final class PlayerHub: ObservableObject {
    static let shared = PlayerHub()

    let prefs = Prefs.shared
    let cache = AudioCache.shared
    let lyricsEngine = LyricsEngine.shared

    private let player = AVPlayer()
    private var currentItem: AVPlayerItem?
    private var tapContext: TapContext?
    private var timeObserver: Any?
    private var statusObserver: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?
    private var started = false

    @Published var queue: [Song] = []
    @Published private(set) var index: Int = -1
    var current: Song? { queue.indices.contains(index) ? queue[index] : nil }

    @Published var isPlaying = false
    @Published var positionMs: Int64 = 0
    @Published var durationMs: Int64 = 0
    @Published var resolving = false
    @Published var message: String? = nil
    @Published var repeatMode: RepeatMode = .list
    @Published var activePlatform = ""
    @Published var qualityLabel = ""
    @Published var favoritesVersion = 0
    @Published var libraryVersion = 0

    @Published var lyrics = ParsedLyrics()
    @Published var lyricsLoading = false
    @Published var lyricOffsetMs: Int64 = 0
    @Published var lyricStyleTick = 0
    @Published var showTranslation = true

    @Published var isCnRegion = true
    @Published var detectedCountry = ""
    @Published var priorityVersion = 0

    private var playSeq = 0
    private var triedCandidates: [String] = []
    private var currentResolved: ResolvedAudio?
    private var fallbackTried = Set<String>()
    private var lyricSeq = 0
    private var wantsPlay = false
    private var pendingRestorePosition: Int64 = 0
    private var artworkCache: [String: UIImage] = [:]
    private var lastNowPlayingUpdate: Double = 0

    private init() {
        repeatMode = RepeatMode(rawValue: prefs.repeatMode) ?? .list
        showTranslation = prefs.showTranslation
        detectedCountry = prefs.detectedCountry
    }

    var effectiveOrder: [String] { SourcePriority.effective(prefs.customPriority, isCnRegion) }

    // MARK: 启动

    func start() {
        if started { return }
        started = true
        configureAudioSession()
        setupRemoteCommands()
        player.automaticallyWaitsToMinimizeStalling = true
        player.actionAtItemEnd = .pause
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.2, preferredTimescale: 600), queue: .main) { [weak self] t in
            guard let self = self else { return }
            let s = t.seconds
            if s.isFinite { self.positionMs = max(0, Int64(s * 1000)) }
            if let d = self.currentItem?.duration.seconds, d.isFinite, d > 0 { self.durationMs = Int64(d * 1000) }
            self.updateNowPlayingElapsed()
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            self?.handleInterruption(n)
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] n in
            self?.handleRouteChange(n)
        }
        restoreQueue()
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            self.cache.cleanupExpired(self.prefs.cacheExpireDays)
            let cc = RegionDetect.detect()
            if !cc.isEmpty {
                self.prefs.detectedCountry = cc
                DispatchQueue.main.async {
                    self.detectedCountry = cc
                    self.isCnRegion = RegionDetect.isChina(self.prefs.regionPolicy, cc)
                }
            }
        }
        isCnRegion = RegionDetect.isChina(prefs.regionPolicy, prefs.detectedCountry)
    }

    func configureAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("audio session error: \(error)")
        }
    }

    private func handleInterruption(_ n: Notification) {
        guard let info = n.userInfo,
              let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if type == .began {
            isPlaying = false
        } else if type == .ended {
            let opts = (info[AVAudioSessionInterruptionOptionKey] as? UInt) ?? 0
            if AVAudioSession.InterruptionOptions(rawValue: opts).contains(.shouldResume) && wantsPlay {
                try? AVAudioSession.sharedInstance().setActive(true)
                player.play()
                isPlaying = true
            }
        }
    }

    private func handleRouteChange(_ n: Notification) {
        guard let info = n.userInfo,
              let raw = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        if reason == .oldDeviceUnavailable {
            // 耳机 / 蓝牙断开：暂停，避免外放
            player.pause()
            isPlaying = false
            wantsPlay = false
            updateNowPlaying()
        }
    }

    private func restoreQueue() {
        let q = prefs.queue()
        if !q.isEmpty {
            queue = q
            index = min(max(0, prefs.queueIndex), q.count - 1)
            pendingRestorePosition = prefs.lastPositionMs
            loadLyrics(queue[index])
        }
    }

    private func persistQueue() {
        prefs.saveQueue(queue)
        prefs.queueIndex = max(0, index)
    }

    // MARK: 队列操作

    func playList(_ songs: [Song], _ start: Int) {
        if songs.isEmpty { return }
        queue = songs
        index = min(max(0, start), songs.count - 1)
        persistQueue()
        playCurrent()
    }

    func playSong(_ song: Song) {
        if let existing = queue.firstIndex(where: { $0.songKey == song.songKey && $0.id == song.id }) {
            index = existing
        } else if index < 0 {
            queue.append(song)
            index = 0
        } else {
            queue.insert(song, at: index + 1)
            index += 1
        }
        persistQueue()
        playCurrent()
    }

    func playAt(_ i: Int) {
        guard queue.indices.contains(i) else { return }
        index = i
        persistQueue()
        playCurrent()
    }

    func playNextInQueue(_ song: Song) {
        if index < 0 { playSong(song); return }
        queue.insert(song, at: index + 1)
        persistQueue()
        message = "已添加到下一首播放"
    }

    func addToQueue(_ song: Song) {
        queue.append(song)
        if index < 0 { index = 0 }
        persistQueue()
        message = "已加入播放队列"
    }

    func removeFromQueue(_ i: Int) {
        guard queue.indices.contains(i) else { return }
        let wasCurrent = i == index
        queue.remove(at: i)
        if queue.isEmpty {
            index = -1
            player.pause()
            player.replaceCurrentItem(with: nil)
            currentItem = nil
            isPlaying = false
            persistQueue()
            return
        }
        if i < index { index -= 1 }
        else if wasCurrent { index = min(index, queue.count - 1); playCurrent() }
        persistQueue()
    }

    func clearQueue() {
        queue = []
        index = -1
        player.pause()
        player.replaceCurrentItem(with: nil)
        currentItem = nil
        isPlaying = false
        lyrics = ParsedLyrics()
        persistQueue()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: 播放控制

    func togglePlay() {
        guard let song = current else { return }
        if currentItem == nil {
            playCurrent(resumeAt: pendingRestorePosition)
            return
        }
        _ = song
        if isPlaying {
            player.pause()
            isPlaying = false
            wantsPlay = false
            prefs.lastPositionMs = positionMs
        } else {
            try? AVAudioSession.sharedInstance().setActive(true)
            if let d = currentItem?.duration.seconds, d.isFinite, positionMs >= Int64(d * 1000) - 300 {
                player.seek(to: .zero)
            }
            player.play()
            isPlaying = true
            wantsPlay = true
        }
        updateNowPlaying()
    }

    func next(user: Bool = true) {
        if queue.isEmpty { return }
        if repeatMode == .shuffle && queue.count > 1 {
            var n = index
            while n == index { n = Int.random(in: 0..<queue.count) }
            index = n
        } else if index + 1 < queue.count {
            index += 1
        } else if repeatMode == .once && !user {
            player.pause(); isPlaying = false; return
        } else {
            index = 0
        }
        persistQueue()
        playCurrent()
    }

    func previous() {
        if queue.isEmpty { return }
        if currentItem != nil && positionMs > 4000 { seekTo(0); return }
        index = index - 1 >= 0 ? index - 1 : queue.count - 1
        persistQueue()
        playCurrent()
    }

    private func onEnded() {
        switch repeatMode {
        case .one:
            player.seek(to: .zero)
            player.play()
            isPlaying = true
        case .once:
            if index + 1 < queue.count { next(user: false) }
            else {
                player.pause()
                player.seek(to: .zero)
                isPlaying = false
                wantsPlay = false
            }
        default:
            next(user: false)
        }
    }

    func setRepeat(_ mode: RepeatMode) {
        repeatMode = mode
        prefs.repeatMode = mode.rawValue
    }

    func seekTo(_ ms: Int64) {
        let t = CMTime(seconds: Double(max(0, ms)) / 1000.0, preferredTimescale: 600)
        player.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero)
        positionMs = max(0, ms)
        updateNowPlaying()
    }

    func switchSource(_ platform: String) {
        guard let s = current else { return }
        prefs.setLockedSource(s.songKey, platform)
        playCurrent(forcePlatform: platform)
    }

    // MARK: 解析并播放

    func playCurrent(forcePlatform: String? = nil, resumeAt: Int64 = 0) {
        guard let song = current else { return }
        playSeq += 1
        let seq = playSeq
        fallbackTried = []
        resolving = true
        pendingRestorePosition = 0
        loadLyrics(song)
        prefs.addRecent(song)
        libraryVersion += 1
        let order = effectiveOrder
        let quality = prefs.quality
        let locked = prefs.lockedSource(song.songKey)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            var resolved: ResolvedAudio? = nil
            if song.isLocal {
                resolved = ResolvedAudio(url: song.localUri, platform: Platforms.local, sourceId: song.id, qualityLabel: "本地")
            } else if forcePlatform == nil, let cached = self.cache.cachedFile(song) {
                self.cache.touch(song)
                resolved = ResolvedAudio(url: cached.path, platform: song.platform, sourceId: song.id, qualityLabel: "缓存")
            } else {
                resolved = SourceEngine.resolve(song, quality, order, forcePlatform: forcePlatform, locked: locked)
            }
            DispatchQueue.main.async {
                if seq != self.playSeq { return }
                self.resolving = false
                guard let r = resolved else {
                    self.message = "《\(song.title)》暂时没有可播放的音源，已尝试切换下一个音源"
                    self.activePlatform = ""
                    return
                }
                self.currentResolved = r
                self.triedCandidates = []
                self.activePlatform = r.platform
                self.qualityLabel = r.qualityLabel
                self.startResolved(song, r, r.candidates.first ?? r.url, resumeAt: resumeAt)
                if !song.isLocal && !r.url.hasPrefix("/") && !r.url.hasPrefix("file:") {
                    DispatchQueue.global(qos: .utility).async { self.cache.downloadToCache(song, r) }
                }
            }
        }
    }

    private func makeURL(_ s: String) -> URL? {
        if s.hasPrefix("/") { return URL(fileURLWithPath: s) }
        if s.hasPrefix("file:") { return URL(string: s) }
        return URL(string: s)
    }

    private func startResolved(_ song: Song, _ resolved: ResolvedAudio, _ url: String, resumeAt: Int64 = 0) {
        triedCandidates.append(url)
        guard let u = makeURL(url) else { handleError(); return }
        var options: [String: Any] = [:]
        if !u.isFileURL && !resolved.headers.isEmpty {
            options["AVURLAssetHTTPHeaderFieldsKey"] = resolved.headers
        }
        let asset = AVURLAsset(url: u, options: options)
        let item = AVPlayerItem(asset: asset)
        removeItemObservers()
        currentItem = item
        tapContext = nil
        player.replaceCurrentItem(with: item)
        positionMs = 0
        durationMs = song.durationMs

        statusObserver = item.observe(\.status, options: [.new]) { [weak self] it, _ in
            DispatchQueue.main.async {
                guard let self = self, self.currentItem === it else { return }
                if it.status == .failed { self.handleError() }
            }
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            self?.onEnded()
        }
        failObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            self?.handleError()
        }

        try? AVAudioSession.sharedInstance().setActive(true)
        if resumeAt > 0 {
            player.seek(to: CMTime(seconds: Double(resumeAt) / 1000.0, preferredTimescale: 600))
            positionMs = resumeAt
        }
        player.play()
        isPlaying = true
        wantsPlay = true
        updateNowPlaying()
        loadArtwork(song)

        // 异步挂载音频 tap（能量分析 + EQ）
        let preset = prefs.fxPreset
        let seq = playSeq
        asset.loadValuesAsynchronously(forKeys: ["tracks"]) { [weak self] in
            DispatchQueue.main.async {
                guard let self = self, self.currentItem === item, seq == self.playSeq else { return }
                if let made = AudioTapFactory.makeTap(preset: preset) {
                    AudioTapFactory.attach(made.0, to: item)
                    self.tapContext = made.1
                }
            }
        }
    }

    private func removeItemObservers() {
        statusObserver?.invalidate()
        statusObserver = nil
        if let o = endObserver { NotificationCenter.default.removeObserver(o) }
        if let o = failObserver { NotificationCenter.default.removeObserver(o) }
        endObserver = nil
        failObserver = nil
    }

    private func handleError() {
        guard let song = current, let resolved = currentResolved else { return }
        let seq = playSeq
        if let nextCand = resolved.candidates.first(where: { !triedCandidates.contains($0) }) {
            startResolved(song, resolved, nextCand)
            return
        }
        if song.isLocal { message = "本地文件无法播放"; isPlaying = false; return }
        // 缓存文件损坏时删除
        if resolved.qualityLabel == "缓存", let f = cache.cachedFile(song) { try? FileManager.default.removeItem(at: f) }
        fallbackTried.insert(resolved.platform)
        let order = effectiveOrder.filter { !fallbackTried.contains($0) }
        let quality = prefs.quality
        resolving = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            var found: ResolvedAudio? = nil
            var tried: [String] = []
            for p in order {
                found = SourceEngine.resolveOn(p, song, quality)
                if found != nil { break }
                tried.append(p)
            }
            DispatchQueue.main.async {
                if seq != self.playSeq { return }
                self.resolving = false
                for t in tried { self.fallbackTried.insert(t) }
                if let f = found {
                    self.currentResolved = f
                    self.triedCandidates = []
                    self.activePlatform = f.platform
                    self.qualityLabel = f.qualityLabel
                    self.message = "已自动切换到" + Platforms.label(f.platform)
                    self.startResolved(song, f, f.url)
                    DispatchQueue.global(qos: .utility).async { self.cache.downloadToCache(song, f) }
                } else {
                    self.isPlaying = false
                    self.message = "播放失败：所有音源均不可用"
                }
            }
        }
    }

    // MARK: 音效

    func applyFxPreset(_ name: String) {
        prefs.fxPreset = name
        tapContext?.analyzer.setPreset(name)
    }

    // MARK: 歌词

    func loadLyrics(_ song: Song) {
        lyricSeq += 1
        let seq = lyricSeq
        lyrics = ParsedLyrics()
        lyricsLoading = true
        lyricOffsetMs = prefs.lyricOffset(song.songKey)
        let bound = prefs.lyricBinding(song.songKey)
        let platform = activePlatform.isEmpty ? song.platform : activePlatform
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            var p: ParsedLyrics
            if let b = bound, let parsed = LyricsEngine.parseBound(b) {
                p = self.lyricsEngine.withTranslation(song, parsed)
            } else {
                p = self.lyricsEngine.load(song, platform, boundRaw: nil)
            }
            DispatchQueue.main.async {
                if seq != self.lyricSeq { return }
                self.lyrics = p
                self.lyricsLoading = false
            }
        }
    }

    func applyLyricCandidate(_ song: Song, _ raw: String, _ parsed: ParsedLyrics) {
        prefs.setLyricBinding(song.songKey, raw)
        lyricsEngine.bindRaw(song, raw)
        lyricSeq += 1
        lyrics = parsed
        lyricsLoading = false
        // 绑定后补齐翻译
        let seq = lyricSeq
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let p = self.lyricsEngine.withTranslation(song, parsed)
            DispatchQueue.main.async {
                if seq == self.lyricSeq { self.lyrics = p }
            }
        }
    }

    func adjustLyricOffset(_ delta: Int64) {
        guard let s = current else { return }
        lyricOffsetMs += delta
        prefs.setLyricOffset(s.songKey, lyricOffsetMs)
    }

    func resetLyricOffset() {
        guard let s = current else { return }
        lyricOffsetMs = 0
        prefs.setLyricOffset(s.songKey, 0)
    }

    func setShowTranslation(_ on: Bool) {
        showTranslation = on
        prefs.showTranslation = on
    }

    // MARK: 喜欢 / 下载

    func isFavorite(_ song: Song) -> Bool { prefs.isFavorite(song) }

    @discardableResult
    func toggleFavorite(_ song: Song) -> Bool {
        let added = prefs.toggleFavorite(song)
        favoritesVersion += 1
        message = added ? "已添加到喜欢" : "已取消喜欢"
        return added
    }

    func download(_ song: Song) {
        if song.isLocal { message = "这首歌已经在本地"; return }
        message = "开始下载《\(song.title)》"
        let order = effectiveOrder
        let quality = prefs.quality
        let locked = prefs.lockedSource(song.songKey)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            var path: String? = nil
            if let r = SourceEngine.resolve(song, quality, order, forcePlatform: nil, locked: locked) {
                path = self.cache.downloadSong(song, r)
            }
            DispatchQueue.main.async {
                self.libraryVersion += 1
                self.message = path != nil ? "已下载《\(song.title)》到 文件/碳酸Music/下载" : "下载失败：《\(song.title)》暂无可下载音源"
            }
        }
    }

    // MARK: 锁屏 / 控制中心 / 耳机

    private func setupRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.isEnabled = true
        c.pauseCommand.isEnabled = true
        c.togglePlayPauseCommand.isEnabled = true
        c.nextTrackCommand.isEnabled = true
        c.previousTrackCommand.isEnabled = true
        c.changePlaybackPositionCommand.isEnabled = true
        c.playCommand.addTarget { [weak self] _ in
            guard let self = self else { return .commandFailed }
            if !self.isPlaying { self.togglePlay() }
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            guard let self = self else { return .commandFailed }
            if self.isPlaying { self.togglePlay() }
            return .success
        }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.togglePlay()
            return .success
        }
        c.nextTrackCommand.addTarget { [weak self] _ in
            self?.next(user: true)
            return .success
        }
        c.previousTrackCommand.addTarget { [weak self] _ in
            self?.previous()
            return .success
        }
        c.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let self = self, let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self.seekTo(Int64(e.positionTime * 1000))
            return .success
        }
    }

    private func updateNowPlayingElapsed() {
        let now = CACurrentMediaTimeSafe()
        if now - lastNowPlayingUpdate < 1.0 { return }
        lastNowPlayingUpdate = now
        updateNowPlaying()
    }

    private func CACurrentMediaTimeSafe() -> Double { Date().timeIntervalSince1970 }

    func updateNowPlaying() {
        guard let song = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        info[MPMediaItemPropertyTitle] = song.title
        info[MPMediaItemPropertyArtist] = song.artist
        info[MPMediaItemPropertyAlbumTitle] = song.album
        info[MPMediaItemPropertyPlaybackDuration] = Double(durationMs) / 1000.0
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = Double(positionMs) / 1000.0
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0
        if let img = artworkCache[song.coverUrl] {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func loadArtwork(_ song: Song) {
        let url = song.coverUrl
        guard !url.isEmpty, artworkCache[url] == nil else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let data = Http.getData(url, timeoutSec: 10), let img = UIImage(data: data) else { return }
            DispatchQueue.main.async {
                guard let self = self else { return }
                if self.artworkCache.count > 30 { self.artworkCache.removeAll() }
                self.artworkCache[url] = img
                if self.current?.coverUrl == url { self.updateNowPlaying() }
            }
        }
    }
}
