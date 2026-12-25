import Foundation

enum LrcParser {
    static let tsRe = try! NSRegularExpression(pattern: "\\[(\\d{1,3}):(\\d{1,2})(?:[.:](\\d{1,3}))?\\]")
    static let metaRe = try! NSRegularExpression(pattern: "^\\[([a-zA-Z#]+):(.*)\\]$")
    static let wordRe = try! NSRegularExpression(pattern: "<(\\d{1,3}):(\\d{1,2})(?:[.:](\\d{1,3}))?>")

    static func matches(_ re: NSRegularExpression, _ s: String) -> [NSTextCheckingResult] {
        re.matches(in: s, options: [], range: NSRange(location: 0, length: (s as NSString).length))
    }

    static func group(_ m: NSTextCheckingResult, _ i: Int, _ s: NSString) -> String? {
        let r = m.range(at: i)
        if r.location == NSNotFound { return nil }
        return s.substring(with: r)
    }

    static func toMs(_ min: String, _ sec: String, _ frac: String?) -> Int64 {
        let f = frac ?? "0"
        let ms: Int64
        switch f.count {
        case 0: ms = 0
        case 1: ms = (Int64(f) ?? 0) * 100
        case 2: ms = (Int64(f) ?? 0) * 10
        default: ms = Int64(f.prefix(3)) ?? 0
        }
        return ((Int64(min) ?? 0) * 60 + (Int64(sec) ?? 0)) * 1000 + ms
    }

    static func parse(_ text: String?, source: String = "") -> ParsedLyrics {
        guard let text = text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return ParsedLyrics(source: source) }
        var cleaned = text
        if cleaned.hasPrefix("\u{FEFF}") { cleaned = String(cleaned.dropFirst()) }
        cleaned = cleaned.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var timed: [LyricLine] = []
        var plain: [String] = []
        var offset: Int64 = 0
        for raw in cleaned.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            let ns = line as NSString
            let ms = matches(tsRe, line)
            if !ms.isEmpty {
                let body = tsRe.stringByReplacingMatches(in: line, options: [], range: NSRange(location: 0, length: ns.length), withTemplate: "")
                    .trimmingCharacters(in: .whitespaces)
                if body.isEmpty { continue }
                let (plainText, words) = parseWords(body)
                if plainText.isEmpty { continue }
                for m in ms {
                    let t = toMs(group(m, 1, ns) ?? "0", group(m, 2, ns) ?? "0", group(m, 3, ns))
                    timed.append(LyricLine(timeMs: t, text: plainText, words: words))
                }
            } else {
                if let mm = matches(metaRe, line).first {
                    if (group(mm, 1, ns) ?? "").lowercased() == "offset" {
                        offset = Int64((group(mm, 2, ns) ?? "").trimmingCharacters(in: .whitespaces)) ?? 0
                    }
                } else {
                    plain.append(line)
                }
            }
        }
        if !timed.isEmpty {
            var lines = timed
            if offset != 0 { lines = timed.map { var l = $0; l.timeMs = max(0, l.timeMs - offset); return l } }
            lines.sort { $0.timeMs < $1.timeMs }
            for i in lines.indices {
                lines[i].endMs = i + 1 < lines.count ? lines[i + 1].timeMs : lines[i].timeMs + 5000
            }
            return ParsedLyrics(lines: lines, synced: true, offsetMs: offset, source: source)
        }
        if !plain.isEmpty { return ParsedLyrics(lines: plain.map { LyricLine(timeMs: -1, text: $0) }, synced: false, offsetMs: 0, source: source) }
        return ParsedLyrics(source: source)
    }

    /// 逐字歌词 <00:12.00>字<00:12.40>词
    static func parseWords(_ body: String) -> (String, [WordTiming]) {
        let ns = body as NSString
        let ms = matches(wordRe, body)
        if ms.isEmpty { return (body, []) }
        var words: [WordTiming] = []
        for i in ms.indices {
            let start = toMs(group(ms[i], 1, ns) ?? "0", group(ms[i], 2, ns) ?? "0", group(ms[i], 3, ns))
            let from = ms[i].range.location + ms[i].range.length
            let to = i + 1 < ms.count ? ms[i + 1].range.location : ns.length
            if to > from {
                let t = ns.substring(with: NSRange(location: from, length: to - from))
                if !t.isEmpty { words.append(WordTiming(startMs: start, text: t)) }
            }
        }
        let stripped = wordRe.stringByReplacingMatches(in: body, options: [], range: NSRange(location: 0, length: ns.length), withTemplate: "")
            .trimmingCharacters(in: .whitespaces)
        return (stripped, words)
    }

    /// 把翻译 LRC 按时间合并到原歌词（允许 350ms 误差）
    static func mergeTranslations(_ base: ParsedLyrics, _ trans: ParsedLyrics) -> ParsedLyrics {
        if base.lines.isEmpty || trans.lines.isEmpty || !trans.synced { return base }
        let tl = trans.lines.filter { $0.timeMs >= 0 }
        var out = base
        out.lines = base.lines.map { ln in
            var l = ln
            if let hit = tl.min(by: { abs($0.timeMs - ln.timeMs) < abs($1.timeMs - ln.timeMs) }),
               abs(hit.timeMs - ln.timeMs) <= 350, hit.text != ln.text, !hit.text.hasPrefix("//") {
                l.translation = hit.text
            }
            return l
        }
        return out
    }

    static func activeIndex(_ lines: [LyricLine], _ positionMs: Int64, _ userOffsetMs: Int64 = 0) -> Int {
        if lines.isEmpty { return -1 }
        let p = positionMs + userOffsetMs
        var lo = 0
        var hi = lines.count - 1
        var ans = -1
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lines[mid].timeMs <= p { ans = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        return ans
    }

    static func isCJK(_ c: Unicode.Scalar) -> Bool { c.value >= 0x4E00 && c.value <= 0x9FFF }

    static func needsChineseTranslation(_ lines: [LyricLine]) -> Bool {
        let text = lines.map { $0.text }.joined()
        var letters = 0
        var cjk = 0
        var kana = 0
        var hangul = 0
        for s in text.unicodeScalars {
            if CharacterSet.letters.contains(s) { letters += 1 }
            if isCJK(s) { cjk += 1 }
            if s.value >= 0x3040 && s.value <= 0x30FF { kana += 1 }
            if s.value >= 0xAC00 && s.value <= 0xD7AF { hangul += 1 }
        }
        if letters == 0 { return false }
        if kana > 0 || hangul > 0 { return true }
        return Double(cjk) / Double(letters) < 0.3
    }

    /// 卡拉OK 进度 0..1
    static func karaokeProgress(_ line: LyricLine, _ pos: Int64, _ nextStart: Int64?) -> Double {
        if !line.words.isEmpty {
            let totalChars = max(1, line.words.reduce(0) { $0 + $1.text.count })
            var done = 0.0
            for k in line.words.indices {
                let w = line.words[k]
                let end = k + 1 < line.words.count ? line.words[k + 1].startMs : (nextStart ?? (w.startMs + 1500))
                if pos >= end { done += Double(w.text.count) }
                else if pos > w.startMs {
                    done += Double(w.text.count) * Double(pos - w.startMs) / Double(max(1, end - w.startMs))
                    break
                } else { break }
            }
            return min(1, max(0, done / Double(totalChars)))
        }
        let end = nextStart ?? (line.timeMs + 4000)
        return min(1, max(0, Double(pos - line.timeMs) / Double(max(1, end - line.timeMs))))
    }
}
