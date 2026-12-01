import Foundation

/// 星火慕课（nxist.ai-augmented.com）客户端 —— 对应 Android 的 NxApi.kt。
/// 登录链路是四步换票，不能简化。
enum NxAPI {

    static let hostInfra = "https://infra.ai-augmented.com"
    static let hostApp = "https://nxist.ai-augmented.com"
    private static let biz = hostApp + "/api/jx-iresource"
    private static let auth = hostInfra + "/api/auth"

    static let schoolId = "593536f4-d54a-450e-916e-850b704bdcd2"
    static let schoolName = "宁夏理工学院"
    static let schoolCode = "12544"
    static let clientId = "xy_client_nxnu"
    static let redirectUri = hostApp + "/api/jw-starcmooc/user/authorCallback"
    private static let state = "t4mqky"

    // ★ 与 Android 端**完全一致**的 UA。
    //   不要改成 iPhone UA：服务端按 UA 做设备画像，
    //   Android 那套已经跑了几个月没被拦，换 UA 等于换了一个新设备指纹，
    //   反而可能触发风控。iOS 用户看不到 UA，不影响体验。
    static let ua = "Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 "
        + "(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36"

    // ---------------- cookie 罐 ----------------
    private final class Jar {
        private var box: [String: [String: String]] = [:]
        private let lock = NSLock()

        func header(for url: String) -> String {
            guard let host = URL(string: url)?.host else { return "" }
            lock.lock(); defer { lock.unlock() }
            guard let m = box[host], !m.isEmpty else { return "" }
            return m.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
        }

        func store(_ url: String, _ resp: HTTPURLResponse) {
            guard let host = URL(string: url)?.host else { return }
            let fields = resp.allHeaderFields
            var raws: [String] = []
            for (k, v) in fields {
                let name = (k as? String) ?? "\(k)"
                if name.lowercased() == "set-cookie", let sv = v as? String { raws.append(sv) }
            }
            lock.lock(); defer { lock.unlock() }
            var m = box[host] ?? [:]
            for raw in raws {
                let kv = raw.split(separator: ";", maxSplits: 1).first.map(String.init) ?? raw
                guard let eq = kv.firstIndex(of: "=") else { continue }
                let n = String(kv[kv.startIndex..<eq]).trimmingCharacters(in: .whitespaces)
                let val = String(kv[kv.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
                if !n.isEmpty { m[n] = val }
            }
            box[host] = m
        }

        func clear() {
            lock.lock(); box.removeAll(); lock.unlock()
        }

        func all(for host: String) -> [String: String] {
            lock.lock(); defer { lock.unlock() }
            return box[host] ?? [:]
        }

        func anyToken(_ name: String) -> String {
            lock.lock(); defer { lock.unlock() }
            for (_, m) in box { if let v = m[name], !v.isEmpty { return v } }
            return ""
        }
    }

    private static let jar = Jar()

    /// ★ 必须在换票链路上关掉自动跳转。
    ///   URLSession.shared 会自动跟 302，跟完之后我们拿到的是**最终响应**，
    ///   上面没有 Location 头 —— 于是第 4 步永远读不到授权 code，
    ///   真机上就表现为「授权没跳转成功，请重试」。
    ///   Android 端用 OkHttp followRedirects=false，所以那边没这个问题。
    private static let noRedirect: URLSession = {
        let cfg = URLSessionConfiguration.default
        // 与 Android 一致：connectTimeout 6s / readTimeout 8s。
        // 一轮扫描是串行的，超时太长会让整轮拖过二维码 30 秒有效期。
        cfg.timeoutIntervalForRequest = 8
        cfg.timeoutIntervalForResource = 14
        let d = NoRedirectDelegate()
        return URLSession(configuration: cfg, delegate: d, delegateQueue: nil)
    }()

    private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            // 返回 nil = 不跟跳转，把 3xx 原样交回
            completionHandler(nil)
        }
    }


