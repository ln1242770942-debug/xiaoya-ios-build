import Foundation
import UserNotifications

/// 全局事件总线（对应 AppBuses.kt）
final class SessionBus {
    static let shared = SessionBus()
    var handlers: [(String) -> Void] = []
    func fire(_ msg: String) { handlers.forEach { $0(msg) } }
}

/// 实时状态快照（对应 LiveState.kt）
struct LiveSnapshot {
    var beat: Int64 = 0
    var runningNow: Bool = false
    var stale: Bool = false
    var neverScanned: Bool = false
    var pendingDead: Bool = false
    var blocked: Bool = false
}

enum LiveState {
    /// 被杀阈值 3 分钟。全项目只此一个定义（对应 Android LiveState.DEAD_MS）
    static let DEAD_MS: Int64 = 3 * 60_000
    /// 一"轮"的有效期：超过 90 秒没跑完一轮，就不算正在跑
    static let RUNNING_WINDOW_MS: Int64 = 90_000

    static var tickListeners: [() -> Void] = []

    /// 对应 Android LiveState.snapshot —— 四个态必须互斥且完整。
    /// ★ 关键：runningNow 只看心跳新鲜度，不再依赖 monitorOn；
    ///   stale / neverScanned / pendingDead 才乘 monitorOn。
    static func snapshot(monitorOn: Bool, now: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> LiveSnapshot {
        var s = LiveSnapshot()
        let beat = Store.shared.lastHeartbeatAt
        s.beat = beat
        s.blocked = Store.shared.sessionExpired

        s.runningNow = beat > 0 && now - beat < RUNNING_WINDOW_MS
        s.stale = monitorOn && !s.runningNow && beat > 0 && now - beat >= DEAD_MS
        s.neverScanned = monitorOn && beat <= 0
        s.pendingDead = monitorOn && !s.runningNow && beat > 0 && now - beat < DEAD_MS
        return s
    }

    static func markTick() { tickListeners.forEach { $0() } }
}

enum NotifState {
    /// ★ 由 App 启动时真实查询一次系统授权状态写入，不再是硬编码 true。
    /// 之前硬编码 true 会让三格永远绿着写「已开」，而通知一条都弹不出来。
    static var granted: Bool = false
    /// iOS 没有"渠道"概念，保留这个字段是为了和 Android 判定结构一致
    static var channelOff: Bool = false
    /// 能收到 = 应用级允许
    static var deliverable: Bool { granted && !channelOff }

    /// 查询系统当前授权状态
    static func refresh() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        let ok: Bool
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: ok = true
        default: ok = false
        }
        await MainActor.run { granted = ok }
    }

    /// 首次启动申请授权
    static func requestIfNeeded() async {
        // ★ CI 截图模式直接跳过：iOS 17+ 的 `simctl privacy grant notifications`
        //   已不再生效，系统弹框会盖住截图（v1.1.0 截图里被挡过一次）。
        if Demo.ciMode { await refresh(); return }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
        await refresh()
    }
}

enum TimeText {
    /// 时间戳 ≤ 0（从未发生过）时的说法
    static let NEVER = "还没开始"

    /// 核心分档：把"多久之前"格式化成一句口语。负数按 0 处理。
    static func format(_ seconds: Int64) -> String {
        let s = max(seconds, 0)
        if s < 60 { return "\(s) 秒前" }
        if s < 3600 { return "\(s / 60) 分钟前" }
        if s < 86400 { return "\(s / 3600) 小时前" }
        return "\(s / 86400) 天前"
    }

    /// 传时间戳：未开始（≤0）时给 NEVER
    static func since(_ at: Int64, now: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> String {
        at <= 0 ? NEVER : format((now - at) / 1000)
    }

    /// 传已经算好的差值（毫秒）
    static func ago(_ ms: Int64) -> String { format(ms / 1000) }

    /// 绝对时刻 HH:mm:ss；at ≤ 0 给 "—"
    static func clock(_ at: Int64) -> String {
        if at <= 0 { return "—" }
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: Date(timeIntervalSince1970: Double(at) / 1000))
    }

    static func hm(_ ms: Int64) -> String {
        if ms <= 0 { return "—" }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }
}


