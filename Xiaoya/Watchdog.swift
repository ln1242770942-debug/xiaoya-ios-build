import Foundation
import UserNotifications

// ============================================================
//  值守看门狗 —— 对应 Android Watchdog.kt
//
//  iOS 与 Android 的差别（重要，如实说明）：
//   Android 用 AlarmManager.setInexactRepeating 每 30 分钟检查一次心跳，
//   进程被杀也能响。iOS **没有等价物**：进程被挂起/杀死后，
//   只有系统愿意给 BGAppRefreshTask 时才能跑（时间不可控）。
//
//   所以 iOS 版的做法是：
//    ① 每次进入后台前，按"下次该检查的时刻"排一条本地通知（这个可靠）
//    ② 回到前台时立刻补查一次心跳，陈旧就提示
//   ——不假装能做到 Android 那种后台常驻检查。
// ============================================================
@MainActor
enum Watchdog {

    /// 心跳超过这个时长没更新 → 判定"服务已经不在跑了"
    /// Android 用 10 分钟（比 LiveState.DEAD_MS 宽松），这里沿用同一量级
    static let STALE_MS: Int64 = 10 * 60_000

    static let notifId = "xiaoya.watchdog.stale"

    /// 回前台时补查：心跳陈旧且开关还开着 → 说明监控实际已停
    static func checkOnForeground(monitorOn: Bool) -> Bool {
        guard monitorOn else { return false }
        let beat = Store.shared.lastHeartbeatAt
        guard beat > 0 else { return false }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        return now - beat >= STALE_MS
    }

    /// 进后台前：按"预计会陈旧的时间"排一条本地通知
    static func scheduleStaleReminder(monitorOn: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notifId])
        guard monitorOn else { return }

        let beat = Store.shared.lastHeartbeatAt
        guard beat > 0 else { return }

        // 心跳陈旧的那一刻（毫秒）
        let staleAt = beat + STALE_MS
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        guard staleAt > now else {
            // 已经陈旧了，立刻提示
            fireIfAllowed()
            return
        }

        let content = UNMutableNotificationContent()
        content.title = "监控可能已停止"
        content.body = "后台已经很久没有动静了。打开 App 看一眼，需要的话重新开启监控。"
        content.sound = .default

        let interval = Double(staleAt - now) / 1000
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(interval, 60), repeats: false)
        let req = UNNotificationRequest(identifier: notifId, content: content, trigger: trigger)
        center.add(req)
    }

    /// 回到前台、确认服务真停了 → 立刻提示一次
    static func notifyIfStale(monitorOn: Bool) {
        guard checkOnForeground(monitorOn: monitorOn) else { return }
        fireIfAllowed()
    }

    static func cancel() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [notifId])
    }

    private static func fireIfAllowed() {
        let content = UNMutableNotificationContent()
        content.title = "监控可能已停止"
        content.body = "后台已经很久没有动静了。打开 App 看一眼，需要的话重新开启监控。"
        content.sound = .default
        let req = UNNotificationRequest(identifier: notifId + "\(Int(Date().timeIntervalSince1970))",
                                        content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }
}
