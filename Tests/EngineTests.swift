import XCTest
@testable import Xiaoya

/// 引擎纯逻辑回归 —— 对照 Android 端 TimetableWindows / MissGuard / WatchWindow 的既有语义。
final class EngineTests: XCTestCase {

    // MARK: - 周次解析（MissGuard.matchWeek）

    func testWeekSimpleRange() {
        XCTAssertTrue(MissGuard.matchWeek("1-16周", 1))
        XCTAssertTrue(MissGuard.matchWeek("1-16周", 16))
        XCTAssertFalse(MissGuard.matchWeek("1-16周", 17))
    }

    func testWeekCommaList() {
        XCTAssertTrue(MissGuard.matchWeek("1-8,10-16周", 10))
        XCTAssertFalse(MissGuard.matchWeek("1-8,10-16周", 9))
    }

    func testWeekSpaceList() {
        // 教务常见写法：1 2 3 4 5 —— 空格即列表分隔
        XCTAssertTrue(MissGuard.matchWeek("1 2 3 4 5", 3))
        XCTAssertFalse(MissGuard.matchWeek("1 2 3 4 5", 6))
    }

    func testWeekOddOnly() {
        XCTAssertTrue(MissGuard.matchWeek("1-16周(单)", 3))
        XCTAssertFalse(MissGuard.matchWeek("1-16周(单)", 4))
    }

    func testWeekEvenOnly() {
        XCTAssertTrue(MissGuard.matchWeek("2-16周(双)", 4))
        XCTAssertFalse(MissGuard.matchWeek("2-16周(双)", 5))
    }

    /// ★ 段级单双周：`4-6周(双),7-14周` 表示 4-6 只上双周、7-14 每周都上。
    /// Android 有专门的 ux-weekseg-1 修复；第 13 周必须为 true。
    func testWeekSegmentScopedOddEven() {
        XCTAssertTrue(MissGuard.matchWeek("4-6周(双),7-14周", 13),
                      "第13周落在 7-14 段，不该被前半段的「双」一票否决")
        XCTAssertTrue(MissGuard.matchWeek("4-6周(双),7-14周", 6))
        XCTAssertFalse(MissGuard.matchWeek("4-6周(双),7-14周", 5))
    }

    func testWeekConcatFormat() {
        // "0102030405" = 第 1..5 周
        XCTAssertTrue(MissGuard.matchWeek("0102030405", 3))
        XCTAssertFalse(MissGuard.matchWeek("0102030405", 6))
    }

    func testWeekFailOpenOnUnknown() {
        // 整串解析不出周次 → 放行（宁可多扫不漏签）
        XCTAssertTrue(MissGuard.matchWeek("全周", 5))
        XCTAssertTrue(MissGuard.matchWeek("见课表", 5))
    }

    func testWeekEmptyMeansEveryWeek() {
        XCTAssertTrue(MissGuard.matchWeek("", 7))
    }

    func testWeekZeroMeansNoFilter() {
        XCTAssertTrue(MissGuard.matchWeek("1-16周", 0))
    }

    // MARK: - 作息窗口（MissGuard.windowOf）

    func testWindowOfWinter() {
        let c = JwAPI.Course(name: "高数", weekday: 1, startSection: 1, endSection: 2,
                             weekText: "", teacher: "", room: "")
        let w = MissGuard.windowOf(c, summer: false)
        XCTAssertEqual(w?.0, 500)   // 08:20
        XCTAssertEqual(w?.1, 600)   // 10:00
    }

    func testWindowOfMajor3Winter() {
        let c = JwAPI.Course(name: "物理", weekday: 1, startSection: 5, endSection: 6,
                             weekText: "", teacher: "", room: "")
        let w = MissGuard.windowOf(c, summer: false)
        XCTAssertEqual(w?.0, 840)   // 14:00
        XCTAssertEqual(w?.1, 940)   // 15:40
    }

    func testWindowOfMajor3Summer() {
        let c = JwAPI.Course(name: "物理", weekday: 1, startSection: 5, endSection: 6,
                             weekText: "", teacher: "", room: "")
        let w = MissGuard.windowOf(c, summer: true)
        XCTAssertEqual(w?.0, 870)   // 14:30
        XCTAssertEqual(w?.1, 970)   // 16:10
    }

