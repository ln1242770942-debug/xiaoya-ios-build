import Foundation

/// 雨课堂（www.yuketang.cn）客户端
/// —— 对应 yuketang-box/server/{yt,detect,sign,auto_sign}.py + v1.1 SignEngine.kt 的 Swift 移植。
///
/// 认证只要两个 Cookie：`sessionid` + `csrftoken`。
/// 签到成功后平台返回 {"code":0,"msg":"OK"}；
/// `LESSON_END`(50004) 说明参数正确但课已结束；
/// `DYNAMIC_QR_CHECK_IN_REFUSED`(50070) 说明这堂课只认动态二维码，普通签到路径必须立刻停手。
enum YuketangAPI {

    static let host = "https://www.yuketang.cn"

    /// 与 Android 端**完全一致**的 UA。
    /// 服务端按 UA 做设备画像，换 UA 等于换了一个设备指纹，反而可能触发风控。
    static let ua = "Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 "
        + "(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36"

    // MARK: - 模型

    struct Course: Identifiable, Equatable {
        var id: String { classroomId }
        var name: String
        var classroomId: String
        var teacher: String
        var term: String
    }

    struct OnLesson: Identifiable, Equatable {
        var id: String { lessonId }
        var lessonId: String
        var classroomId: String
        var courseName: String
        var startMs: Int64
        var endMs: Int64
    }

    /// 一条「未完成的计分作业」。
    /// 只取 type==6（作业）且 is_score==true（仅计分），
    /// 截止时间用平台给的绝对时间戳 `score_deadline_ts`，不用它算好的「剩 15 天」字符串。
    struct Homework: Identifiable, Equatable {
        var id: String { "\(classroomId)-\(leafId)" }
        var leafId: String
        var classroomId: String
        var courseName: String
        var title: String
        var deadlineMs: Int64
        var publishedMs: Int64
        var link: String
    }

    struct SignResult {
        var ok: Bool = false
        var code: Int = -1
        var msg: String = ""
        var via: String = ""
        var verified: Bool? = nil
    }

    struct UserInfo {
        var name: String = ""
        var school: String = ""
        var schoolNumber: String = ""
        var ok: Bool = false
    }

    // MARK: - 凭据

    private static let cookieKey = "yt_cookie"

    /// 用户粘贴的原始 Cookie 串，形如 `sessionid=...; csrftoken=...;`
    static var cookie: String {
        get { UserDefaults.standard.string(forKey: cookieKey) ?? "" }
        set {
            UserDefaults.standard.set(
                newValue.trimmingCharacters(in: .whitespacesAndNewlines),
                forKey: cookieKey
            )
        }
    }

    static var csrfToken: String {
        for part in cookie.split(separator: ";") {
            let kv = part.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard kv.count == 2 else { continue }
            if String(kv[0]).trimmingCharacters(in: .whitespaces) == "csrftoken" {
                return String(kv[1]).trimmingCharacters(in: .whitespaces)
            }
        }
        return ""
    }

    static var configured: Bool {
        cookie.contains("sessionid") && !csrfToken.isEmpty
    }

    // MARK: - 请求层

