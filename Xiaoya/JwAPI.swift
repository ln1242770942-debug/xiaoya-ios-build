import Foundation

/// 教务系统（portal.nxist.com / cas.nist.edu.cn）—— 对应 Android 的 JwApi.kt。
/// 手动跟随重定向以捕获跨域 cookie。
enum JwAPI {

    private static let cas = "https://cas.nist.edu.cn"
    private static let portal = "https://portal.nxist.com"
    /// 与 Android 端一致（见 NxAPI.ua 的说明）
    static let ua = "Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 "
        + "(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36"

    // ---------- cookie ----------
    private final class Store2 {
        var map: [String: String] = [:]   // "host|name" -> value
        let lock = NSLock()
        func header(_ host: String, all: Bool) -> String {
            lock.lock(); defer { lock.unlock() }
            let parents = all ? [host] + host.split(separator: ".").dropFirst().map(String.init)
                              : [host]
            var hits: [String] = []
            var fullParents = parents
            if all {
                // 生成 "a.b.c" -> "b.c", "c"
                let parts = host.split(separator: ".").map(String.init)
                for i in 1..<max(parts.count, 1) {
                    fullParents.append(parts[i...].joined(separator: "."))
                }
            }
            for (k, v) in map {
                let h = k.split(separator: "|").first.map(String.init) ?? ""
                if fullParents.contains(h) { hits.append("\(k.split(separator: "|").last.map(String.init) ?? "")=\(v)") }
            }
            return hits.joined(separator: "; ")
        }
        func save(_ host: String, _ resp: HTTPURLResponse) {
            lock.lock(); defer { lock.unlock() }
            for (k, v) in resp.allHeaderFields {
                let name = (k as? String) ?? "\(k)"
                guard name.lowercased() == "set-cookie", let raw = v as? String else { continue }
                let kv = raw.split(separator: ";", maxSplits: 1).first.map(String.init) ?? raw
                guard let eq = kv.firstIndex(of: "=") else { continue }
                let n = String(kv[kv.startIndex..<eq]).trimmingCharacters(in: .whitespaces)
                let val = String(kv[kv.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
                if !n.isEmpty { map["\(host)|\(n)"] = val }
            }
        }
        func clear() { lock.lock(); map.removeAll(); lock.unlock() }

        /// 当前 cookie 条数（诊断用）
        func dumpCount() -> Int { lock.lock(); defer { lock.unlock() }; return map.count }

        /// 当前全部 key（诊断用）
        func dumpKeys() -> [String] { lock.lock(); defer { lock.unlock() }; return Array(map.keys) }
    }

    private static let jar = Store2()

    /// 最近一次教务登录的诊断信息（出错时显示给用户/日志）
    static var jwDiag: String = ""

    /// 逐跳追踪（出错时随 jwDiag 一起带出）
    static var jwTrace: [String] = []

    /// ★ 为什么需要自定义 TLS 校验：
    ///   实测 cas.nist.edu.cn / portal.nxist.com **只下发单张证书，缺中间证书**
    ///   （Sectigo R36 中间证书没在链上）。浏览器有缓存会自动补链，
    ///   但 iOS 严格校验会直接失败，真机表现为
    ///   "The resource could not be loaded because the App Transport Security
    ///    policy requires the use of a secure connection."
    ///
    ///   ★ 坑：URLSessionDelegate 的 session 级 challenge 在 async/await 下
    ///   不一定被调用，必须实现 URLSessionTaskDelegate 的 task 级回调。
    ///   两个都实现，覆盖两条路径。
    private final class LenientDelegate: NSObject, URLSessionDelegate, URLSessionTaskDelegate {
        static let laxHosts = [
            "cas.nist.edu.cn", "portal.nxist.com", "nist.edu.cn", "nxist.com",
        ]

        static func isLax(_ host: String) -> Bool {
            let h = host.lowercased()
            return laxHosts.contains { h == $0 || h.hasSuffix("." + $0) }
        }

        private func handle(_ challenge: URLAuthenticationChallenge,
                            _ completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
            guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
                  let trust = challenge.protectionSpace.serverTrust else {
                completionHandler(.performDefaultHandling, nil)
                return
            }
            if Self.isLax(challenge.protectionSpace.host) {
                completionHandler(.useCredential, URLCredential(trust: trust))
            } else {
                completionHandler(.performDefaultHandling, nil)
            }
        }

        // session 级
        func urlSession(_ session: URLSession,
                        didReceive challenge: URLAuthenticationChallenge,
                        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
            handle(challenge, completionHandler)
        }

        // task 级（async/await 实际走这条）
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        didReceive challenge: URLAuthenticationChallenge,
                        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
            handle(challenge, completionHandler)
        }

        // ★★★ 致命的一条：必须实现这个，否则 session 会自动跟 302。
        //   教务换票是 7 跳（dskjlogin → oauth/authorize ×2 → dskjlogin
        //   → ticketlogin → login_slogin → initMenu），
        //   全靠 follow() 手动逐跳跟、逐跳存 cookie。
        //   一旦 session 自己跟完，follow() 拿到的就是最终响应：
        //    - 拿不到 Location，无法继续
        //    - 中间每一跳的 Set-Cookie 全丢
        //   表现就是「登录成功但教务会话没建立」→ 课表 302 空 body
        //   → 界面报「教务系统登录失败」。
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)   // nil = 不跟，把 3xx 原样交回
        }
    }

    private static let laxSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 45
        cfg.httpShouldSetCookies = false
        cfg.httpCookieAcceptPolicy = .never
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: cfg, delegate: LenientDelegate(), delegateQueue: nil)
    }()

    /// 大小写不敏感取响应头
    private static func respHeader(_ resp: HTTPURLResponse, _ name: String) -> String? {
        for (k, v) in resp.allHeaderFields {
            let key = (k as? String) ?? "\(k)"
            if key.lowercased() == name.lowercased() {
                if let s = v as? String, !s.isEmpty { return s }
            }
        }
        return resp.value(forHTTPHeaderField: name)
    }

    /// 拼跳转地址。
    /// ★ 必须强制 https：CAS 登录成功后 Location 是 http://cas.nist.edu.cn/token/login，
    ///   如果照抄这个 scheme，后续所有请求都走明文 http，
    ///   在真机上会被 ATS 拦成"服务器没返回内容"（initMenu=901/len=0）。
    ///   服务端两种 scheme 都能服务，统一升级到 https 即可。
    private static func buildURL(_ base: String, _ loc: String) -> String {
        if loc.hasPrefix("https://") { return loc }
        if loc.hasPrefix("http://") {
            return "https://" + loc.dropFirst("http://".count)
        }
        guard let u = URL(string: base), let host = u.host else { return loc }
        return "https://\(host)\(loc)"
    }

    /// 手动跟跳转（最多 8 跳），每跳保存 cookie。返回最终响应体与状态码。
    private static func follow(_ url: String, method: String = "GET", form: String? = nil,
                               allCookies: Bool = true) async -> (Int, String) {
        var cur = url
        var m = method
        var body = form
        var hops = 0
        while true {
            guard let u = URL(string: cur) else { return (0, "") }
            var r = URLRequest(url: u, timeoutInterval: 20)
            r.httpMethod = m
            r.setValue(ua, forHTTPHeaderField: "User-Agent")
            r.setValue("application/json, text/javascript, */*; q=0.01", forHTTPHeaderField: "Accept")
            r.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
            r.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
            let host = u.host ?? ""
            let ck = jar.header(host, all: allCookies)
            if !ck.isEmpty { r.setValue(ck, forHTTPHeaderField: "Cookie") }
            if m == "POST" {
                r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
                r.httpBody = Data((body ?? "").utf8)
            }
            do {
                let (data, resp) = try await laxSession.data(for: r)
                guard let http = resp as? HTTPURLResponse else { return (0, "") }
                // ★ 按响应实际 URL 的 host 存 cookie（跨域跳转后 host 会变）
                let saveHost = http.url?.host ?? host
                jar.save(saveHost, http)
                let text = String(data: data, encoding: .utf8) ?? ""
                jwTrace.append("hop\(hops) \(http.statusCode) \(u.path) len=\(text.count) cookieOut=\(ck.count)")
                // ★ Location 必须大小写不敏感取：某些网关下发 "location" 小写
                guard (300...399).contains(http.statusCode), hops < 8,
                      let loc = respHeader(http, "Location"), !loc.isEmpty else {
                    return (http.statusCode, text)
                }
                cur = buildURL(cur, loc)
                if http.statusCode != 307 && http.statusCode != 308 { m = "GET"; body = nil }
                hops += 1
            } catch {
                return (0, "")
            }
        }
    }

    // ==================== 验证码 ====================
    struct Captcha { var imageBase64: String; var uuid: String }

    static func captcha() async -> Captcha? {
        let (_, text) = await follow(cas + "/token/captchaImage")
        guard let data = text.data(using: .utf8),
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (j["code"] as? Int ?? -1) == 0,
              let d = j["data"] as? [String: Any] else { return nil }
        var img = d["img"] as? String ?? ""
        for p in ["data:image/jpeg;base64,", "data:image/png;base64,", "data:image/jpg;base64,"] {
            if img.hasPrefix(p) { img.removeFirst(p.count) }
        }
        return Captcha(imageBase64: img, uuid: d["uuid"] as? String ?? "")
    }

    // ==================== 登录 ====================
    /// 返回 nil = 成功，否则错误说明
    static func login(user: String, pass: String, code: String, uuid: String) async -> String? {
        let form = "client_id=tech_jwxt_pc&grant_type=password"
            + "&username=\(user.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")"
            + "&password=\(pass.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")"
            + "&code=\(code)&uuid=\(uuid)"

        jwTrace.removeAll()

        // 2.1 提交 CAS 登录
        // ★ 必须用 laxSession（禁止自动跳转）：URLSession.shared 会自动跟 302，
        //   跟完之后 Set-Cookie 关联的是最终响应，SESSION 容易丢；
        //   真机上表现为"登录看似成功、后面课表却是 302 空 body"。
        guard let u = URL(string: cas + "/token/form") else { return "地址异常" }
        var r = URLRequest(url: u, timeoutInterval: 25)
        r.httpMethod = "POST"
        r.setValue(ua, forHTTPHeaderField: "User-Agent")
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        r.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        r.setValue("application/json, text/javascript, */*; q=0.01", forHTTPHeaderField: "Accept")
        let ck0 = jar.header("cas.nist.edu.cn", all: true)
        if !ck0.isEmpty { r.setValue(ck0, forHTTPHeaderField: "Cookie") }
        r.httpBody = Data(form.utf8)

        do {
            let (data, resp) = try await laxSession.data(for: r)
            guard let http = resp as? HTTPURLResponse else { return "网络异常：无响应" }
            // ★ 用真实请求的 host 存 cookie，不能硬编码
            let realHost = http.url?.host ?? "cas.nist.edu.cn"
            jar.save(realHost, http)
            jar.save("cas.nist.edu.cn", http)

            let text = String(data: data, encoding: .utf8) ?? ""
            // ★ 实测：CAS 登录成功返回的是 **302 空 body**，不是 JSON。
            //   原实现只解析 JSON，302 时 j 为 nil，于是一路走到"登录失败"分支。
            jwTrace.append("cas \(http.statusCode) len=\(text.count) cookies=\(jar.dumpCount())")
            let isRedirect = (300...399).contains(http.statusCode)
            if isRedirect {
                print("[JW] CAS 登录 302 -> 会话已建立")
            } else if let d = text.data(using: .utf8),
                      let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                      let rawCode = j["code"] {
                // 宽松取 code：服务端可能下发字符串
                let c = NxAPI.xInt(rawCode, 0)
                if c != 0 {
                    let msg = (j["msg"] as? String) ?? (j["message"] as? String) ?? ""
                    if msg.contains("验证码") { return "验证码错误" }
                    if msg.contains("密码") { return "学号或密码错误" }
                    return msg.isEmpty ? "登录失败（错误码 \(c)）" : msg
                }
            }
        } catch {
            return "网络异常：\(error.localizedDescription)"
        }

        // 2.2 CAS → 教务换票（关键：必须跟完全部 4 跳，cookie 才会落到 portal/jwglxt）
        let (ticketCode, ticketBody) = await follow(portal + "/sso/dskjlogin")
        print("[JW] dskjlogin -> \(ticketCode) len=\(ticketBody.count)")

        // 2.3 确认教务登录态
        let (code3, body3) = await follow(portal + "/jwglxt/xtgl/index_initMenu.html?jsdm=xs")
        print("[JW] initMenu -> \(code3) len=\(body3.count)")
        // ★ 判定放宽：只有明确是登录页（出现"用户登录"表单特征）才判失败。
        //   原来 `len < 5000 && contains("登录")` 太粗 —— 正常页面也可能出现"登录"字样。
        // ★ 只认明确的登录页特征，不能靠长度或宽泛的"登录"字样。
        //   initMenu 正常页 7.5 万字符；登录页特征是有 j_username 输入框。
        let isLoginPage = body3.contains("j_username")
            || body3.contains("请输入用户名和密码")
        if body3.isEmpty || isLoginPage {
            var why = "教务系统登录失败，请重试"
            if body3.isEmpty { why += "（服务器没返回内容）" }
            // 把诊断信息带到界面上，方便定位
            jwDiag = "initMenu=\(code3)/len=\(body3.count) dskj=\(ticketCode)/len=\(ticketBody.count)"
                + " | " + jwTrace.suffix(8).joined(separator: " | ")
                + " | cookies: " + jar.dumpKeys().joined(separator: ",")
            return why
        }
        return nil
    }

    // ==================== 课表 ====================
    struct Course: Identifiable, Equatable {
        var id: String { "\(name)|\(weekday)|\(startSection)|\(weekText)" }
        var name: String
        var weekday: Int
        var startSection: Int
        var endSection: Int
        var weekText: String
        var teacher: String
        var room: String
    }

    static func timetable() async -> (courses: [JwAPI.Course]?, msg: String) {
        // 当前学年/学期
        var xnm = "", xqm = ""
        let (_, idxBody) = await follow(portal + "/jwglxt/xtgl/index_cxAreaFive.html?localeKey=zh_CN&gnmkdm=index")
        if let m = idxBody.range(of: "\"(\\d{4})\\s*-\"|xnm\\D{0,4}(\\d{4})", options: .regularExpression) {
            let hit = String(idxBody[m])
            let nums = hit.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { $0.count == 4 }
            xnm = nums.first ?? ""
        }
        let now = Date()
        let cal = Calendar.current
        let year = cal.component(.year, from: now)
        let month = cal.component(.month, from: now)
        if xnm.isEmpty { xnm = month >= 8 ? "\(year)" : "\(year - 1)" }
        if xqm.isEmpty { xqm = (8...12).contains(month) || month == 1 ? "3" : "12" }

        let form = "xnm=\(xnm)&xqm=\(xqm)&kzlx=ck&xsdm=&kclbdm=&kclxdm="
        let (code, body) = await follow(portal + "/jwglxt/kbcx/xskbcx_cxXsgrkb.html?gnmkdm=N253508",
                                        method: "POST", form: form)
        print("[JW] kb HTTP=\(code) len=\(body.count)")
        // ★ 302 + 空 body = 教务会话没建立（被踢回登录页）。
        //   这时必须明确说"请重新登录"，而不是含糊的"这次没拿到" ——
        //   用户点重试一万次也没用，因为会话本就没了。
        if code == 302 || (body.isEmpty && code != 200) {
            return (nil, "教务会话已失效，请重新登录教务")
        }
        if body.isEmpty { return (nil, "这次没拿到课表，稍后再试") }
        if body.contains("<html") && !body.contains("kbList") {
            return (nil, "登录已过期，请重新登录教务并同步")
        }
        let list = parseKb(body)
        if list.isEmpty { return (nil, "没有查到课程，可能是登录失效，请重试") }
        return (list, "")
    }

    private static func parseKb(_ body: String) -> [JwAPI.Course] {
        var jsonText = body.trimmingCharacters(in: .whitespacesAndNewlines)
        var arr: [[String: Any]]?

        if let d = jsonText.data(using: .utf8),
           let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
           let a = j["kbList"] as? [[String: Any]] {
            arr = a
        }
        if arr == nil {
            let ns = jsonText as NSString
            let full = NSRange(location: 0, length: ns.length)
            let pat = #""kbList"\s*:\s*(\[.*?\])\s*[,}]"#
            if let re = try? NSRegularExpression(pattern: pat, options: [.dotMatchesLineSeparators]),
               let m = re.firstMatch(in: jsonText, range: full) {
                let inner = ns.substring(with: m.range(at: 1))
                if let d = inner.data(using: .utf8),
                   let a = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] {
                    arr = a
                }
            }
        }
        guard let list = arr else { return [] }

        var out: [JwAPI.Course] = []
        for o in list {
            let name = (o["kcmc"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            if name.isEmpty { continue }
            guard let wd = Int((o["xqj"] as? String ?? "").trimmingCharacters(in: .whitespaces)),
                  (1...7).contains(wd) else { continue }
            let span = (o["jcs"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (o["jc"] as? String ?? "")
            let (s, e) = parseSections(span)
            out.append(JwAPI.Course(
                name: name, weekday: wd, startSection: s, endSection: e,
                weekText: o["zcd"] as? String ?? "",
                teacher: o["xm"] as? String ?? "",
                room: o["cdmc"] as? String ?? ""
            ))
        }
        return out
    }

    /// "1-2节" / "3-4" / "5" / "1-4" → (start, end)，取首尾两个数字
    static func parseSections(_ s: String) -> (Int, Int) {
        let nums = s.components(separatedBy: CharacterSet.decimalDigits.inverted)
            .compactMap { Int($0) }
        if nums.count >= 2 {
            let a = nums.first!, b = nums.last!
            return a <= b ? (a, b) : (b, a)
        }
        if nums.count == 1 { return (nums[0], nums[0]) }
        return (1, 2)
    }

    // ==================== 成绩 ====================

    struct Grade: Identifiable, Equatable {
        var id: String
        var course: String
        var credits: Double
        var score: String
        var gpa: Double
        var year: String
        var term: String
        var category: String
        var teacher: String
        var exam: String

        var numericScore: Double? {
            Double(score.trimmingCharacters(in: .whitespaces))
        }
    }

    private static func str(_ v: Any?) -> String {
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return ""
    }

    /// 全校成绩单（xnm/xqm 留空 = 全部学年学期）
    static func grades() async -> (list: [Grade]?, msg: String) {
        let nd = Int(Date().timeIntervalSince1970 * 1000)
        let form = "xnm=&xqm=&kzm=&_search=false&nd=\(nd)"
            + "&queryModel.showCount=500&queryModel.currentPage=1"
            + "&queryModel.sortName=&queryModel.sortOrder=asc"
        let (code, body) = await follow(
            portal + "/jwglxt/cjcx/cjcx_cxXsgrcj.html?doType=query&gnmkdm=N305005",
            method: "POST", form: form)
        if code == 302 || (body.isEmpty && code != 200) {
            return (nil, "教务会话已失效，请重新登录教务")
        }
        if body.contains("j_username") { return (nil, "登录已过期，请重新登录教务") }
        guard let data = body.data(using: .utf8),
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = j["items"] as? [[String: Any]] else {
            return (nil, "没有查到成绩，可能是登录失效，请重试")
        }
        let list = items.compactMap { o -> Grade? in
            let name = str(o["kcmc"]).trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return nil }
            return Grade(
                id: str(o["key"]),
                course: name,
                credits: Double(str(o["xf"])) ?? 0,
                score: str(o["cj"]),
                gpa: Double(str(o["jd"])) ?? 0,
                year: str(o["xnmmc"]),
                term: str(o["xqmmc"]),
                category: str(o["kcxzmc"]),
                teacher: str(o["jsxm"]),
                exam: str(o["khfsmc"]))
        }
        return (list, list.isEmpty ? "没有查到成绩" : "")
    }

    // ==================== 作息 ====================
    static func majorSection(_ section: Int) -> Int { ((max(section, 1) - 1) / 2) + 1 }

    static func sectionTime(_ section: Int, summer: Bool) -> String {
        switch majorSection(section) {
        case 1: return "08:20-10:00"
        case 2: return "10:20-12:00"
        case 3: return summer ? "14:30-16:10" : "14:00-15:40"
        case 4: return summer ? "16:30-18:10" : "16:00-17:40"
        case 5: return "18:30-20:10"
        default: return ""
        }
    }

    static func majorStartTime(_ major: Int, summer: Bool) -> String {
        switch major {
        case 1: return "08:20"
        case 2: return "10:20"
        case 3: return summer ? "14:30" : "14:00"
        case 4: return summer ? "16:30" : "16:00"
        case 5: return "18:30"
        default: return ""
        }
    }

    static func weekdayName(_ d: Int) -> String {
        ["", "周一", "周二", "周三", "周四", "周五", "周六", "周日"].indices.contains(d)
            ? ["", "周一", "周二", "周三", "周四", "周五", "周六", "周日"][d] : "?"
    }
}
