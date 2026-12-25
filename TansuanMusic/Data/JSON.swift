import Foundation

/// 轻量 JSON 访问封装（对应安卓 org.json 的 optXxx 语义）
struct JSON {
    let raw: Any?

    init(_ raw: Any?) { self.raw = raw }

    static func parse(_ data: Data?) -> JSON {
        guard let data = data, !data.isEmpty else { return JSON(nil) }
        if let o = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) { return JSON(o) }
        return JSON(nil)
    }

    static func parse(_ text: String?) -> JSON {
        guard let text = text else { return JSON(nil) }
        return parse(text.data(using: .utf8))
    }

    var exists: Bool { raw != nil && !(raw is NSNull) }
    var dict: [String: Any]? { raw as? [String: Any] }
    var array: [Any]? { raw as? [Any] }

    subscript(key: String) -> JSON { JSON(dict?[key]) }
    subscript(index: Int) -> JSON {
        guard let a = array, index >= 0, index < a.count else { return JSON(nil) }
        return JSON(a[index])
    }

    var count: Int { array?.count ?? 0 }
    var items: [JSON] { (array ?? []).map { JSON($0) } }
    var keys: [String] { dict.map { Array($0.keys) } ?? [] }

    var isNull: Bool { raw == nil || raw is NSNull }

    var string: String {
        guard let r = raw, !(r is NSNull) else { return "" }
        if let s = r as? String { return s }
        if let n = r as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue ? "true" : "false" }
            let d = n.doubleValue
            if d == d.rounded() && abs(d) < 9.0e15 { return String(n.int64Value) }
            return String(d)
        }
        return ""
    }

    var int: Int { Int(int64) }

    var int64: Int64 {
        guard let r = raw, !(r is NSNull) else { return 0 }
        if let n = r as? NSNumber { return n.int64Value }
        if let s = r as? String { return Int64(s) ?? Int64(Double(s) ?? 0) }
        return 0
    }

    func int64(_ def: Int64) -> Int64 {
        guard let r = raw, !(r is NSNull) else { return def }
        if let n = r as? NSNumber { return n.int64Value }
        if let s = r as? String, let v = Int64(s) { return v }
        return def
    }

    var double: Double {
        guard let r = raw, !(r is NSNull) else { return 0 }
        if let n = r as? NSNumber { return n.doubleValue }
        if let s = r as? String { return Double(s) ?? 0 }
        return 0
    }

    func double(_ def: Double) -> Double {
        guard let r = raw, !(r is NSNull) else { return def }
        if let n = r as? NSNumber { return n.doubleValue }
        if let s = r as? String, let v = Double(s) { return v }
        return def
    }

    var bool: Bool {
        guard let r = raw, !(r is NSNull) else { return false }
        if let n = r as? NSNumber { return n.boolValue }
        if let s = r as? String { return s == "true" || s == "1" }
        return false
    }

    static func stringify(_ obj: Any) -> String {
        guard JSONSerialization.isValidJSONObject(obj),
              let d = try? JSONSerialization.data(withJSONObject: obj, options: []) else { return "{}" }
        return String(data: d, encoding: .utf8) ?? "{}"
    }
}

extension String {
    func ifEmpty(_ other: @autoclosure () -> String) -> String { isEmpty ? other() : self }

    var strippedTags: String {
        replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func removingPrefix(_ p: String) -> String { hasPrefix(p) ? String(dropFirst(p.count)) : self }

    /// 取第一个分隔符之前
    func before(_ sep: String) -> String {
        guard let r = range(of: sep) else { return self }
        return String(self[..<r.lowerBound])
    }
}