    /// - Parameter extra: 额外请求头（旧接口要带 Referer/X-CSRFToken 变体）
    private static func req(_ path: String,
                            method: String = "GET",
                            body: [String: Any]? = nil,
                            form: [String: String]? = nil,
                            extra: [String: String] = [:]) async -> (status: Int, data: Data?) {
        guard let url = URL(string: path.hasPrefix("http") ? path : host + path) else { return (0, nil) }
        var r = URLRequest(url: url, timeoutInterval: 10)
        r.httpMethod = method
        r.setValue(ua, forHTTPHeaderField: "User-Agent")
        r.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        r.setValue("zh-CN", forHTTPHeaderField: "Accept-Language")
        r.setValue("ykt", forHTTPHeaderField: "xtbz")
        r.setValue("desktop", forHTTPHeaderField: "X-Client")
        r.setValue(host, forHTTPHeaderField: "Origin")
        r.setValue(host + "/v2/web/index", forHTTPHeaderField: "Referer")
        r.setValue(cookie, forHTTPHeaderField: "Cookie")
        let token = csrfToken
        if !token.isEmpty { r.setValue(token, forHTTPHeaderField: "X-CSRFToken") }
        for (k, v) in extra { r.setValue(v, forHTTPHeaderField: k) }
        if let b = body {
            r.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            r.httpBody = try? JSONSerialization.data(withJSONObject: b)
        } else if let f = form {
            r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            let enc = { (s: String) in s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s }
            r.httpBody = Data(f.map { "\($0.key)=\(enc($0.value))" }.joined(separator: "&").utf8)
        }
        do {
            let (data, resp) = try await URLSession.shared.data(for: r)
            return ((resp as? HTTPURLResponse)?.statusCode ?? 0, data)
        } catch {
            return (0, nil)
        }
    }

    private static func obj(_ data: Data?) -> [String: Any] {
        guard let d = data,
              let root = try? JSONSerialization.jsonObject(with: d) as? [String: Any]
        else { return [:] }
        return root
    }

    private static func text(_ any: Any?) -> String {
        if let s = any as? String { return s }
        if let n = any as? NSNumber { return n.stringValue }
        return ""
    }

    private static func i64(_ any: Any?) -> Int64 {
        if let n = any as? NSNumber { return n.int64Value }
        if let s = any as? String, let v = Int64(s) { return v }
        return 0
    }

    private static func pick(_ d: [String: Any], _ keys: [String]) -> Any? {
        for k in keys where d[k] != nil { return d[k] }
        return nil
    }

    // MARK: - 账号

    /// 自检用：读当前登录身份，能读到名字说明 Cookie 有效
    static func me() async -> UserInfo {
        let (status, data) = await req("/api/v3/user/basic-info")
        guard status == 200 else { return UserInfo() }
        let root = obj(data)
        guard Int(i64(root["code"])) == 0, let d = root["data"] as? [String: Any] else {
            return UserInfo()
        }
        return UserInfo(name: text(d["name"]),
                        school: text(d["school"]),
                        schoolNumber: text(pick(d, ["schoolNumber", "school_number"])),
                        ok: true)
    }

    // MARK: - 只读接口

    /// 我的课（identity=2 是「学生」身份，1 是老师）
    static func courses() async -> [Course] {
        let (status, data) = await req("/v2/api/web/courses/list?identity=2")
        guard status == 200 else { return [] }
        let root = obj(data)
        guard let payload = root["data"] as? [String: Any],
              let list = payload["list"] as? [[String: Any]]
        else { return [] }
        return list.compactMap { c -> Course? in
            let cid = text(pick(c, ["classroom_id", "classroomId"]))
            guard !cid.isEmpty else { return nil }
            let teacher: String = {
                if let t = c["teacher"] as? [String: Any] { return text(t["name"]) }
                return text(c["teacher"])
            }()
            return Course(name: text(c["name"]),
                          classroomId: cid,
                          teacher: teacher,
                          term: text(c["term"]))
        }
    }

    // MARK: - 作业（未完成、仅计分）

    /// 拉全部课程的待办，只保留「作业 + 计分 + 未截止」。
    ///
    /// 平台 `todo_list` 的返回里，`score_deadline_left` 是服务端算的「15天」这种粗粒度字符串，
    /// 跨天/跨时区会滞后；所以这里只用绝对时间戳 `score_deadline_ts`，倒计时在本地算。
    static func homeworks() async -> [Homework] {
        let list = await courses()
        guard !list.isEmpty else { return [] }
        var out: [Homework] = []
        await withTaskGroup(of: [Homework].self) { group in
            for c in list.prefix(8) {
                group.addTask { await courseHomeworks(classroomId: c.classroomId, courseName: c.name) }
            }
            for await rows in group { out.append(contentsOf: rows) }
        }
        return out.sorted { $0.deadlineMs < $1.deadlineMs }
    }