    /// 4 节连上（1-4）必须覆盖到第 2 大节下课 12:00，不能只算到 10:00
    func testWindowOfFourSections() {
        let c = JwAPI.Course(name: "实训", weekday: 1, startSection: 1, endSection: 4,
                             weekText: "", teacher: "", room: "")
        let w = MissGuard.windowOf(c, summer: false)
        XCTAssertEqual(w?.1, 720, "1-4 节应到 12:00（第2大节下课），否则后两节必漏签")
    }

    // MARK: - 时段生成（TimetableWindows.today）

    func testTodayLeadAndTail() {
        let c = JwAPI.Course(name: "高数", weekday: 3, startSection: 1, endSection: 2,
                             weekText: "1-16周", teacher: "", room: "")
        let slots = TimetableWindows.today(courses: [c], weekday: 3, week: 5, summer: false)
        XCTAssertEqual(slots.count, 1)
        // 08:20 - 20 分 = 08:00；10:00 + 5 分 = 10:05
        XCTAssertEqual(slots[0].startMin, 480)
        XCTAssertEqual(slots[0].endMin, 605)
        XCTAssertEqual(slots[0].text, "08:00-10:05")
    }

    func testTodayMergeAdjacent() {
        let a = JwAPI.Course(name: "A", weekday: 3, startSection: 1, endSection: 2,
                             weekText: "", teacher: "", room: "")
        let b = JwAPI.Course(name: "B", weekday: 3, startSection: 3, endSection: 4,
                             weekText: "", teacher: "", room: "")
        let slots = TimetableWindows.today(courses: [a, b], weekday: 3, week: 5, summer: false)
        XCTAssertEqual(slots.count, 1, "相邻时段应合并")
        XCTAssertEqual(slots[0].text, "08:00-12:05")
        XCTAssertEqual(Set(slots[0].courses), ["A", "B"])
    }

    func testTodayWrongWeekdayIgnored() {
        let c = JwAPI.Course(name: "高数", weekday: 1, startSection: 1, endSection: 2,
                             weekText: "", teacher: "", room: "")
        XCTAssertTrue(TimetableWindows.today(courses: [c], weekday: 2, week: 5, summer: false).isEmpty)
    }

    func testTodayWeekFilter() {
        let c = JwAPI.Course(name: "高数", weekday: 1, startSection: 1, endSection: 2,
                             weekText: "1-8周", teacher: "", room: "")
        XCTAssertTrue(TimetableWindows.today(courses: [c], weekday: 1, week: 9, summer: false).isEmpty)
        XCTAssertFalse(TimetableWindows.today(courses: [c], weekday: 1, week: 3, summer: false).isEmpty)
    }

    // MARK: - 值守窗口（WatchWindow）

    func testParseWindow() {
        let w = WatchWindow.parse(["08:00-10:00"])
        XCTAssertEqual(w.count, 1)
        XCTAssertEqual(w[0].startMin, 480)
        XCTAssertEqual(w[0].endMin, 600)
    }

    func testParseCrossMidnight() {
        let w = WatchWindow.parse(["23:00-01:00"])
        XCTAssertEqual(w[0].endMin, 1500, "跨午夜终点要 +24h")
    }

    func testParseInvalidIgnored() {
        XCTAssertTrue(WatchWindow.parse(["25:70-99:99"]).isEmpty)
        XCTAssertTrue(WatchWindow.parse(["garbage"]).isEmpty)
    }

    func testInWindowNow() {
        let w = WatchWindow.parse(["08:00-10:00"])
        let at = Self.date(h: 9, m: 0)
        XCTAssertTrue(WatchWindow.inWindow(w, now: at))
        XCTAssertFalse(WatchWindow.inWindow(w, now: Self.date(h: 11, m: 0)))
    }

    func testInWindowCrossMidnightAfterMidnight() {
        let w = WatchWindow.parse(["23:00-01:00"])
        XCTAssertTrue(WatchWindow.inWindow(w, now: Self.date(h: 0, m: 30)),
                      "跨午夜窗口次日 00:30 应在窗口内")
        XCTAssertFalse(WatchWindow.inWindow(w, now: Self.date(h: 2, m: 0)))
    }

    // MARK: - 漏签判定（MissGuard.misses）