    // ---------------- 底层 ----------------
    private static func request(_ url: String, method: String = "GET",
                                json: [String: Any]? = nil, token: String? = nil,
                                origin: String = hostApp) -> URLRequest? {
        guard let u = URL(string: url) else { return nil }
        var r = URLRequest(url: u, timeoutInterval: 8)
        r.httpMethod = method
        r.setValue(ua, forHTTPHeaderField: "User-Agent")
        r.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        r.setValue("zh-CN", forHTTPHeaderField: "X-Language")
        r.setValue(origin, forHTTPHeaderField: "Origin")
        r.setValue(hostApp + "/app/jx-web/mycourse", forHTTPHeaderField: "Referer")
        let ck = jar.header(for: url)
        if !ck.isEmpty { r.setValue(ck, forHTTPHeaderField: "Cookie") }
        if let t = token, !t.isEmpty { r.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization") }
        if let j = json {
            r.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            r.httpBody = try? JSONSerialization.data(withJSONObject: j)
        }
        return r
    }

    /// 大小写不敏感地取响应头（Location 用）
    private static func headerValue(_ resp: HTTPURLResponse?, _ name: String) -> String? {
        guard let resp else { return nil }
        for (k, v) in resp.allHeaderFields {
            let key = (k as? String) ?? "\(k)"
            if key.lowercased() == name.lowercased() {
                if let s = v as? String, !s.isEmpty { return s }
            }
        }
        return resp.value(forHTTPHeaderField: name)
    }

    /// 一步请求：返回 (状态码, body)，顺手吃掉 Set-Cookie
    @discardableResult
    private static func step(_ url: String, method: String = "GET",
                             json: [String: Any]? = nil,
                             token: String? = nil,
                             origin: String = hostInfra,
                             noFollow: Bool = false) async -> (Int, [String: Any], HTTPURLResponse?) {
        guard let req = request(url, method: method, json: json, token: token, origin: origin)
        else { return (0, [:], nil) }
        do {
            let session = noFollow ? noRedirect : URLSession.shared
            let (data, resp) = try await session.data(for: req)
            let http = resp as? HTTPURLResponse
            if let h = http { jar.store(url, h) }
            let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            return (http?.statusCode ?? 0, obj, http)
        } catch {
            return (0, [:], nil)
        }
    }

    /// 业务请求（带 token，401 自动静默重登一次）
    private static func authedGet(_ url: String) async -> [String: Any] {
        var (code, obj, _) = await step(url, token: Store.shared.accessToken, origin: hostApp)
        let needRefresh = code == 401
            || (obj["message"] as? String ?? "").contains("未登录")
        if needRefresh {
            if await refreshToken() {
                (code, obj, _) = await step(url, token: Store.shared.accessToken, origin: hostApp)
            }
            if code == 401 {
                await MainActor.run {
                    Store.shared.sessionExpired = true
                    SessionBus.shared.fire("登录已过期")
                }
            }
        }
        return obj
    }

    private static func bizGet(_ path: String) async -> [String: Any] {
        await authedGet(biz + path)
    }

    /// jx-stat 服务的读接口（作业/任务统计）
    private static func statGet(_ path: String) async -> [String: Any] {
        await authedGet(hostApp + "/api/jx-stat" + path)
    }

    /// ★ 签到类请求只发一次，绝不能因为"返回体为空"就重发。
    ///   原实现里有一段"obj.isEmpty 就重发"的兜底 —— 那是为了救 GET 的空响应，
    ///   套到 POST 签到上等于**同一笔签到提交两次**：
    ///   第二次会被服务端当成重复提交拒绝（"已签到"/风控），而且这条特征很扎眼。
    ///   Android 端 signByCode / oneClick 都是单发，这里必须一致。
    private static func bizPost(_ path: String, _ body: [String: Any]) async -> [String: Any] {
        let url = biz + path
        let (_, obj, _) = await step(url, method: "POST", json: body,
                                     token: Store.shared.accessToken, origin: hostApp)
        return obj
    }

    /// ★ 宽松取整数：服务端可能下发 Int、Double 或字符串 "1"。
    ///   直接 `as? Int` 遇到字符串会返回 nil → 落到默认值，
    ///   而 sign_in_type 的默认值 1 = 二维码：若真实是 2（一键）就会**签错类型**。
    ///   Android 的 optInt 本来就是宽松的，这里必须对齐。
    static func xInt(_ v: Any?, _ def: Int = 0) -> Int {
        if let i = v as? Int { return i }
        if let d = v as? Double { return Int(d) }
        if let n = v as? NSNumber { return n.intValue }
        if let s = v as? String, let i = Int(s.trimmingCharacters(in: .whitespaces)) { return i }
        return def
    }

    static func xBool(_ v: Any?, _ def: Bool = false) -> Bool {
        if let b = v as? Bool { return b }
        if let i = v as? Int { return i != 0 }
        if let n = v as? NSNumber { return n.boolValue }
        if let s = v as? String {
            return s == "1" || s.lowercased() == "true"
        }
        return def
    }

    /// ★ 宽松取 Int64：实测服务端把时间戳下发成**字符串**
    ///   （register/student 返回 end_time = "1789042377070"）。
    ///   只写 `as? NSNumber` 会拿到 0，导致按 createdAt 排序时全部相等，
    ///   多笔签到并存时可能挑错那笔。
    static func xInt64(_ v: Any?, _ def: Int64 = 0) -> Int64 {
        if let i = v as? Int64 { return i }
        if let i = v as? Int { return Int64(i) }
        if let d = v as? Double { return Int64(d) }
        if let n = v as? NSNumber { return n.int64Value }
        if let s = v as? String {
            let t = s.trimmingCharacters(in: .whitespaces)
            if let i = Int64(t) { return i }
            if let d = Double(t) { return Int64(d) }
        }
        return def
    }

    static func xStr(_ v: Any?, _ def: String = "") -> String {
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return def
    }

    static func ok(_ j: [String: Any]) -> Bool {
        xBool(j["success"]) || xInt(j["code"], -1) == 0
    }

    // ==================== 登录 ====================
    static func login(account: String, password: String) async -> Result<String, Error> {
        jar.clear()

        // 1. 校验密码
        let body: [String: Any] = [
            "account": account, "password": password,
            "schoolId": schoolId, "clientId": clientId, "state": state,
            "redirectUri": redirectUri, "weekNoLoginStatus": false,
        ]
        let (c1, j1, _) = await step(auth + "/login/loginByMobileOrAccount", method: "POST", json: body)
        let valid = xBool((j1["data"] as? [String: Any])?["valid"])
        let code1 = xInt(j1["code"], -1)
        if !valid && !(j1["success"] as? Bool ?? false) && code1 != 200 {
            let msg = j1["message"] as? String ?? ""
            let text: String
            if msg.contains("密码") || code1 == 10001 { text = "密码错误" }
            else if !msg.isEmpty { text = msg }
            else { text = "服务器开了小差（错误码 \(c1)），请稍后重试" }
            return .failure(NxError(text))
        }

        // 2. 拿账号 uuid
        let (_, j2, _) = await step(auth + "/login/listAccounts?isVerifyAccount=true")
        guard let accounts = (j2["data"] as? [String: Any])?["accounts"] as? [[String: Any]],
              let first = accounts.first,
              let aid = first["id"] as? String, !aid.isEmpty else {
            return .failure(NxError("该账号未绑定学校，请先在网页端登录一次"))
        }

        // 3. 选择账号建立会话
        await step(auth + "/login/bySelectAccount", method: "POST", json: ["xyAccountId": aid])

        // 4. 换授权码（手动读 302 Location）
        let q = "response_type=code&state=\(state)&client_id=\(clientId)"
            + "&redirect_uri=\(redirectUri.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")"
            + "&school=\(schoolCode)"
        let (_, _, http4) = await step(auth + "/oauth/onAccountAuthRedirect?" + q, noFollow: true)
        // ★ 不能只用 value(forHTTPHeaderField:)，它对头名大小写敏感，
        //   某些情况下后端下发 "location" 小写就会取不到 → 误报"没跳转成功"。
        let loc = headerValue(http4, "Location") ?? ""
        guard !loc.isEmpty else {
            return .failure(NxError("授权没跳转成功，请重试"))
        }

        // 5. 访问 callback 收 token（callback 本身会 302 到前端页面，但 Set-Cookie 在第一个响应上）
        await step(loc, noFollow: true)

        var at = jar.all(for: "nxist.ai-augmented.com")["NS-prd-access-token"] ?? ""
        var rt = jar.all(for: "nxist.ai-augmented.com")["NS-prd-refresh-token"] ?? ""
        if at.isEmpty { at = jar.anyToken("NS-prd-access-token") }
        if rt.isEmpty { rt = jar.anyToken("NS-prd-refresh-token") }

        guard !at.isEmpty else {
            return .failure(NxError("登录流程完成但没拿到凭证，请重试"))
        }
        await MainActor.run {
            Store.shared.accessToken = at
            if !rt.isEmpty { Store.shared.refreshToken = rt }
            Store.shared.sessionExpired = false
        }
        if await checkToken() { return .success(at) }
        return .failure(NxError("拿到凭证但无法访问课程，请重试"))
    }