    private static func courseHomeworks(classroomId: String, courseName: String) async -> [Homework] {
        // 这几个接口是 c27 网关，必须带 classroom-id / XTBZ，缺一个就 40000
        let header = [
            "classroom-id": classroomId,
            "X-Client": "web",
            "XTBZ": "ykt",
            "Referer": host + "/v2/web/studentLog/\(classroomId)",
        ]
        let (s1, d1) = await req("/v2/api/web/classrooms/\(classroomId)?role=5", extra: header)
        guard s1 == 200 else { return [] }
        let info = obj(d1)["data"] as? [String: Any] ?? [:]
        let sku = text(info["free_sku_id"])
        guard !sku.isEmpty else { return [] }
        let realName = text(info["course_name"])
        let displayName = realName.isEmpty ? courseName : realName

        let path = "/c27/online_courseware/course/classroom/\(classroomId)/\(sku)/todo_list/?client_type=web"
        let (s2, d2) = await req(path, extra: header)
        guard s2 == 200 else { return [] }
        let root = obj(d2)
        guard let payload = root["data"] as? [String: Any],
              let rows = payload["result"] as? [[String: Any]]
        else { return [] }

        return rows.compactMap { r -> Homework? in
            guard Int(i64(r["type"])) == 6 else { return nil }            // 6 = 作业
            guard (r["is_score"] as? Bool) == true else { return nil }    // 只算计分
            if (r["is_expired"] as? Bool) == true { return nil }          // 已截止的不再提醒
            let deadline = i64(r["score_deadline_ts"])
            guard deadline > 0 else { return nil }
            let leaf = text(pick(r, ["leaf_id", "leafId", "leaf_type_id"]))
            return Homework(leafId: leaf,
                            classroomId: classroomId,
                            courseName: displayName,
                            title: text(r["name"]),
                            deadlineMs: deadline,
                            publishedMs: i64(r["publish_time_ts"]),
                            link: text(r["link_url"]))
        }
    }

    /// 检测结果 —— 必须把「没课」和「登录失效」分开，
    /// 否则 Cookie 过期时界面会显示"当前无课"，用户以为工具坏了。
    struct DetectResult {
        var lessons: [OnLesson] = []
        var code: Int = -1
        var msg: String = ""
        var via: String = ""

        var unauthenticated: Bool {
            code == 50000 || code == 401
                || msg.uppercased().contains("UNAUTHENTICATED")
                || msg.contains("登录失效")
                || msg.contains("重新登录")
        }
        /// 真·没课：接口明确成功但列表为空
        var noClass: Bool { lessons.isEmpty && !unauthenticated && ok }
        var ok: Bool { code == 0 || code == -1 }
    }