    func testMissWhenWindowPassedAndNotSigned() {
        let c = JwAPI.Course(name: "高数", weekday: 1, startSection: 1, endSection: 2,
                             weekText: "1-16周", teacher: "", room: "")
        // 现在 11:00（660），窗口 10:00 + 5 缓冲 = 605 已过
        let ms = MissGuard.misses(courses: [c], weekday: 1, dateTag: "2026-11-16",
                                  nowMin: 660, summer: false, signedOk: [:],
                                  already: [], week: 5)
        XCTAssertEqual(ms.count, 1)
        XCTAssertEqual(ms[0].course, "高数")
    }

    func testNoMissBeforeBuffer() {
        let c = JwAPI.Course(name: "高数", weekday: 1, startSection: 1, endSection: 2,
                             weekText: "1-16周", teacher: "", room: "")
        // 10:02（602）还在缓冲内（605 才判）
        let ms = MissGuard.misses(courses: [c], weekday: 1, dateTag: "d",
                                  nowMin: 602, summer: false, signedOk: [:],
                                  already: [], week: 5)
        XCTAssertTrue(ms.isEmpty)
    }

    func testNoMissWhenSigned() {
        let c = JwAPI.Course(name: "高数", weekday: 1, startSection: 1, endSection: 2,
                             weekText: "1-16周", teacher: "", room: "")
        let ms = MissGuard.misses(courses: [c], weekday: 1, dateTag: "d",
                                  nowMin: 660, summer: false, signedOk: ["高数": 1],
                                  already: [], week: 5)
        XCTAssertTrue(ms.isEmpty)
    }

    func testNoMissWhenWeekUnknown() {
        let c = JwAPI.Course(name: "高数", weekday: 1, startSection: 1, endSection: 2,
                             weekText: "1-16周", teacher: "", room: "")
        let ms = MissGuard.misses(courses: [c], weekday: 1, dateTag: "d",
                                  nowMin: 660, summer: false, signedOk: [:],
                                  already: [], week: 0)
        XCTAssertTrue(ms.isEmpty, "不知道第几周时不判漏签，避免误报")
    }

    func testNoMissAlreadyNotified() {
        let c = JwAPI.Course(name: "高数", weekday: 1, startSection: 1, endSection: 2,
                             weekText: "1-16周", teacher: "", room: "")
        let ms1 = MissGuard.misses(courses: [c], weekday: 1, dateTag: "2026-11-16",
                                   nowMin: 660, summer: false, signedOk: [:],
                                   already: [], week: 5)
        XCTAssertEqual(ms1.count, 1)
        let ms2 = MissGuard.misses(courses: [c], weekday: 1, dateTag: "2026-11-16",
                                   nowMin: 660, summer: false, signedOk: [:],
                                   already: [ms1[0].key], week: 5)
        XCTAssertTrue(ms2.isEmpty, "同一节一天只报一次")
    }

    // MARK: - 同名多节抵签（MissGuard.signedSectionKeys）

    func testSignedSectionKeysConsumesInOrder() {
        let a = JwAPI.Course(name: "高数", weekday: 1, startSection: 1, endSection: 2,
                             weekText: "", teacher: "", room: "")
        let b = JwAPI.Course(name: "高数", weekday: 1, startSection: 3, endSection: 4,
                             weekText: "", teacher: "", room: "")
        let keys = MissGuard.signedSectionKeys(courses: [b, a], signedOk: ["高数": 1])
        XCTAssertEqual(keys, ["高数|1"], "只签 1 次应抵第 1 节（按节次排序），不是按传入顺序")
    }

    func testSignedSectionKeysAllSigned() {
        let a = JwAPI.Course(name: "高数", weekday: 1, startSection: 1, endSection: 2,
                             weekText: "", teacher: "", room: "")
        let b = JwAPI.Course(name: "高数", weekday: 1, startSection: 3, endSection: 4,
                             weekText: "", teacher: "", room: "")
        let keys = MissGuard.signedSectionKeys(courses: [a, b], signedOk: ["高数": 2])
        XCTAssertEqual(keys, ["高数|1", "高数|3"])
    }

    // MARK: - 课表缓存解析

