import Foundation
import UserNotifications

/// 作业预警：倒计时文案 + 本地通知排期。
///
/// 为什么不用平台返回的 `score_deadline_left`：
///   那是服务端按请求那一刻算好的「15天」，缓存后隔天就不准，
///   雨课堂 App 的「剩余时间」bug 就出在这一层。
///   这里只认绝对时间戳 `score_deadline_ts`，每次显示时用本地时钟现算。
enum HomeworkBoard {

    // MARK: - 文案

    /// "还剩 15 天 3 小时" / "还剩 3 小时 12 分" / "已截止"
    static func left(_ deadlineMs: Int64,
                     now: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> String {
        let diff = deadlineMs - now
        guard diff > 0 else { return "已截止" }
        let sec = diff / 1000
        let d = sec / 86_400
        let h = (sec % 86_400) / 3_600
        let m = (sec % 3_600) / 60
        if d > 0 { return "还剩 \(d) 天 \(h) 小时" }
        if h > 0 { return "还剩 \(h) 小时 \(m) 分" }
        if m > 0 { return "还剩 \(m) 分钟" }
        return "还剩 \(max(sec, 1)) 秒"
    }

    /// "12-15 23:59"
    static func deadlineText(_ ms: Int64) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "MM-dd HH:mm"
        return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    /// 0=正常(>3天) 1=临近(≤3天) 2=紧急(≤24小时) 3=已截止
    static func urgency(_ deadlineMs: Int64,
                        now: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> Int {
        let diff = deadlineMs - now
        if diff <= 0 { return 3 }
        if diff <= 24 * 3_600_000 { return 2 }
        if diff <= 3 * 86_400_000 { return 1 }
        return 0
    }

    // MARK: - 本地通知

    /// 为每条作业排 4 个提醒点：3 天 / 1 天 / 3 小时 / 30 分钟前。
    /// 每次刷新先清掉旧的 `yt_hw_` 前缀通知，避免作业交完/改期后还在提醒。
    static func scheduleAlerts(_ items: [YuketangAPI.Homework]) {
        guard !Demo.enabled, !Demo.ciMode else { return }
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let old = pending.map(\.identifier).filter { $0.hasPrefix("yt_hw_") }
            if !old.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: old)
            }
            let now = Date().timeIntervalSince1970
            let points: [(tag: String, seconds: TimeInterval, phrase: String)] = [
                ("3d", 3 * 86_400, "还有 3 天"),
                ("1d", 86_400, "还有 1 天"),
                ("3h", 3 * 3_600, "还有 3 小时"),
                ("30m", 1_800, "还有 30 分钟"),
            ]
            for item in items {
                let fireBase = Double(item.deadlineMs) / 1000
                for p in points {
                    let delta = fireBase - p.seconds - now
                    guard delta > 60 else { continue }
                    let content = UNMutableNotificationContent()
                    content.title = "作业快截止了 · \(item.courseName)"
                    content.body = "《\(item.title)》\(p.phrase)（\(deadlineText(item.deadlineMs)) 截止）"
                    content.sound = .default
                    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delta, repeats: false)
                    let id = "yt_hw_\(item.classroomId)_\(item.leafId)_\(p.tag)"
                    center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
                }
            }
        }
    }

    /// 小雅（星火慕课）作业提醒：同样是 3 天 / 1 天 / 3 小时 / 30 分钟四个节点。
    static func scheduleNxAlerts(_ items: [NxAPI.NxTask]) {
        guard !Demo.enabled, !Demo.ciMode else { return }
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let old = pending.map(\.identifier).filter { $0.hasPrefix("nx_hw_") }
            if !old.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: old)
            }
            let now = Date().timeIntervalSince1970
            let points: [(tag: String, seconds: TimeInterval, phrase: String)] = [
                ("3d", 3 * 86_400, "还有 3 天"),
                ("1d", 86_400, "还有 1 天"),
                ("3h", 3 * 3_600, "还有 3 小时"),
                ("30m", 1_800, "还有 30 分钟"),
            ]
            for item in items {
                let fireBase = Double(item.endMs) / 1000
                for p in points {
                    let delta = fireBase - p.seconds - now
                    guard delta > 60 else { continue }
                    let content = UNMutableNotificationContent()
                    content.title = "小雅作业快截止了 · \(item.courseName)"
                    content.body = "《\(item.title)》\(p.phrase)（\(deadlineText(item.endMs)) 截止）"
                    content.sound = .default
                    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delta, repeats: false)
                    let id = "nx_hw_\(item.groupId)_\(item.id)_\(p.tag)"
                    center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
                }
            }
        }
    }

    /// 正在倒计时的最近一条（用于首页/横幅提示）
    static func nearest(_ items: [YuketangAPI.Homework]) -> YuketangAPI.Homework? {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        return items.filter { $0.deadlineMs > now }.min { $0.deadlineMs < $1.deadlineMs }
    }
}