    static func checkToken() async -> Bool {
        let j = await bizGet("/group/student/groups?time_flag=1")
        return ok(j)
    }

    // ==================== token 续期 ====================
    //
    // ★ 实测结论（2026-11-18，用真实账号打生产接口）：
    //   /api/jx-auth/oauth2/token 用 grant_type=refresh_token 一律 401，
    //   form / JSON / 换域名 / 带 cookie 四种姿势全部失败。
    //   前端 bundle 里的真实续期走的是 SSO 层的 /user/refreshToken，
    //   但那条路需要前端专属 cookie（access-token / refresh-token），
    //   App 拿到的 NS-prd-refresh-token 在它面前无效（实测 404）。
    //
    //   所以：**不靠续期，靠静默重登**。
    //   本机钥匙串里存着密码时，401 后直接重新走一遍四步换票，
    //   用户完全无感（对应 Android 的 autoRelogin 思路，但更可靠）。
    //   只有没存密码时才真的需要用户手动登录。

    private static var lastRefreshAt: Int64 = 0

    /// 静默重新登录：用钥匙串里的账号密码重走四步换票。
    /// 返回 true = 已经拿到新 token，调用方可以重试原请求。
    static func refreshToken() async -> Bool {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        // 30 秒内不重复尝试，避免一轮扫描里几百次重登
        if now - lastRefreshAt < 30_000 { return false }

        let acc = Store.shared.savedAccount
        let pwd = Store.shared.savedPassword
        guard !acc.isEmpty, !pwd.isEmpty else { return false }

        lastRefreshAt = now
        let r = await login(account: acc, password: pwd)
        if case .success = r { return true }
        return false
    }

