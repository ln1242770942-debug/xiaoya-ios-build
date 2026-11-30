import Foundation

/// 签到成功微信推送 —— 逐行对照 Android `PushSender.kt`。
///
/// SendKey 两种格式：
///   1. `sctp{num}t{xxx}`（Server酱³）→ POST https://{num}.push.ft07.com/send/{key}.send
///   2. `SCT{xxx}`（Turbo 免费版）    → POST https://sctapi.ftqq.com/{key}.send
///   另兼容 PushPlus（32 位 key）     → POST https://www.pushplus.plus/send (JSON)
enum PushSender {

    /// 返回 nil = 成功，否则为用户可读的错误说明
    @discardableResult
    static func send(course: String, detail: String,
                     title: String? = nil) async -> String? {
        let key = Store.shared.pushKey
        guard !key.isEmpty, Store.shared.pushEnabled else { return nil }

        let t = title ?? "签到成功 · \(course)"

        var url: String
        var form: [String: String]
        var useJSON = false

        if key.hasPrefix("sctp") {
            // Server酱³：从 key 里取 num
            guard let num = firstGroup(#"^sctp(\d+)t"#, in: key) else {
                return "推送失败：SendKey 格式错误"
            }
            url = "https://\(num).push.ft07.com/send/\(key).send"
            form = ["title": t, "desp": detail]
        } else if key.hasPrefix("SCT") {
            url = "https://sctapi.ftqq.com/\(key).send"
            form = ["title": t, "desp": detail]
        } else if key.count == 32 {
            url = "https://www.pushplus.plus/send"
            form = ["token": key, "title": t, "content": detail,
                    "template": "txt", "channel": "wechat"]
            useJSON = true
        } else {
            return "推送失败：Key 格式无法识别"
        }

        guard let u = URL(string: url) else { return "推送失败：地址异常" }
        var req = URLRequest(url: u, timeoutInterval: 6)
        req.httpMethod = "POST"
        if useJSON {
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: form)
        } else {
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            let body = form.map { k, v in
                "\(escape(k))=\(escape(v))"
            }.joined(separator: "&")
            req.httpBody = Data(body.utf8)
        }

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            let biz = j["code"] as? Int ?? -1
            if biz == 0 || biz == 200 { return nil }
            if biz == 40001 { return "推送失败：SendKey 无效" }
            if biz == 40002 { return "推送失败：消息内容超限" }
            let err = (j["errmsg"] as? String)
                ?? (j["message"] as? String)
                ?? (j["msg"] as? String)
                ?? (j["data"] as? String)
                ?? "HTTP \(code)"
            return "推送失败：\(err)"
        } catch {
            return "推送失败：\(error.localizedDescription)"
        }
    }

    private static func firstGroup(_ pattern: String, in s: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1 else { return nil }
        return ns.substring(with: m.range(at: 1))
    }

    private static func escape(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }
}

/// 站内公告 —— 对应 Android `NoticeChecker.kt`（服务端下发，按 id 去重）
enum NoticeChecker {
    struct Notice: Identifiable, Equatable {
        var id: String
        var title: String
        var body: String
    }

    private static let endpoint = "http://101.201.53.201/card/notice"

    /// 拉取公告；失败返回 nil（静默，不打扰）
    static func fetch() async -> Notice? {
        guard let u = URL(string: endpoint) else { return nil }
        var req = URLRequest(url: u, timeoutInterval: 6)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            guard let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                return nil
            }
            let id = (j["id"] as? String) ?? String(j["id"] as? Int ?? 0)
            let title = (j["title"] as? String) ?? ""
            let body = (j["body"] as? String) ?? (j["content"] as? String) ?? ""
            if id.isEmpty || (title.isEmpty && body.isEmpty) { return nil }
            return Notice(id: id, title: title, body: body)
        } catch {
            return nil
        }
    }
}