    /// 正在上课的课堂。
    ///
    /// ★ 关键教训：`on-lesson` 只返回「你已经点进去过的课堂」。
    ///   学生没进课堂时它是空的，但老师那边课已经开了、甚至已经发签到。
    ///   所以不能只靠它，必须多路交叉：
    ///     ① on-lesson-upcoming-exam（新版主用）
    ///     ② on-lesson
    ///     ③ /v/course_meta/on_lesson_courses
    ///     ④ 课程列表 → 逐课查今日课堂日志（type==14）→ 判断是否在进行中
    static func onLesson() async -> DetectResult {
        var authFailed = false
        let now = Int64(Date().timeIntervalSince1970 * 1000)

        // ①②③ 平台自己的在课接口，实时状态，直接信。
        // 只有带明确 start/end 且已超出窗口的才过滤（防缓存残留）。
        let sources: [(String, String)] = [
            ("/api/v3/classroom/on-lesson-upcoming-exam", "onLessonClassrooms"),
            ("/api/v3/classroom/on-lesson", "onLessonClassrooms"),
            ("/v/course_meta/on_lesson_courses", "on_lessons"),
        ]
        var found: [OnLesson] = []
        for (path, key) in sources {
            let (status, data) = await req(path)
            guard status == 200 else { continue }
            let root = obj(data)
            let code = Int(i64(root["code"]))
            let msg = text(root["msg"])
            if code == 50000 || code == 401 || msg.uppercased().contains("UNAUTHENTICATED") || msg.contains("登录失效") {
                authFailed = true
                continue
            }
            guard let payload = root["data"] as? [String: Any],
                  let rows = payload[key] as? [[String: Any]] else { continue }
            for row in rows {
                guard let les = parseLesson(row) else { continue }
                if les.startMs > 0, les.endMs > les.startMs,
                   !isLiveWindow(les.startMs, les.endMs, now: now) {
                    continue
                }
                if !found.contains(where: { $0.lessonId == les.lessonId }) {
                    found.append(les)
                }
            }
        }

        if !found.isEmpty {
            return DetectResult(lessons: found, code: 0, msg: "", via: "on-lesson")
        }
        if authFailed {
            return DetectResult(lessons: [], code: 50000, msg: "UNAUTHENTICATED", via: "on-lesson")
        }

        // ④ 兜底：扫课程列表 + 今日课堂日志
        let scanned = await scanCoursesForLiveLesson()
        return DetectResult(lessons: scanned, code: 0, msg: "", via: "course-scan")
    }

    /// 单场课堂状态：
    ///   .live        = 平台返回 LESSON_ON(50030)，正在上课（此时 basic-info 还没有 data）
    ///   .window(s,e) = 已有起止数据，用时窗判断
    ///   .unknown     = 查不到
    enum LessonState {
        case live
        case window(Int64, Int64)
        case unknown
    }

    private static func lessonState(_ lessonId: String) async -> LessonState {
        let (status, data) = await req("/api/v3/classroom-report/lesson/basic-info?lesson_id=\(lessonId)")
        guard status == 200 else { return .unknown }
        let root = obj(data)
        let code = Int(i64(root["code"]))
        // ★ 实测：正在上课时 basic-info 返回 50030 LESSON_ON、data=null；
        //   下课后才给 start/end。之前拿不到时间窗就丢掉在课课堂，导致「上课了不显示」。
        if code == 50030 { return .live }
        guard code == 0, let d = root["data"] as? [String: Any] else { return .unknown }
        let s = i64(d["start"])
        let e = i64(d["end"])
        guard s > 0, e > s else { return .unknown }
        return .window(s, e)
    }

    /// 正在上课的时间窗：开课前 20 分钟 ~ 下课后 10 分钟。
    static func isLiveWindow(_ start: Int64, _ end: Int64, now: Int64) -> Bool {
        guard start > 0, end > start else { return false }
        return now >= start - 20 * 60_000 && now <= end + 10 * 60_000
    }

    /// 已知课堂已结束（仅当 basic-info 明确给了 end 且已超 10 分钟）。
    static func lessonEnded(lessonId: String) async -> Bool {
        if case .window(_, let e) = await lessonState(lessonId) {
            return Int64(Date().timeIntervalSince1970 * 1000) > e + 10 * 60_000
        }
        return false
    }

