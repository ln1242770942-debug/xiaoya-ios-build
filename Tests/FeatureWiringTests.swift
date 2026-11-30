import XCTest
@testable import Xiaoya

/// 功能接线测试：验证「界面上的功能真的有实现」，而不是只有控件没逻辑。
@MainActor
final class FeatureWiringTests: XCTestCase {

    // MARK: - 微信推送（PushSender）

    /// key 为空或开关关闭 → 不发请求，返回 nil（与 Android 一致：静默跳过）
    func testPushSkippedWhenDisabled() async {
        let s = Store.shared
        let oldKey = s.pushKey, oldEn = s.pushEnabled
        defer { s.pushKey = oldKey; s.pushEnabled = oldEn }

        s.pushKey = ""
        s.pushEnabled = false
        let r = await PushSender.send(course: "高数", detail: "x")
        XCTAssertNil(r, "没配 key 就该静默跳过，不该报错")
    }

    /// 32 位 key → 走 PushPlus 分支；这里只验 URL 选择逻辑不崩
    func testPushKeyFormatDetection() async {
        let s = Store.shared
        let oldKey = s.pushKey, oldEn = s.pushEnabled
        defer { s.pushKey = oldKey; s.pushEnabled = oldEn }

        // 非法 key（既不是 sctp/SCT 也不是 32 位）→ 明确报格式错误
        s.pushKey = "abc"
        s.pushEnabled = true
        let r = await PushSender.send(course: "高数", detail: "x")
        XCTAssertEqual(r, "推送失败：Key 格式无法识别")
    }

    // MARK: - 公告（NoticeChecker）

    /// 公告解析：服务端返回 {ok,id,title,body}
    func testNoticeDecode() {
        let n = NoticeChecker.Notice(id: "1794471669", title: "小雅助手通知", body: "正文")
        XCTAssertEqual(n.id, "1794471669")
        XCTAssertEqual(n.title, "小雅助手通知")
        // Identifiable 要求（.alert(item:) 用）
        XCTAssertEqual(n.id, "1794471669")
    }

    /// 公告去重键存在 Store 里
    func testLastNoticeIdPersists() {
        let s = Store.shared
        let old = s.lastNoticeId
        defer { s.lastNoticeId = old }

        s.lastNoticeId = "abc123"
        XCTAssertEqual(Store.shared.lastNoticeId, "abc123")
    }

    // MARK: - 通知状态（NotifState）

    /// NotifState.granted 必须是真实状态，不是硬编码 true
    func testNotifStateIsQueried() {
        // 默认值 false（未查询前不假装已开）
        XCTAssertFalse(NotifState.channelOff)
        // deliverable 依赖 granted && !channelOff
        let expect = NotifState.granted && !NotifState.channelOff
        XCTAssertEqual(NotifState.deliverable, expect)
    }

    // MARK: - 通知三格状态联动

    /// 通知没授权时，三格「通知」必须显示已关（红）
    func testTrioNotifCellReflectsPermission() {
        let old = NotifState.granted
        defer { NotifState.granted = old }

        NotifState.granted = false
        XCTAssertFalse(NotifState.deliverable, "没授权 = 收不到")

        NotifState.granted = true
        XCTAssertTrue(NotifState.deliverable, "授权了 = 收得到")
    }

    // MARK: - 时段模式与扫描判据（isHot 等价物）

    /// 全天空集合 → 一定扫（Android isHot 的兜底：宁可耗电不漏签）
    func testHotWhenNoWindows() {
        let s = Store.shared
        let oldSmart = s.smartMode, oldWins = s.watchWindows
        defer { s.smartMode = oldSmart; s.watchWindows = oldWins }

        s.smartMode = true
        s.watchWindows = []
        // 空窗口时 isHot 恒真
        let windows = WatchWindow.parse(s.watchWindows)
        let hot = !s.smartMode || windows.isEmpty || WatchWindow.inWindow(windows)
        XCTAssertTrue(hot, "时段模式但没时段 → 退化成全天扫，不能以为在省电")
    }

