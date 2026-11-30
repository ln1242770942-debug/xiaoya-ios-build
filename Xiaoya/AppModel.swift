import Foundation
import SwiftUI
import BackgroundTasks
import UserNotifications

@MainActor
final class AppModel: ObservableObject {

    // ---- 登录 ----
    @Published var account = ""
    @Published var password = ""
    @Published var loginError = ""
    @Published var loginHint = ""
    @Published var loginLoading = false

    // ---- 导航 ----
    @Published var navTab = 0
    @Published var signPlatform = 0   // 0 = 星火慕课, 1 = 雨课堂

    static var appVersionString: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "45"
        return "\(v) (\(b))"
    }

    // ---- 运行态 ----
    @Published var monitorOn = false
    @Published var smartMode = false
    @Published var statusLine = ""
    @Published var lastResults: [ScanOutcome] = []
    @Published var scanning = false
    @Published var step = ""
    @Published var lastResult = ""
    @Published var nextScanAt: Int64 = 0
    @Published var manualResultAt: Int64 = 0

    // ---- 课表 ----
    @Published var courses: [NxAPI.Course] = []
    @Published var jwCourses: [JwAPI.Course] = []
    @Published var jwError = ""
    @Published var jwLoading = false
    @Published var jwCaptcha: JwAPI.Captcha?
    @Published var jwCode = ""

    // ---- 其余 ----
    @Published var logs: [LogItem] = []
    @Published var windowHint = ""
    @Published var slotPlanShowing = false
    @Published var showDisclaimer = false
    @Published var tick: Int = 0
    @Published var notice: NoticeChecker.Notice? = nil

    private let engine = SignEngine()
    private var loopTask: Task<Void, Never>?
    private var tickTask: Task<Void, Never>?

    @Published var isDemo = false
    var loggedIn: Bool { isDemo || Store.shared.loggedIn }
    var hasCredential: Bool { Store.shared.hasSavedCredential }

    init() {
        if Demo.enabled {
            Demo.seed()
            isDemo = true
        }
        account = Store.shared.savedAccount
        monitorOn = Store.shared.monitorOn
        smartMode = Store.shared.smartMode
        lastResult = Store.shared.lastScanResult
        refreshLogs()
        loadCachedTimetable()
        startTick()
        if isDemo {
            // 兼容 CI `-demo -tab 0..5` 全部 6 个界面的回归截图
            switch Demo.tab {
            case 0: navTab = 0; signPlatform = 0
            case 1: navTab = 0; signPlatform = 1
            case 2: navTab = 1
            case 3: navTab = 2
            case 4: navTab = 4
            default: navTab = 3
            }
            jwCourses = MissGuard.coursesFromCache(Store.shared.jwCache)
        } else if Store.shared.loggedIn {
            Task { await loadCourses() }
        }
        SessionBus.shared.handlers.append { [weak self] msg in
            Task { @MainActor in
                self?.loginHint = msg
            }
        }
    }

    // ==================== 心跳 tick ====================
    private func startTick() {
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self else { return }
                await MainActor.run { self.tick &+= 1 }
            }
        }
    }

    var live: LiveSnapshot { LiveState.snapshot(monitorOn: monitorOn) }

    // ==================== 登录 ====================
    func doLogin() async {
        loginError = ""
        loginHint = ""
        let acc = account.trimmingCharacters(in: .whitespaces)
        guard !acc.isEmpty else { loginError = "请输入学号"; return }
        guard !password.isEmpty else { loginError = "请输入密码"; return }

        loginLoading = true
        let r = await NxAPI.login(account: acc, password: password)
        loginLoading = false

        switch r {
        case .success:
            Store.shared.savedAccount = acc
            Store.shared.savedPassword = password
            password = ""
            await loadCourses()
            if !Store.shared.monitorClosedByUser {
                startMonitor()
            }
        case .failure(let e):
            loginError = e.localizedDescription
        }
    }

    func autoRelogin() async -> Bool {
        guard Store.shared.hasSavedCredential else { return false }
        let acc = Store.shared.savedAccount
        let pwd = Store.shared.savedPassword
        guard !pwd.isEmpty else { return false }
        loginLoading = true
        let r = await NxAPI.login(account: acc, password: pwd)
        loginLoading = false
        if case .success = r {
            await loadCourses()
            return true
        }
        return false
    }

    func relogin() {
        Store.shared.logout()
        account = ""
        password = ""
        loginError = ""
        loginHint = ""
        monitorOn = false
        stopLoop()
    }

    func logout() {
        relogin()
        Store.shared.logout()
    }

    // ==================== 课程 ====================
    func loadCourses() async {
        let list = await NxAPI.courses()
        if !list.isEmpty { courses = list }
    }

    // ==================== 监控 ====================
    func startMonitor() {
        Haptic.impact()
        monitorOn = true
        Store.shared.monitorOn = true
        Store.shared.monitorClosedByUser = false
        startLoop()
    }

    func stopMonitor() {
        Haptic.tap()
        monitorOn = false
        Store.shared.monitorOn = false
        Store.shared.monitorClosedByUser = true
        stopLoop()
    }

    func toggleMonitor(_ on: Bool) {
        if on { startMonitor() } else { stopMonitor() }
    }

    private func startLoop() {
        if isDemo { return }
        loopTask?.cancel()
        loopTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.scanRound()
                let secs = await MainActor.run { Store.shared.pollSeconds }
                await MainActor.run {
                    self.nextScanAt = Int64(Date().timeIntervalSince1970 * 1000) + Int64(secs) * 1000
                }
                try? await Task.sleep(nanoseconds: UInt64(max(secs, 3)) * 1_000_000_000)
            }
        }
    }

    private func stopLoop() {
        loopTask?.cancel()
        loopTask = nil
    }

    /// 是否该在本轮真正发请求（对应 SignService 的 isHot 判据）
    private func isHot() -> Bool {
        let windows = WatchWindow.parse(Store.shared.watchWindows)
        return !Store.shared.smartMode || windows.isEmpty || WatchWindow.inWindow(windows)
    }

    func scanRound() async {
        Store.shared.lastHeartbeatAt = Int64(Date().timeIntervalSince1970 * 1000)

        guard Store.shared.loggedIn else { return }
        if Store.shared.sessionExpired {
            lastResult = "登录已过期"
            statusLine = "登录已过期"
            return
        }

        // 时段模式且在时段外：不发请求，只写待命
        if !isHot() {
            let windows = WatchWindow.parse(Store.shared.watchWindows)
            let note = TimetableWindows.IDLE_NOTE + "，下一个 " + WatchWindow.nextWindowText(windows)
            lastResult = note
            Store.shared.lastScanResult = note
            Store.shared.lastScanAt = Int64(Date().timeIntervalSince1970 * 1000)
            if monitorOn { notifyWaiting(note) }
            return
        }

        scanning = true
        step = "正在检查…"
        let r = await engine.scanOnce { [weak self] s in
            Task { @MainActor in self?.step = s }
        }
        scanning = false
        step = ""

        lastResults = r.outcomes
        if let err = r.error {
            lastResult = err
            statusLine = err
        } else if r.outcomes.isEmpty {
            lastResult = "本轮没有检测到进行中的签到"
            statusLine = ""
        } else {
            let okN = r.outcomes.filter { $0.ok }.count
            if okN > 0 { Haptic.success() }
            lastResult = okN == r.outcomes.count ? "已签到 \(okN) 条"
                                          : "\(okN) 条成功，\(r.outcomes.count - okN) 条需要处理"
            statusLine = ""
            notifySignResult(r.outcomes)
        }

        let now = Int64(Date().timeIntervalSince1970 * 1000)
        Store.shared.lastScanResult = lastResult
        Store.shared.lastScanAt = now
        Store.shared.lastScanOutcomes = r.outcomes
            .map { "\($0.course)|\($0.action)|\($0.ok ? "1" : "0")|\($0.detail)" }
            .joined(separator: "\n")
        refreshLogs()
        checkMisses()
    }

    func signNow() {
        manualResultAt = Int64(Date().timeIntervalSince1970 * 1000)
        Task { await scanRound() }
    }

    func manualResultFresh() -> Bool {
        manualResultAt > 0 &&
            Int64(Date().timeIntervalSince1970 * 1000) - manualResultAt < 8000
    }

    func onServiceStartFailed() {
        monitorOn = false
        Store.shared.monitorOn = false
        statusLine = "启动失败，请重试"
    }

    func pauseMonitor(_ ctx: Any? = nil) {
        stopMonitor()
    }

    // ==================== 漏签 ====================
    func checkMisses() {
        let cache = Store.shared.jwCache
        let summer = Store.shared.summerTime
        let week = MissGuard.currentWeek(termStartMs: Store.shared.termStartMs,
                                        manualWeek: Store.shared.timetableWeek)
        let todayTag = Store.todayTag()
        Store.shared.pruneMissNotifiedKeys(todayTag)
        Store.shared.pruneMissTraces(todayTag)

        let ms = MissGuard.checkNow(coursesCache: cache, summer: summer,
                                    signedOk: Store.shared.signedOkCoursesToday(),
                                    already: Store.shared.missNotifiedKeys(),
                                    week: week)
        for m in ms {
            Store.shared.addMissNotifiedKey(m.key)
            Store.shared.addMissTrace(MissTrace(key: m.key, course: m.course,
                                                window: m.windowText,
                                                ts: Int64(Date().timeIntervalSince1970 * 1000),
                                                seen: false))
            if !Store.shared.inQuietHour() {
                Notifier.shared.post(title: MissGuard.notiTitle(m),
                                    body: MissGuard.notiBody(m), kind: .warn)
                if Store.shared.pushEnabled {
                    let title = "可能漏签 · \(m.course)"
                    let body = MissGuard.notiBody(m)
                    Task { await PushSender.send(course: m.course, detail: body, title: title) }
                }
            }
        }
    }

    // ==================== 通知 ====================
    private func notify(title: String, body: String) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    private func notifySignResult(_ outcomes: [ScanOutcome]) {
        let ok = outcomes.filter { $0.ok }
        guard !ok.isEmpty else { return }

        if Store.shared.alertOnSuccess {
            // 免打扰期间只震不响（quiet=true 关掉声音与横幅，震动仍在）
            let quiet = Store.shared.inQuietHour()
            let title = ok.count == 1 ? "签到成功" : "签到成功 \(ok.count) 门"
            let body = ok.map { "\($0.course) \($0.action)" }.joined(separator: " / ")
            Notifier.shared.post(title: title, body: body, kind: .success, quiet: quiet)
        }
        // 微信推送（Server酱 / PushPlus），与系统通知互不影响
        if Store.shared.pushEnabled {
            let title = ok.count == 1
                ? "签到成功 \(ok[0].course)"
                : "签到成功 \(ok.count) 门课"
            let body = ok.map { "\($0.course) \($0.action)" }.joined(separator: "\n")
            Task { await PushSender.send(course: ok[0].course, detail: body, title: title) }
        }
    }

    private func notifyWaiting(_ note: String) {
        // 待命态不重复打扰
    }

    // ==================== 日志 ====================
    func refreshLogs() { logs = Store.shared.logs() }

    /// 拉站内公告：按 id 去重，每条只弹一次（对应 Android NoticeChecker 的用法）
    func checkNotice() async {
        guard loggedIn, !isDemo else { return }
        guard let n = await NoticeChecker.fetch() else { return }
        let last = Store.shared.lastNoticeId
        if n.id != last {
            notice = n
            Store.shared.lastNoticeId = n.id
        }
    }

    // ==================== 时段 ====================
    var watchWindows: Set<String> { Store.shared.watchWindows }

    /// 逐条对照 Android MainViewModel.addWindow（MainViewModel.kt:583-664）：
    /// ★ 重叠**不拦**（合法，扫描时按并集处理），只给提示；
    /// ★ 不设最短时长 —— Android 也有极短时段，只是给一句跨度提醒。
    func addWindow(_ text: String) -> Bool {
        windowHint = ""
        let trimmed = text.trimmingCharacters(in: .whitespaces)

        let parts = trimmed.components(separatedBy: "-")
        guard parts.count == 2 else {
            windowHint = "格式应为 HH:mm-HH:mm，例如 08:10-08:20"
            return false
        }
        let bt = parts[0].trimmingCharacters(in: .whitespaces)
        let et = parts[1].trimmingCharacters(in: .whitespaces)
        guard !bt.isEmpty, !et.isEmpty else {
            windowHint = "开始和结束时间都要填（示例 08:10-08:20）"
            return false
        }
        guard let bMin = WatchWindow.toMin(bt) else {
            windowHint = "开始时间「\(bt)」不是有效时刻（00:00–23:59）"
            return false
        }
        guard let eMin = WatchWindow.toMin(et) else {
            windowHint = "结束时间「\(et)」不是有效时刻（00:00–23:59）"
            return false
        }
        // ★ 核心：起 >= 止 明确拒绝，绝不偷偷当跨午夜
        guard bMin != eMin else {
            windowHint = "开始和结束时间不能相同"
            return false
        }
        guard bMin < eMin else {
            windowHint = "结束时间（\(hm(eMin))）早于开始时间（\(hm(bMin))）—— 请把晚的那个填在右边"
            return false
        }

        let span = eMin - bMin
        let norm = "\(hm(bMin))-\(hm(eMin))"

        var set = Store.shared.watchWindows
        guard !set.contains(norm) else {
            windowHint = "\(norm) 这个时段已经有了"
            return false
        }
        // 与已有区间重叠：只记录，不拦（重叠合法，扫描按并集）
        let overlap = set.first { w in
            let p = w.components(separatedBy: "-")
            guard p.count == 2,
                  let a = WatchWindow.toMin(p[0].trimmingCharacters(in: .whitespaces)),
                  let b = WatchWindow.toMin(p[1].trimmingCharacters(in: .whitespaces)) else { return false }
            return !(eMin <= a || bMin >= b)
        }

        set.insert(norm)
        Haptic.success()
        Store.shared.watchWindows = set
        Store.shared.watchPlanDate = ""   // 手动改过 = 不再跟着课表自动变

        if let ov = overlap {
            windowHint = "已添加 \(norm)（和 \(ov) 有重叠，扫描时按并集处理）"
        } else if span > 4 * 60 {
            windowHint = "已添加 \(norm) —— 这一段有 \(span / 60) 小时 \(span % 60) 分，跨度越大越耗电、也越容易被平台注意"
        } else if set.count >= 6 {
            windowHint = "已添加 \(norm)。现在有 \(set.count) 个时段了 —— 时段越多，全天处于活跃状态的窗口越长，建议控制在 4–5 个以内"
        }
        return true
    }

    private func hm(_ min: Int) -> String {
        String(format: "%02d:%02d", min / 60, min % 60)
    }

    func removeWindow(_ text: String) {
        var set = Store.shared.watchWindows
        set.remove(text)
        Store.shared.watchWindows = set
        Store.shared.watchPlanDate = ""
    }

    func clearWindowHint() { windowHint = "" }

    func planWindowsFromTimetable() {
        let week = MissGuard.currentWeek(termStartMs: Store.shared.termStartMs,
                                        manualWeek: Store.shared.timetableWeek)
        let slots = TimetableWindows.today(courses: jwCourses,
                                           weekday: MissGuard.weekday(),
                                           week: week,
                                           summer: Store.shared.summerTime)
        Store.shared.watchWindows = TimetableWindows.toWatchWindows(slots)
        Store.shared.watchPlanDate = Store.todayTag()
        slotPlanShowing = false
    }

    func requestWindowMode() { slotPlanShowing = true }

    /// 跨天重算：只在"上次是按课表生成的"前提下才动，用户手填过就绝不覆盖。
    /// 对应 Android 的 refreshTimetableWindowsIfNeeded。
    func refreshTimetableWindowsIfNeeded() {
        guard !Store.shared.watchPlanDate.isEmpty else { return }
        guard Store.shared.watchPlanDate != Store.todayTag() else { return }
        ensureWindowsForToday()
    }

    /// 首次进入「按时段」模式、或跨天时，按今天课表生成时段。
    /// 对应 Android MainViewModel.ensureWindowsForToday：
    ///  · 没有课表 → 什么都不做（别把用户已有的时段清掉）
    ///  · 今天算不出任何课时段 → 也什么都不做（保留旧时段，宁可多扫）
    ///  · 只有算出了新时段才写盘，并记下生成日期
    func ensureWindowsForToday() {
        let courses = MissGuard.coursesFromCache(Store.shared.jwCache)
        if courses.isEmpty { return }

        let week = MissGuard.currentWeek(termStartMs: Store.shared.termStartMs,
                                        manualWeek: Store.shared.timetableWeek)
        let slots = TimetableWindows.today(courses: courses,
                                           weekday: MissGuard.weekday(),
                                           week: week,
                                           summer: Store.shared.summerTime)
        if slots.isEmpty { return }

        Store.shared.watchWindows = TimetableWindows.toWatchWindows(slots)
        Store.shared.watchPlanDate = Store.todayTag()
    }

    // ==================== 教务 ====================
    func loadCachedTimetable() {
        jwCourses = MissGuard.coursesFromCache(Store.shared.jwCache)
    }

    func fetchCaptcha() async {
        jwLoading = true
        jwCaptcha = await JwAPI.captcha()
        jwLoading = false
        jwCode = ""
    }

    func loginJw() async {
        guard let cap = jwCaptcha else { jwError = "请先获取验证码"; return }
        let u = Store.shared.jwUser
        guard !u.isEmpty else { jwError = "请填写教务学号"; return }
        let p = Store.shared.jwPassword
        guard !p.isEmpty else { jwError = "请填写教务密码"; return }
        guard !jwCode.isEmpty else { jwError = "请填写验证码"; return }

        jwLoading = true
        jwError = ""
        if let err = await JwAPI.login(user: u, pass: p, code: jwCode, uuid: cap.uuid) {
            // ★ 带诊断信息：真机失败时用户能截图给我，直接看到卡在哪一步
            let diag = JwAPI.jwDiag
            jwError = diag.isEmpty ? err : "\(err)\n[诊断] \(diag)"
            jwLoading = false
            await fetchCaptcha()
            return
        }
        let (list, msg) = await JwAPI.timetable()
        jwLoading = false
        if let list {
            jwCourses = list
            saveTimetable(list)
            jwError = ""
        } else {
            jwError = msg
        }
    }

    /// 已登录过教务（有课程缓存）时只同步课表，不再要验证码
    func syncTimetable() async {
        jwLoading = true
        jwError = ""
        let (list, msg) = await JwAPI.timetable()
        jwLoading = false
        if let list {
            jwCourses = list
            saveTimetable(list)
        } else {
            jwError = msg
        }
    }

    private func saveTimetable(_ list: [JwAPI.Course]) {
        let arr: [[String: Any]] = list.map { c in
            ["name": c.name, "weekday": c.weekday, "start": c.startSection,
             "end": c.endSection, "week": c.weekText,
             "teacher": c.teacher, "room": c.room]
        }
        if let d = try? JSONSerialization.data(withJSONObject: arr),
           let s = String(data: d, encoding: .utf8) {
            Store.shared.jwCache = s
            Store.shared.jwCacheAt = Int64(Date().timeIntervalSince1970 * 1000)
        }
    }

    // ==================== 今日课 ====================
    /// 今日课程行 —— 三种状态，对应 Android TodayCard 的 SIGNED/PENDING/PAST
    struct TodayRow: Identifiable {
        enum State {
            case signed, pending, past
            var label: String {
                switch self {
                case .signed: return "已签"
                case .pending: return "待签"
                case .past: return "已过"
                }
            }
        }
        var id: String { "\(course.name)|\(course.startSection)" }
        var course: JwAPI.Course
        var span: String
        var state: State
        var isNext: Bool
    }

    /// 对应 Android TodayCard.buildTodayCard()：
    /// - 课表为空 → 空数组（整卡不渲染）
    /// - 周次未知（week<=0）→ 空数组（不在没设开学日时摆"今天的课"）
    /// - 已签 = signedSectionKeys 分到本节；待签 = 窗口还没结束；已过 = 窗口已结束
    /// ★ 「已过」不等于「漏签」—— 那是 MissGuard 的职责，这张卡只说三态事实。
    func todayCourses() -> [TodayRow] {
        let courses = MissGuard.coursesFromCache(Store.shared.jwCache)
        if courses.isEmpty { return [] }
        let week = MissGuard.currentWeek(termStartMs: Store.shared.termStartMs,
                                        manualWeek: Store.shared.timetableWeek)
        if week <= 0 { return [] }

        let wd = MissGuard.weekday()
        let nowMin = MissGuard.minuteOfDay()
        let summer = Store.shared.summerTime

        let today = courses
            .filter { $0.weekday == wd && !$0.name.isEmpty }
            .filter { MissGuard.matchWeek($0.weekText, week) }
            .sorted {
                (JwAPI.majorSection($0.startSection), $0.startSection, $0.name)
                    < (JwAPI.majorSection($1.startSection), $1.startSection, $1.name)
            }

        let keys = MissGuard.signedSectionKeys(courses: today,
                                              signedOk: Store.shared.signedOkCoursesToday())

        var rows: [TodayRow] = []
        var nextIdx = -1
        for (i, c) in today.enumerated() {
            let win = MissGuard.windowOf(c, summer: summer)
            let span: String
            if let w = win {
                span = "\(MissGuard.hm(w.0))-\(MissGuard.hm(w.1))"
            } else {
                span = JwAPI.sectionTime(c.startSection, summer: summer)
            }
            let state: TodayRow.State
            if keys.contains("\(c.name.trimmingCharacters(in: .whitespaces))|\(c.startSection)") {
                state = .signed
            } else if win == nil {
                state = .past
            } else if nowMin <= win!.1 {
                state = .pending
            } else {
                state = .past
            }
            if nextIdx < 0, let w = win, nowMin <= w.1 { nextIdx = i }
            rows.append(TodayRow(course: c, span: span, state: state, isNext: nextIdx == i))
        }
        return rows
    }

    /// "下一节 08:20 高等数学"（对应 Android nextText）
    func nextCourseText(_ rows: [TodayRow]) -> String {
        guard let r = rows.first(where: { $0.isNext }) else { return "" }
        let at = MissGuard.windowOf(r.course, summer: Store.shared.summerTime)
            .map { MissGuard.hm($0.0) } ?? ""
        return at.isEmpty ? "下一节 \(r.course.name)" : "下一节 \(at) \(r.course.name)"
    }

    /// 对应 Android TimetableReady.noClassToday()：
    /// 课表为空、或周次未知（week<=0）时一律返回 false —— 由就绪引导条去说"还没同步/还没设周"，
    /// 不在这里混着说。只有"知道第几周、且今天确实一节课都算不出来"才是 true。
    func noClassToday() -> Bool {
        let courses = MissGuard.coursesFromCache(Store.shared.jwCache)
        if courses.isEmpty { return false }
        let week = MissGuard.currentWeek(termStartMs: Store.shared.termStartMs,
                                        manualWeek: Store.shared.timetableWeek)
        if week <= 0 { return false }
        return TimetableWindows.today(courses: courses,
                                      weekday: MissGuard.weekday(),
                                      week: week,
                                      summer: Store.shared.summerTime).isEmpty
    }
}