    /// 逐门课查今日课堂，找出正在进行的。
    nonisolated private static func scanCoursesForLiveLesson() async -> [OnLesson] {
        let list = await courses()
        guard !list.isEmpty else { return [] }

        var out: [OnLesson] = []
        let now = Int64(Date().timeIntervalSince1970 * 1000)

        await withTaskGroup(of: OnLesson?.self) { group in
            for c in list.prefix(6) {
                group.addTask { () -> OnLesson? in
                    let lessons = await recentLessons(classroomId: c.classroomId, limit: 5)
                    for l in lessons {
                        switch await lessonState(l.lessonId) {
                        case .live:
                            return OnLesson(lessonId: l.lessonId,
                                            classroomId: c.classroomId,
                                            courseName: c.name.isEmpty ? l.name : c.name,
                                            startMs: 0, endMs: 0)
                        case .window(let s, let e):
                            if isLiveWindow(s, e, now: now) {
                                return OnLesson(lessonId: l.lessonId,
                                                classroomId: c.classroomId,
                                                courseName: c.name.isEmpty ? l.name : c.name,
                                                startMs: s, endMs: e)
                            }
                        case .unknown:
                            continue
                        }
                    }
                    return nil
                }
            }
            for await r in group {
                if let r { out.append(r) }
            }
        }
        return out
    }

    private struct LessonRow {
        var lessonId: String
        var name: String
        var startMs: Int64
        var endMs: Int64
    }

    /// 某门课最近的课堂（type==14 = 一次上课记录）
    private static func recentLessons(classroomId: String, limit: Int = 5) async -> [LessonRow] {
        let (status, data) = await req(
            "/v2/api/web/logs/learn/\(classroomId)?actype=-1&page=0&offset=20&sort=-1"
        )
        guard status == 200 else { return [] }
        let root = obj(data)
        guard let payload = root["data"] as? [String: Any],
              let rows = payload["activities"] as? [[String: Any]]
        else { return [] }

        let today = Store.todayTag()
        var out: [LessonRow] = []
        for r in rows {
            guard Int(i64(r["type"])) == 14 else { continue }
            // ★ courseware_id 才是 lesson_id；活动 id 不是，拿去签到会 LESSON_DELETED
            let lid = text(pick(r, ["courseware_id", "coursewareId", "lesson_id", "lessonId"]))
            guard !lid.isEmpty else { continue }
            // ★ 日志字段是 create_time（毫秒），之前用 created_at 取不到 → 不过滤日期 → 半夜也显示在课
            let ts = i64(pick(r, ["create_time", "created_at", "createdAt", "start_time", "startTime", "time"]))
            guard ts > 0 else { continue }
            let tag = Store.dateTag(ms: ts > 10_000_000_000 ? ts : ts * 1000)
            guard tag == today else { continue }
            out.append(LessonRow(
                lessonId: lid,
                name: text(pick(r, ["title", "name", "course_name"])),
                startMs: i64(pick(r, ["start", "start_time", "startTime"])),
                endMs: i64(pick(r, ["end", "end_time", "endTime"]))
            ))
            if out.count >= limit { break }
        }
        return out
    }

    private static func parseLesson(_ d: [String: Any]) -> OnLesson? {
        let lid = text(pick(d, ["lesson_id", "lessonId", "courseware_id", "coursewareId"]))
        guard !lid.isEmpty else { return nil }
        let cid = text(pick(d, ["classroom_id", "classroomId", "id"]))
        var name = text(pick(d, ["course_name", "courseName", "classroomName", "name", "title"]))
        if name.isEmpty, let c = d["course"] as? [String: Any] {
            name = text(c["name"])
        }
        return OnLesson(lessonId: lid,
                        classroomId: cid,
                        courseName: name.isEmpty ? "雨课堂课程" : name,
                        startMs: i64(pick(d, ["start", "start_time", "startTime"])),
                        endMs: i64(pick(d, ["end", "end_time", "endTime"])))
    }

    /// 单场签到结果（用来回查我到底签上没有）
    /// valid == 1 才算真签到成功
    static func studentDetail(lessonId: String, classroomId: String) async -> (valid: Int?, name: String, channel: String) {
        let (status, data) = await req(
            "/api/v3/classroom-report/student/detail?lesson_id=\(lessonId)&classroom_id=\(classroomId)"
        )
        guard status == 200 else { return (nil, "", "") }
        let root = obj(data)
        let d = (root["data"] as? [String: Any])?["detail"] as? [String: Any] ?? [:]
        return (Int(i64(d["valid"])), text(d["checkInName"]), text(d["checkInChannel"]))
    }

