import Foundation
import CoreGraphics

// MARK: - 平台

enum Platforms {
    static let netease = "netease"
    static let kugou = "kugou"
    static let joox = "joox"
    static let qq = "qq"
    static let kuwo = "kuwo"
    static let bilibili = "bilibili"
    static let youtube = "youtube"
    static let local = "local"
    static let apple = "apple"
    static let deezer = "deezer"

    /// 可解析播放的 7 大平台
    static let all: [String] = [netease, kugou, joox, qq, kuwo, bilibili, youtube]

    static func label(_ p: String) -> String {
        switch p {
        case netease: return "网易云音乐"
        case kugou: return "酷狗音乐"
        case joox: return "JOOX"
        case qq: return "QQ音乐"
        case kuwo: return "酷我音乐"
        case bilibili: return "哔哩哔哩"
        case youtube: return "YouTube"
        case local: return "本地音乐"
        case apple: return "Apple Music"
        case deezer: return "Deezer"
        case "migu": return "咪咕音乐"
        case "spotify": return "Spotify"
        default: return p
        }
    }
}

// MARK: - 歌曲

struct Song: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var artist: String
    var album: String = ""
    var durationMs: Int64 = 0
    var coverUrl: String = ""
    var platform: String = ""
    var localUri: String = ""

    init(id: String, title: String, artist: String, album: String = "", durationMs: Int64 = 0,
         coverUrl: String = "", platform: String = "", localUri: String = "") {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.durationMs = durationMs
        self.coverUrl = coverUrl
        self.platform = platform
        self.localUri = localUri
    }

    /// 跨平台匹配与绑定的稳定键：歌名+歌手
    var songKey: String {
        if platform == Platforms.local { return "local:" + id }
        return Song.normKey(title, artist)
    }

    var isLocal: Bool { platform == Platforms.local || !localUri.isEmpty }

    /// 列表中的唯一标识（同一首歌可能来自不同平台）
    var rowId: String { platform + "|" + id + "|" + localUri }

    static func normKey(_ title: String, _ artist: String) -> String {
        func n(_ s: String) -> String {
            let lowered = s.lowercased()
            var out = ""
            for ch in lowered {
                if ch.isWhitespace { continue }
                if ch.isPunctuation || ch.isSymbol { continue }
                if "，。！？、（）【】《》“”‘’·".contains(ch) { continue }
                out.append(ch)
            }
            return out
        }
        let seps = CharacterSet(charactersIn: "/&、,，")
        let a = artist.components(separatedBy: seps).first?.trimmingCharacters(in: .whitespaces) ?? artist
        return n(title) + "|" + n(a)
    }

    enum CodingKeys: String, CodingKey {
        case id, title, artist, album, durationMs, coverUrl, platform, localUri
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? ""
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        artist = (try? c.decode(String.self, forKey: .artist)) ?? ""
        album = (try? c.decode(String.self, forKey: .album)) ?? ""
        durationMs = (try? c.decode(Int64.self, forKey: .durationMs)) ?? 0
        coverUrl = (try? c.decode(String.self, forKey: .coverUrl)) ?? ""
        platform = (try? c.decode(String.self, forKey: .platform)) ?? ""
        localUri = (try? c.decode(String.self, forKey: .localUri)) ?? ""
    }
}

struct PlaylistCard: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var coverUrl: String
    var creator: String = ""
    var playCount: Int64 = 0
    var trackCount: Int = 0
    var source: String = Platforms.netease
}

struct HallCategory: Hashable, Identifiable {
    var id: String
    var label: String
    var neCat: String = ""
    var query: String = ""
    var playlistId: String = ""
    var group: String = ""
    var countries: [String] = []
    var dzQuery: String = ""
    var regional: Bool = false
}

enum Quality: String, CaseIterable, Codable {
    case standard, high, lossless

    var label: String {
        switch self {
        case .standard: return "标清"
        case .high: return "高清"
        case .lossless: return "无损"
        }
    }

    var br: Int {
        switch self {
        case .standard: return 128
        case .high: return 320
        case .lossless: return 740
        }
    }

    static func from(_ k: String?) -> Quality {
        guard let k = k, let q = Quality(rawValue: k) else { return .high }
        return q
    }
}

struct ResolvedAudio {
    var url: String
    var platform: String
    var sourceId: String
    var qualityLabel: String
    var headers: [String: String] = [:]
    var candidates: [String]

    init(url: String, platform: String, sourceId: String, qualityLabel: String,
         headers: [String: String] = [:], candidates: [String]? = nil) {
        self.url = url
        self.platform = platform
        self.sourceId = sourceId
        self.qualityLabel = qualityLabel
        self.headers = headers
        self.candidates = candidates ?? [url]
    }
}

// MARK: - 歌词

struct WordTiming: Hashable {
    var startMs: Int64
    var text: String
}

struct LyricLine: Hashable, Identifiable {
    var timeMs: Int64
    var text: String
    var translation: String = ""
    var words: [WordTiming] = []
    var endMs: Int64 = 0
    var id: String { "\(timeMs)|\(text)" }
}

struct ParsedLyrics: Hashable {
    var lines: [LyricLine] = []
    var synced: Bool = false
    var offsetMs: Int64 = 0
    var source: String = ""
    var isEmpty: Bool { lines.isEmpty }
}

struct LyricCandidateItem: Hashable, Identifiable {
    var source: String
    var id: String
    var title: String
    var artist: String
    var extra: String = ""
    var rowId: String { source + "|" + id }
}

// MARK: - 播放模式

enum RepeatMode: Int, CaseIterable {
    case list = 0      // 列表循环
    case one = 1       // 单曲循环
    case shuffle = 2   // 随机播放
    case once = 3      // 顺序播放：播完最后一首停止

    var label: String {
        switch self {
        case .list: return "列表循环"
        case .one: return "单曲循环"
        case .shuffle: return "随机播放"
        case .once: return "顺序播放"
        }
    }

    var symbol: String {
        switch self {
        case .list: return "repeat"
        case .one: return "repeat.1"
        case .shuffle: return "shuffle"
        case .once: return "list.number"
        }
    }

    /// 菜单顺序：列表循环 / 顺序播放 / 单曲循环 / 随机播放
    static let menuOrder: [RepeatMode] = [.list, .once, .one, .shuffle]
}