    // ==================== 课程 ====================
    struct Course: Identifiable, Equatable {
        var id: String { groupId }
        var groupId: String
        var name: String
        var teacher: String = ""
        var term: String = ""
    }

    static func courses() async -> [Course] {
        let j = await bizGet("/group/student/groups?time_flag=1")
        guard let arr = j["data"] as? [[String: Any]] else { return [] }
        var out: [Course] = []
        for o in arr {
            guard let gid = o["id"] as? String, !gid.isEmpty else { continue }
            let name = (o["site_name"] as? String) ?? (o["name"] as? String) ?? "未命名课程"
            out.append(Course(groupId: gid, name: name,
                              teacher: o["teacher_names"] as? String ?? "",
                              term: o["term_name"] as? String ?? ""))
        }
        return out
    }

    // ==================== 签到实例 ====================
    struct Register: Identifiable, Equatable {
        var id: String
        var courseId: String
        var status: Int
        var signInType: Int   // 1=二维码 2=一键 3=定位
        var code: String
        var allowCode: Int
        var createdAt: Int64

        var running: Bool { status == 1 }
    }

    struct OpenCourse {
        var courseId: String
        var signingRegister: [Register]
    }

    private static func parseRegister(_ o: [String: Any], fallbackCourseId: String,
                                      defaultStatus: Int) -> Register? {
        guard let rid = o["id"] as? String, !rid.isEmpty else { return nil }
        return Register(
            id: rid,
            courseId: o["course_id"] as? String ?? fallbackCourseId,
            status: xInt(o["status"], defaultStatus),
            signInType: xInt(o["sign_in_type"], 1),
            code: o["code"] as? String ?? "",
            allowCode: xInt(o["is_allow_code"], 0),
            createdAt: xInt64(o["created_at"])
        )
    }

    static func openCourse(groupId: String) async -> OpenCourse? {
        let j = await bizGet("/course/getOpenCourse?group_id=\(groupId)")
        guard let d = j["data"] as? [String: Any] else { return nil }
        let cid = d["id"] as? String ?? ""
        var regs: [Register] = []
        if let arr = d["signing_register"] as? [[String: Any]] {
            for o in arr {
                if let r = parseRegister(o, fallbackCourseId: cid, defaultStatus: 1) { regs.append(r) }
            }
        }
        return OpenCourse(courseId: cid, signingRegister: regs)
    }

    /// 当前正在上课的课堂：getOpenCourse 的 data 带 id 才算开课
    /// （实测：未开课时只有 {signing_register:[]}，没有 id）
    struct LiveCourse: Identifiable, Equatable {
        var id: String { groupId }
        var groupId: String
        var courseId: String
        var name: String
        var registers: [Register]

        var current: Register? {
            registers.filter { $0.status == 1 }.max { $0.createdAt < $1.createdAt }
        }
    }

    static func liveCourses() async -> [LiveCourse] {
        let list = await courses()
        guard !list.isEmpty else { return [] }
        var out: [LiveCourse] = []
        await withTaskGroup(of: LiveCourse?.self) { group in
            for c in list {
                group.addTask {
                    guard let open = await openCourse(groupId: c.groupId),
                          !open.courseId.isEmpty else { return nil }
                    return LiveCourse(groupId: c.groupId,
                                      courseId: open.courseId,
                                      name: c.name,
                                      registers: open.signingRegister)
                }
            }
            for await item in group { if let item { out.append(item) } }
        }
        return out.sorted { $0.name < $1.name }
    }