    // MARK: - 签到路径（6 条）

    /// 路径 0/1：lesson/checkin。source 5=正在上课进入，1=普通，14/21=动态二维码
    static func checkin(lessonId: String, source: Int, ticket: [String: Any]? = nil) async -> SignResult {
        var body: [String: Any] = ["lessonId": lessonId, "source": source]
        if let ticket { body.merge(ticket) { _, new in new } }
        let (status, data) = await req("/api/v3/lesson/checkin", method: "POST", body: body)
        return parseSign(status: status, data: data, via: "lesson/checkin·src\(source)")
    }

    /// 动态二维码：与 Android SignEngine.signByQr 完全同构的五种组合。
    /// 官方入口是 source=14 **不带 lessonId**，先试它；再试带 lessonId 的 14 / 21 / 5 / 1。
    static func checkinQR(_ ticket: DynamicQR, lessonId: String) async -> SignResult {
        let combos: [(src: Int, withLesson: Bool)] = [
            (14, false), (14, true), (21, true), (5, true), (1, true),
        ]
        // 10 秒时效：五种组合并发抢，谁先 code=0 用谁（与 Android signByQr 一致）
        var got: [(Int, SignResult)] = []
        await withTaskGroup(of: (Int, SignResult).self) { group in
            for (idx, combo) in combos.enumerated() {
                group.addTask {
                    var body: [String: Any] = [
                        "source": combo.src,
                        "ticket": ticket.c,
                        "t": ticket.t,
                        "s": ticket.s,
                    ]
                    if combo.withLesson { body["lessonId"] = lessonId }
                    let (status, data) = await req("/api/v3/lesson/checkin", method: "POST", body: body)
                    let r = parseSign(status: status, data: data,
                                      via: "qr-s\(combo.src)" + (combo.withLesson ? "+lid" : ""))
                    return (idx, r)
                }
            }
            for await item in group { got.append(item) }
        }
        got.sort { $0.0 < $1.0 }
        if let ok = got.first(where: { $0.1.ok }) { return ok.1 }
        if let end = got.first(where: { $0.1.code == CODE_LESSON_END }) { return end.1 }
        return got.first?.1 ?? SignResult(ok: false, code: -1, msg: "无可用路径", via: "")
    }

    /// 路径 2：课堂暗号（5 位码）
    static func checkinInvite(code: String) async -> SignResult {
        let (status, data) = await req("/api/v3/lesson/notkn/checkin",
                                       method: "POST",
                                       body: ["source": 14, "inviteCode": code])
        return parseSign(status: status, data: data, via: "notkn/checkin")
    }

    /// 路径 3：旧接口（带 Referer + X-CSRFToken）
    static func checkinLegacy(lessonId: String, classroomId: String) async -> SignResult {
        let referer = host + "/v2/web/studentLog/\(classroomId)"
        // 旧 Django 接口：form 编码 + X-CSRFToken，字段名是 lesson_id / invite_code / source
        let (status, data) = await req("/api/lesson/web_check_in",
                                       method: "POST",
                                       form: ["lesson_id": lessonId, "invite_code": "", "source": "14"],
                                       extra: ["Referer": referer, "X-CSRFToken": csrfToken])
        return parseSign(status: status, data: data, via: "lesson/web_check_in")
    }

    /// 路径 4：设备侧投票机接口
    static func checkinVote(lessonId: String) async -> SignResult {
        let (status, data) = await req("/api/v3/vote-machine/lesson-check-in",
                                       method: "POST",
                                       body: ["lessonId": lessonId, "source": 1])
        return parseSign(status: status, data: data, via: "vote-machine")
    }