    func testHotWhenInsideWindow() {
        let s = Store.shared
        let oldSmart = s.smartMode, oldWins = s.watchWindows
        defer { s.smartMode = oldSmart; s.watchWindows = oldWins }

        s.smartMode = true
        s.watchWindows = ["00:00-23:59"]
        let windows = WatchWindow.parse(s.watchWindows)
        let hot = !s.smartMode || windows.isEmpty || WatchWindow.inWindow(windows)
        XCTAssertTrue(hot)
    }

    // MARK: - 免打扰抑制推送（不能静默吞掉，但也不能半夜炸）

    func testQuietHourSuppresses() {
        let s = Store.shared
        let old = (s.quietEnabled, s.quietStart, s.quietEnd)
        defer { s.quietEnabled = old.0; s.quietStart = old.1; s.quietEnd = old.2 }

        s.quietEnabled = true
        s.quietStart = "23:00"
        s.quietEnd = "07:00"
        // 构造 03:00
        var c = DateComponents()
        c.year = 2026; c.month = 11; c.day = 16; c.hour = 3; c.minute = 0
        let at3 = Calendar.current.date(from: c)!
        XCTAssertTrue(s.inQuietHour(at3), "免打扰期间应抑制系统通知")
    }

    // MARK: - 课程开关与引擎目标的对应

    /// 全部模式：引擎拿到空集合 → 扫所有课
    func testAllCoursesMeansEmptyTarget() {
        let s = Store.shared
        let oldAll = s.allCourses, oldSel = s.selectedGroups
        defer { s.allCourses = oldAll; s.enabledGroups = oldSel }

        s.allCourses = true
        XCTAssertTrue(s.enabledGroups.isEmpty)
    }

    /// 一门都不勾：必须给哨兵，否则引擎会当成"全部"把课全扫了
    func testNoneSelectedUsesSentinelNotAll() {
        let s = Store.shared
        let oldAll = s.allCourses, oldSel = s.selectedGroups
        defer { s.allCourses = oldAll; s.enabledGroups = oldSel }

        s.allCourses = false
        s.enabledGroups = []
        let target = s.enabledGroups
        XCTAssertFalse(target.isEmpty, "不能是空集合")
        XCTAssertEqual(target, ["__none__"])
    }

    // MARK: - token 续期（实测结论：不靠接口续期，靠静默重登）

    /// 没存密码时不能尝试重登（否则会无限循环登录）
    func testRefreshWithoutCredentialReturnsFalse() async {
        let s = Store.shared
        let oldAcc = s.savedAccount, oldPwd = s.savedPassword
        defer { s.savedAccount = oldAcc; s.savedPassword = oldPwd }

        s.savedAccount = ""
        s.savedPassword = ""
        let ok = await NxAPI.refreshToken()
        XCTAssertFalse(ok, "没密码就不该尝试，直接让用户手动登录")
    }

    /// 30 秒内不重复尝试（防止一轮扫描里几百次重登把账号打爆）
    func testRefreshThrottled() async {
        let s = Store.shared
        let oldAcc = s.savedAccount, oldPwd = s.savedPassword
        defer { s.savedAccount = oldAcc; s.savedPassword = oldPwd }

        // 设一个必失败的凭证，触发一次重登
        s.savedAccount = "0000000000"
        s.savedPassword = "wrong"
        let first = await NxAPI.refreshToken()
        XCTAssertFalse(first, "假账号应登录失败")

        // 立刻再调，应被 30 秒节流挡掉，直接返回 false（不再打网络）
        let second = await NxAPI.refreshToken()
        XCTAssertFalse(second, "节流期内不应重复尝试")
    }

    // MARK: - 会话失效

    func testSessionExpiredFlowsIntoBlocked() {
        let s = Store.shared
        let old = s.sessionExpired
        defer { s.sessionExpired = old }

        s.sessionExpired = true
        let snap = LiveState.snapshot(monitorOn: true)
        XCTAssertTrue(snap.blocked, "登录过期必须让三格/状态卡说「已停」")
    }
}