    static func registers(groupId: String, courseId: String) async -> [Register] {
        let j = await bizGet("/course/register/list?group_id=\(groupId)&course_id=\(courseId)")
        guard let arr = j["data"] as? [[String: Any]] else { return [] }
        return arr.compactMap { parseRegister($0, fallbackCourseId: courseId, defaultStatus: 0) }
    }

    /// 我作为学生参与过的签到记录（register/student）
    struct MyRegister: Identifiable, Equatable {
        var id: String { registerId }
        var registerId: String
        var status: Int          // 1=已签到（其余按未签到处理）
        var className: String
    }

    static func myRegisters(groupId: String) async -> [MyRegister] {
        let j = await bizGet("/register/student?group_id=\(groupId)")
        guard let arr = j["data"] as? [[String: Any]] else { return [] }
        return arr.compactMap { o -> MyRegister? in
            let rid = xStr(o["register_id"])
            guard !rid.isEmpty else { return nil }
            return MyRegister(registerId: rid,
                              status: xInt(o["status"], 0),
                              className: xStr(o["class_name"]))
        }
    }

    /// 某个签到实例我的真实状态：1=已签到，nil=查不到/未签到
    static func myStatus(groupId: String, registerId: String) async -> Int? {
        await myRegisters(groupId: groupId).first { $0.registerId == registerId }?.status
    }

    static func freshCode(groupId: String, courseId: String, registerId: String) async -> String {
        let j = await bizGet("/register/QRCode?group_id=\(groupId)&course_id=\(courseId)&register_id=\(registerId)")
        return (j["data"] as? [String: Any])?["code"] as? String ?? ""
    }

    // ==================== 提交 ====================
    struct SignResult { var ok: Bool; var code: Int; var msg: String }

    private static func toResult(_ j: [String: Any]) -> SignResult {
        SignResult(
            ok: ok(j),
            code: xInt(j["code"], -1),
            msg: (j["message"] as? String) ?? (j["__error"] as? String) ?? ""
        )
    }

    static func signByCode(groupId: String, courseId: String,
                           code: String, checkType: Int = 1) async -> SignResult {
        let body: [String: Any] = [
            "code": code, "check_type": checkType,
            "group_id": groupId, "course_id": courseId,
        ]
        return toResult(await bizPost("/register/sign/code", body))
    }

    static func oneClick(groupId: String, courseId: String, checkType: Int = 7) async -> SignResult {
        let body: [String: Any] = [
            "group_id": groupId, "course_id": courseId, "check_type": checkType,
        ]
        return toResult(await bizPost("/register/one_click/check_in", body))
    }
    // ==================== 作业 / 任务 ====================

    struct NxTask: Identifiable, Equatable {
        var id: String
        var groupId: String
        var courseName: String
        var title: String
        var startMs: Int64
        var endMs: Int64
        var type: Int
    }

    private static func isoMs(_ v: Any?) -> Int64 {
        guard let s = v as? String, !s.isEmpty else { return 0 }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return Int64(d.timeIntervalSince1970 * 1000) }
        if let d = ISO8601DateFormatter().date(from: s) { return Int64(d.timeIntervalSince1970 * 1000) }
        return 0
    }

    /// 未完成任务（作业/测练）。只认绝对时间 end_time，倒计时在本地算。
    static func unfinishedTasks() async -> [NxTask] {
        let j = await statGet("/group/task/un_finish")
        guard ok(j), let arr = j["data"] as? [[String: Any]] else { return [] }
        return arr.compactMap { o -> NxTask? in
            guard xInt(o["type"], -1) == 7 else { return nil }   // 7 = 作业/测练
            let end = isoMs(o["end_time"])
            guard end > 0 else { return nil }
            return NxTask(id: xStr(o["id"]),
                          groupId: xStr(o["group_id"]),
                          courseName: xStr(o["group_name"], "星火慕课"),
                          title: xStr(o["name"], "未命名作业"),
                          startMs: isoMs(o["start_time"]),
                          endMs: end,
                          type: xInt(o["type"], 7))
        }.sorted { $0.endMs < $1.endMs }
    }
}

struct NxError: LocalizedError {
    let msg: String
    init(_ m: String) { msg = m }
    var errorDescription: String? { msg }
}
