import Foundation

struct HttpResponse {
    var status: Int
    var data: Data
    var headers: [String: String]
    var finalURL: String

    var text: String {
        if let s = String(data: data, encoding: .utf8) { return s }
        // 部分国内接口返回 GBK
        let gbk = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        if let s = String(data: data, encoding: String.Encoding(rawValue: gbk)) { return s }
        return String(decoding: data, as: UTF8.self)
    }

    func header(_ name: String) -> String? {
        for (k, v) in headers where k.lowercased() == name.lowercased() { return v }
        return nil
    }
}

/// 同步 HTTP 客户端（在后台线程调用）。与安卓 Http.kt 行为一致：失败返回 nil。
enum Http {
    static let ua = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"

    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 12
        c.timeoutIntervalForResource = 60
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpShouldSetCookies = true
        return URLSession(configuration: c)
    }()

    static func enc(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-_.~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    static func formEncode(_ form: [String: String]) -> String {
        form.map { enc($0.key) + "=" + enc($0.value) }.joined(separator: "&")
    }

    /// 执行请求，返回 (响应, 状态码)。网络错误返回 nil。
    static func perform(_ url: String, method: String = "GET", headers: [String: String] = [:],
                        body: Data? = nil, timeoutSec: Double = 8) -> HttpResponse? {
        guard let u = URL(string: url) else { return nil }
        var req = URLRequest(url: u)
        req.httpMethod = method
        req.timeoutInterval = timeoutSec
        req.setValue(ua, forHTTPHeaderField: "User-Agent")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        req.httpBody = body
        let sem = DispatchSemaphore(value: 0)
        var result: HttpResponse? = nil
        let task = session.dataTask(with: req) { data, resp, _ in
            if let http = resp as? HTTPURLResponse {
                var hs: [String: String] = [:]
                for (k, v) in http.allHeaderFields {
                    if let ks = k as? String { hs[ks] = "\(v)" }
                }
                result = HttpResponse(status: http.statusCode, data: data ?? Data(), headers: hs,
                                      finalURL: http.url?.absoluteString ?? url)
            }
            sem.signal()
        }
        task.resume()
        _ = sem.wait(timeout: .now() + timeoutSec + 20)
        return result
    }

    static func getResponse(_ url: String, headers: [String: String] = [:], timeoutSec: Double = 8) -> HttpResponse? {
        perform(url, headers: headers, timeoutSec: timeoutSec)
    }

    static func get(_ url: String, headers: [String: String] = [:], timeoutSec: Double = 8) -> String? {
        guard let r = perform(url, headers: headers, timeoutSec: timeoutSec), (200..<300).contains(r.status) else { return nil }
        return r.text
    }

    static func getData(_ url: String, headers: [String: String] = [:], timeoutSec: Double = 15) -> Data? {
        guard let r = perform(url, headers: headers, timeoutSec: timeoutSec), (200..<300).contains(r.status) else { return nil }
        return r.data
    }

    static func postForm(_ url: String, _ form: [String: String], headers: [String: String] = [:], timeoutSec: Double = 8) -> String? {
        var h = headers
        h["Content-Type"] = "application/x-www-form-urlencoded"
        guard let r = perform(url, method: "POST", headers: h, body: formEncode(form).data(using: .utf8), timeoutSec: timeoutSec),
              (200..<300).contains(r.status) else { return nil }
        return r.text
    }

    static func postJson(_ url: String, _ json: String, headers: [String: String] = [:], timeoutSec: Double = 8) -> String? {
        var h = headers
        h["Content-Type"] = "application/json; charset=utf-8"
        guard let r = perform(url, method: "POST", headers: h, body: json.data(using: .utf8), timeoutSec: timeoutSec),
              (200..<300).contains(r.status) else { return nil }
        return r.text
    }

    static func json(_ s: String?) -> JSON? {
        guard let s = s else { return nil }
        let j = JSON.parse(s.trimmingCharacters(in: .whitespacesAndNewlines))
        return j.dict != nil ? j : nil
    }

    static func jsonArray(_ s: String?) -> JSON? {
        guard let s = s else { return nil }
        let j = JSON.parse(s.trimmingCharacters(in: .whitespacesAndNewlines))
        return j.array != nil ? j : nil
    }

    static func https(_ u: String) -> String {
        if u.hasPrefix("//") { return "https:" + u }
        if u.hasPrefix("http://") { return "https://" + u.dropFirst(7) }
        return u
    }
}