// ============================================================
//  签到引擎（对应 SignEngine.kt）
// ============================================================
actor SignEngine {

    struct ScanResult {
        var outcomes: [ScanOutcome] = []
        var error: String? = nil
    }

    private let roundBudgetMs: Int64 = 45_000

    func scanOnce(onStep: @escaping (String) -> Void) async -> ScanResult {
        var results: [ScanOutcome] = []
        guard Store.shared.loggedIn else { return ScanResult(outcomes: [], error: "未登录") }

        let courses = await NxAPI.courses()
        guard !courses.isEmpty else {
            return ScanResult(outcomes: [], error: "课程列表为空，可能登录已失效")
        }

        let enabled = Store.shared.enabledGroups
        let targets = enabled.isEmpty ? courses : courses.filter { enabled.contains($0.groupId) }
        var signed = Store.shared.signedIds()
        var failed = 0
        let roundStart = Int64(Date().timeIntervalSince1970 * 1000)
        var timedOut = false

        for (idx, course) in targets.enumerated() {
            if Int64(Date().timeIntervalSince1970 * 1000) - roundStart > roundBudgetMs {
                timedOut = true
                break
            }
            onStep("检查 \(idx + 1)/\(targets.count) \(course.name)")

            guard let open = await NxAPI.openCourse(groupId: course.groupId) else {
                failed += 1
                continue
            }
            let courseId = open.courseId
            if courseId.isEmpty { continue }
            guard let running = open.signingRegister.max(by: { $0.createdAt < $1.createdAt }) else { continue }
            if signed.contains(running.id) { continue }

            onStep("发现签到 · \(course.name)")
            Store.shared.putRecentCourseId(course.groupId, courseId)

            let outcome: ScanOutcome
            switch running.signInType {
            case 1:
                outcome = await signQr(course.name, course.groupId, courseId, running)
            case 2:
                outcome = await signOneClick(course.name, course.groupId, courseId)
            case 3:
                outcome = ScanOutcome(course: course.name, action: "定位签到",
                                      ok: false, detail: "定位签到需本人在教室，已跳过")
            default:
                outcome = ScanOutcome(course: course.name, action: "未知类型",
                                      ok: false, detail: "sign_in_type=\(running.signInType)")
            }

            if outcome.ok {
                Store.shared.markSigned(running.id)
                signed.insert(running.id)
            }
            Store.shared.addLog(LogItem(ts: Int64(Date().timeIntervalSince1970 * 1000),
                                        course: outcome.course, action: outcome.action,
                                        ok: outcome.ok, detail: outcome.detail))
            results.append(outcome)
        }

        var err: String? = nil
        if !targets.isEmpty && failed == targets.count {
            err = "全部 \(targets.count) 门课查询失败，可能是网络或登录问题"
        } else if timedOut {
            err = "本轮扫描超时（网络较慢），正在重试"
        }
        return ScanResult(outcomes: results, error: err)
    }

    private func signQr(_ courseName: String, _ groupId: String, _ courseId: String,
                        _ reg: NxAPI.Register) async -> ScanOutcome {
        var last = ""
        for _ in 1...2 {
            var code = await NxAPI.freshCode(groupId: groupId, courseId: courseId, registerId: reg.id)
            if code.isEmpty { code = reg.code }
            if code.isEmpty {
                last = "取不到签到码（可能已关闭）"
                continue
            }
            let r = await NxAPI.signByCode(groupId: groupId, courseId: courseId, code: code, checkType: 1)
            if r.ok {
                return ScanOutcome(course: courseName, action: "二维码签到", ok: true,
                                   detail: "签到成功（码 \(code)）")
            }
            last = r.msg.isEmpty ? "code=\(r.code)" : r.msg
            if r.code == 50010 || last.contains("closed") {
                return ScanOutcome(course: courseName, action: "二维码签到", ok: false, detail: "签到已关闭")
            }
            if last.contains("不允许") {
                return ScanOutcome(course: courseName, action: "二维码签到", ok: false, detail: last)
            }
            // ★ 关键：服务端重复签到返回的是**英文** "You've already register"，
            //   原来只判中文「已签到」，于是这条被当成失败 → 每 5 秒重试一次，
            //   日志刷屏、还持续打学校接口（真机上就是这么刷出来的）。
            //   已经签过就是成功，不该再重试。
            let lower = last.lowercased()
            let already = last.contains("已签到")
                || r.code == 3003112
                || lower.contains("already register")
                || lower.contains("already signed")
                || lower.contains("have signed")
            if already {
                return ScanOutcome(course: courseName, action: "二维码签到", ok: true, detail: "已签到过")
            }
            if r.code == 3003111 || last.contains("过期") {
                try? await Task.sleep(nanoseconds: 500_000_000)
                continue
            }
            try? await Task.sleep(nanoseconds: 400_000_000)
        }
        return ScanOutcome(course: courseName, action: "二维码签到", ok: false, detail: last)
    }

    private func signOneClick(_ courseName: String, _ groupId: String, _ courseId: String) async -> ScanOutcome {
        for ct in [7, 6] {
            let r = await NxAPI.oneClick(groupId: groupId, courseId: courseId, checkType: ct)
            if r.ok {
                return ScanOutcome(course: courseName, action: "一键签到", ok: true,
                                   detail: "签到成功（check_type=\(ct)）")
            }
            if r.code == 50010 {
                return ScanOutcome(course: courseName, action: "一键签到", ok: false, detail: "签到已关闭")
            }
        }
        return ScanOutcome(course: courseName, action: "一键签到", ok: false, detail: "一键签到失败")
    }
}
