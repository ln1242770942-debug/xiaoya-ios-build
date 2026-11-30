import Foundation
import UserNotifications
import UIKit

// ============================================================
//  通知中心 —— 前台横幅 + 震动
//
//  为什么之前签到成功没弹窗：
//    没实现 UNUserNotificationCenterDelegate。iOS 默认行为是
//    **App 在前台时不显示通知**，所以用户正看着 App 反而什么都收不到。
//    这是 iOS 的默认策略，必须显式实现 willPresent 才会弹。
// ============================================================
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {

    static let shared = Notifier()

    /// 应用内顶部提示（系统横幅在 App 前台只停 3 秒且样式不可控，
    /// 这里额外给一条自己画的，可带颜色、带停留时长）
    static let bannerEvent = Notification.Name("xiaoya.inAppBanner")

    func install() {
        UNUserNotificationCenter.current().delegate = self
    }

    // MARK: - 前台也显示横幅
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // .banner 顶部横幅 / .list 通知中心里留一条 / .sound 声音
        completionHandler([.banner, .list, .sound])
    }

    // MARK: - 点了通知
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        completionHandler()
    }

    // MARK: - 发送

    enum Kind {
        case success, warn, fail
        var sound: UNNotificationSound { .default }

        var haptic: () -> Void {
            switch self {
            case .success: return Haptic.success
            case .warn: return Haptic.warning
            case .fail: return Haptic.error
            }
        }

        var accent: UIColor {
            switch self {
            case .success: return UIColor(red: 0.55, green: 0.77, blue: 1.0, alpha: 1)
            case .warn: return UIColor(red: 0.91, green: 0.70, blue: 0.42, alpha: 1)
            case .fail: return UIColor(red: 0.95, green: 0.44, blue: 0.39, alpha: 1)
            }
        }
    }

    /// 发一条通知：系统横幅 + 声音 + 震动 + 应用内提示条
    func post(title: String, body: String, kind: Kind, quiet: Bool = false) {
        // 1) 震动（即使免打扰也震，除非用户关了静音震动）
        if !quiet {
            kind.haptic()
        }

        // 2) 系统通知（App 在后台时靠它；前台靠上面的 willPresent）
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        if !quiet { c.sound = kind.sound }
        let req = UNNotificationRequest(
            identifier: "xiaoya.\(UUID().uuidString)",
            content: c, trigger: nil
        )
        UNUserNotificationCenter.current().add(req)

        // 3) 应用内提示条（前台时更可控）
        if !quiet {
            NotificationCenter.default.post(
                name: Self.bannerEvent,
                object: nil,
                userInfo: ["title": title, "body": body, "kind": kind]
            )
        }
    }
}

// 让 Kind 能塞进 userInfo
extension Notifier.Kind: @unchecked Sendable {}