    /// 路径 5：定位签到（需要 GPS，本 App 不自动伪造位置，只提供「开始」调用）
    static func locationStart(lessonId: String, classroomId: String) async -> SignResult {
        let (status, data) = await req("/api/v3/lesson/location-checkin/start",
                                       method: "POST",
                                       body: ["lessonId": lessonId, "classroomId": classroomId])
        return parseSign(status: status, data: data, via: "location/start")
    }

    private static func parseSign(status: Int, data: Data?, via: String) -> SignResult {
        guard status != 0 else { return SignResult(ok: false, code: -1, msg: "网络不可达", via: via) }
        let root = obj(data)
        let code = Int(i64(root["code"]))
        let msg = text(root["msg"])
        let ok = code == 0 || msg == "OK"
        return SignResult(ok: ok, code: code, msg: msg.isEmpty ? "HTTP \(status)" : msg, via: via)
    }

    // MARK: - 动态码：直接从服务端取，不用相机

    /// 老师屏幕上的那个二维码，平台自己会发放。
    /// 这就是「一键」的关键：不用拍屏幕，直接问服务端要。
    ///
    /// 返回里可能带 `c/t/s` 三元组，也可能只给一个 URL。
    /// 两种都接住，交给 YuketangQR.parse 归一。
    static func fetchDynamicInvitation(lessonId: String) async -> (ticket: [String: Any]?, raw: String, ok: Bool) {
        let (status, data) = await req("/api/v3/lesson/fetch-dynamic-invitation?lessonId=\(lessonId)&v=2")
        guard status == 200, let d = data else { return (nil, "", false) }

        // 原样返回文本，便于日志里看平台到底给了什么
        let raw = String(data: d, encoding: .utf8) ?? ""

        guard let root = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else {
            return (nil, raw, false)
        }
        let code = Int(i64(root["code"]))
        if code != 0 && code != -1 && root["success"] as? Bool != true {
            return (nil, raw, false)
        }

        // 平台可能把三元组放在 data 里，也可能放在 data.qrcode / data.url
        if let payload = root["data"] as? [String: Any] {
            let c = text(payload["c"] ?? payload["ticket"])
            let t = text(payload["t"] ?? payload["timestamp"])
            let s = text(payload["s"] ?? payload["sign"])
            if !c.isEmpty, !t.isEmpty, !s.isEmpty {
                return (["ticket": c, "t": t, "s": s], raw, true)
            }
            if let url = payload["url"] as? String ?? payload["qrcode"] as? String,
               let tk = YuketangQR.parse(url) {
                return (["ticket": tk.c, "t": tk.t, "s": tk.s], raw, true)
            }
        }
        // 顶层直接给 url
        if let url = root["url"] as? String, let tk = YuketangQR.parse(url) {
            return (["ticket": tk.c, "t": tk.t, "s": tk.s], raw, true)
        }
        return (nil, raw, false)
    }

    // MARK: - 错误归类

    /// 动态二维码三元组（服务端下发，无需拍屏）
    struct DynamicQR {
        var c: String
        var t: String
        var s: String
    }

    /// 对 `fetchDynamicInvitation` 的强类型封装：拿不到完整 c/t/s 就返回 nil。
    static func fetchDynamicQR(lessonId: String) async -> DynamicQR? {
        let (ticket, _, ok) = await fetchDynamicInvitation(lessonId: lessonId)
        guard ok,
              let tk = ticket,
              let c = tk["ticket"] as? String,
              let t = tk["t"] as? String,
              let s = tk["s"] as? String,
              !c.isEmpty, !t.isEmpty, !s.isEmpty
        else { return nil }
        return DynamicQR(c: c, t: t, s: s)
    }

    /// 50070：这堂课只认动态二维码。出现即停手，按 30s 退避。
    static let CODE_DYNAMIC_QR = 50070
    /// 50004：课程已结束
    static let CODE_LESSON_END = 50004
}