    func testCoursesFromCache() {
        let raw = """
        [{"name":"高数","weekday":1,"start":1,"end":2,"week":"1-16周","teacher":"王","room":"A203"}]
        """
        let list = MissGuard.coursesFromCache(raw)
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list[0].name, "高数")
        XCTAssertEqual(list[0].startSection, 1)
        XCTAssertEqual(list[0].room, "A203")
    }

    func testCoursesFromBadCacheReturnsEmpty() {
        XCTAssertTrue(MissGuard.coursesFromCache("not json").isEmpty)
        XCTAssertTrue(MissGuard.coursesFromCache("").isEmpty)
    }

    // MARK: - 节次解析（JwAPI.parseSections）

    func testParseSections() {
        XCTAssertEqual(JwAPI.parseSections("1-2节").0, 1)
        XCTAssertEqual(JwAPI.parseSections("1-2节").1, 2)
        XCTAssertEqual(JwAPI.parseSections("5").0, 5)
        XCTAssertEqual(JwAPI.parseSections("5").1, 5)
        XCTAssertEqual(JwAPI.parseSections("1-4").1, 4, "连上四节必须取尾，不能砍成 1-2")
        XCTAssertEqual(JwAPI.parseSections("1-4").0, 1)
        XCTAssertEqual(JwAPI.parseSections("").0, 1)   // 兜底
    }

    // MARK: - 扫描结果文案判定（PlainWords）

    func testScanErrorDetection() {
        XCTAssertTrue(PlainWords.isScanError("登录已过期"))
        XCTAssertTrue(PlainWords.isScanError("全部 3 门课查询失败，可能是网络或登录问题"))
        XCTAssertTrue(PlainWords.isScanError("课程列表为空，可能登录已失效"))
        XCTAssertTrue(PlainWords.isScanError("拉取课程失败：timeout"),
                      "「失败」必须能判出来 —— 用 hasPrefix 就会漏掉这条")
        XCTAssertFalse(PlainWords.isScanError("已签到 2 条"))
        XCTAssertFalse(PlainWords.isScanError("本轮没有检测到进行中的签到"))
        XCTAssertFalse(PlainWords.isScanError(TimetableWindows.IDLE_NOTE))
    }

    /// ★ Android 的核心修复（ux-verdicthead）：整串找关键词会把"已经签成了"
    /// 误判成"登录过期"。只认句首（去掉成功标记后的第一段）就不会。
    func testScanErrorOnlyJudgesHead() {
        XCTAssertFalse(PlainWords.isScanError("已签到 ✓ · 401 登录过期"),
                       "已签到在前，后面那句 401 不该让它变成失败")
        XCTAssertTrue(PlainWords.isScanError("401 登录过期 · 已签到 ✓"))
    }

    func testVerdictHead() {
        // 去掉「已签到 / ✓」后是 "  · 401 登录过期"，第一段为空 → Android 同行为
        XCTAssertEqual(PlainWords.verdictHead("已签到 ✓ · 401 登录过期"), "")
        XCTAssertEqual(PlainWords.verdictHead("已签到"), "")
        XCTAssertEqual(PlainWords.verdictHead("网络异常；稍后重试"), "网络异常")
    }

    func testExplainMapsToHuman() {
        XCTAssertTrue(PlainWords.explain("定位签到").contains("本人在教室"))
        XCTAssertEqual(PlainWords.explain("未登录"), "还没登录学校账号。登录后监控会自动接上。")
        XCTAssertTrue(PlainWords.explain("未映射的原文") == "未映射的原文", "找不到映射要原样返回")
    }

    func testSubmitLine() {
        let allOk = [ScanOutcome(course: "A", action: "二维码签到", ok: true, detail: ""),
                     ScanOutcome(course: "B", action: "一键签到", ok: true, detail: "")]
        XCTAssertEqual(PlainWords.submitLine(allOk), "全部 2 个课已签")

        let mixed = [ScanOutcome(course: "A", action: "二维码签到", ok: true, detail: ""),
                     ScanOutcome(course: "B", action: "二维码签到", ok: false, detail: "签到已关闭")]
        XCTAssertEqual(PlainWords.submitLine(mixed), "1 条成功，1 条需要处理")

        let selfNeeded = [ScanOutcome(course: "A", action: "定位签到", ok: false,
                                      detail: "定位签到需本人在教室，已跳过")]
        XCTAssertEqual(PlainWords.submitLine(selfNeeded), "需要你本人去签")
    }

    // MARK: - LiveState 阈值（对应 Android LiveState.snapshot）

    func testLiveNeverScanned() {
        Store.shared.lastHeartbeatAt = 0
        let s = LiveState.snapshot(monitorOn: true)
        XCTAssertTrue(s.neverScanned)
        XCTAssertFalse(s.runningNow)
        XCTAssertFalse(s.stale)
    }

    func testLiveRunningNow() {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        Store.shared.lastHeartbeatAt = now - 5_000
        let s = LiveState.snapshot(monitorOn: true, now: now)
        XCTAssertTrue(s.runningNow, "5 秒前有过心跳 = 正在跑")
        XCTAssertFalse(s.pendingDead)
        XCTAssertFalse(s.stale)
    }

    func testLivePendingDeadWithinGrace() {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        Store.shared.lastHeartbeatAt = now - 120_000   // 2 分钟
        let s = LiveState.snapshot(monitorOn: true, now: now)
        XCTAssertFalse(s.runningNow)
        XCTAssertTrue(s.pendingDead, "2 分钟没动静：还在 3 分钟宽限内 → 启动中")
        XCTAssertFalse(s.stale)
    }

    func testLiveStaleAfterThreeMinutes() {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        Store.shared.lastHeartbeatAt = now - 200_000   // 3分20秒
        let s = LiveState.snapshot(monitorOn: true, now: now)
        XCTAssertFalse(s.runningNow)
        XCTAssertTrue(s.stale, "超过 3 分钟 → 已停")
        XCTAssertFalse(s.pendingDead)
    }

    func testLiveNotStaleWhenMonitorOff() {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        Store.shared.lastHeartbeatAt = now - 600_000
        let s = LiveState.snapshot(monitorOn: false, now: now)
        XCTAssertFalse(s.stale, "开关关着是「没开」，不是「停了」")
        XCTAssertFalse(s.neverScanned)
    }

    // MARK: - TimeText（对应 Android TimeText.kt）

    func testTimeTextFormat() {
        XCTAssertEqual(TimeText.format(30), "30 秒前")
        XCTAssertEqual(TimeText.format(90), "1 分钟前")
        XCTAssertEqual(TimeText.format(7200), "2 小时前")
        XCTAssertEqual(TimeText.format(172800), "2 天前")
        XCTAssertEqual(TimeText.format(-5), "0 秒前", "时钟回拨不该出现负数")
    }

    func testTimeTextSinceZero() {
        XCTAssertEqual(TimeText.since(0), "还没开始")
    }

    func testTimeTextClockZero() {
        XCTAssertEqual(TimeText.clock(0), "—")
    }

    // MARK: - 免打扰（Store.inQuietHour）

    func testQuietHourSameDay() {
        let s = Store.shared
        let oldEnabled = s.quietEnabled, oldStart = s.quietStart, oldEnd = s.quietEnd
        defer { s.quietEnabled = oldEnabled; s.quietStart = oldStart; s.quietEnd = oldEnd }

        s.quietEnabled = true
        s.quietStart = "12:00"
        s.quietEnd = "14:00"
        XCTAssertTrue(s.inQuietHour(Self.date(h: 13, m: 0)))
        XCTAssertFalse(s.inQuietHour(Self.date(h: 15, m: 0)))
    }

    func testQuietHourCrossMidnight() {
        let s = Store.shared
        let oldEnabled = s.quietEnabled, oldStart = s.quietStart, oldEnd = s.quietEnd
        defer { s.quietEnabled = oldEnabled; s.quietStart = oldStart; s.quietEnd = oldEnd }

        s.quietEnabled = true
        s.quietStart = "23:00"
        s.quietEnd = "07:00"
        XCTAssertTrue(s.inQuietHour(Self.date(h: 23, m: 30)))
        XCTAssertTrue(s.inQuietHour(Self.date(h: 3, m: 0)))
        XCTAssertFalse(s.inQuietHour(Self.date(h: 12, m: 0)))
    }

    func testQuietHourSameStartEndMeansOff() {
        let s = Store.shared
        let oldEnabled = s.quietEnabled, oldStart = s.quietStart, oldEnd = s.quietEnd
        defer { s.quietEnabled = oldEnabled; s.quietStart = oldStart; s.quietEnd = oldEnd }

        s.quietEnabled = true
        s.quietStart = "00:00"
        s.quietEnd = "00:00"
        XCTAssertFalse(s.inQuietHour(Self.date(h: 0, m: 0)), "起止相同视为不静音")
    }

    // MARK: - 工具

    static func date(h: Int, m: Int) -> Date {
        var c = DateComponents()
        c.year = 2026; c.month = 11; c.day = 16
        c.hour = h; c.minute = m
        return Calendar.current.date(from: c)!
    }
}
