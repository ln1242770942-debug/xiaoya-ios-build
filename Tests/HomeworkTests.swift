import XCTest
@testable import Xiaoya

/// 作业预警：只统计「作业 + 仅计分」，倒计时用绝对时间戳本地计算。
final class HomeworkTests: XCTestCase {

    private let now: Int64 = 1_796_000_000_000  // 固定基准，避免测试跨天抖动

    func testCountdownDays() {
        let d = now + 15 * 86_400_000 + 3 * 3_600_000
        XCTAssertEqual(HomeworkBoard.left(d, now: now), "还剩 15 天 3 小时")
    }

    func testCountdownHours() {
        let d = now + 3 * 3_600_000 + 12 * 60_000
        XCTAssertEqual(HomeworkBoard.left(d, now: now), "还剩 3 小时 12 分")
    }

    func testCountdownMinutes() {
        let d = now + 42 * 60_000
        XCTAssertEqual(HomeworkBoard.left(d, now: now), "还剩 42 分钟")
    }

    func testCountdownExpired() {
        XCTAssertEqual(HomeworkBoard.left(now - 1, now: now), "已截止")
    }

    func testUrgencyBuckets() {
        XCTAssertEqual(HomeworkBoard.urgency(now + 4 * 86_400_000, now: now), 0)
        XCTAssertEqual(HomeworkBoard.urgency(now + 2 * 86_400_000, now: now), 1)
        XCTAssertEqual(HomeworkBoard.urgency(now + 2 * 3_600_000, now: now), 2)
        XCTAssertEqual(HomeworkBoard.urgency(now - 1, now: now), 3)
    }

    func testNearestPicksEarliestFuture() {
        let a = YuketangAPI.Homework(leafId: "a", classroomId: "c", courseName: "课",
                                     title: "A", deadlineMs: now + 10 * 86_400_000,
                                     publishedMs: 0, link: "")
        let b = YuketangAPI.Homework(leafId: "b", classroomId: "c", courseName: "课",
                                     title: "B", deadlineMs: now + 2 * 86_400_000,
                                     publishedMs: 0, link: "")
        let expired = YuketangAPI.Homework(leafId: "x", classroomId: "c", courseName: "课",
                                           title: "X", deadlineMs: now - 1,
                                           publishedMs: 0, link: "")
        XCTAssertEqual(HomeworkBoard.nearest([a, b, expired])?.leafId, "b")
    }

    /// 雨课堂在课判定：只认 basic-info 的真实时间窗，半夜不能把旧课当在课
    func testYuketangLiveWindow() {
        let start: Int64 = 1_800_000_000_000
        let end = start + 3_600_000
        XCTAssertTrue(YuketangAPI.isLiveWindow(start, end, now: start + 60_000))
        XCTAssertTrue(YuketangAPI.isLiveWindow(start, end, now: start - 10 * 60_000))
        XCTAssertFalse(YuketangAPI.isLiveWindow(start, end, now: end + 20 * 60_000))
        XCTAssertFalse(YuketangAPI.isLiveWindow(0, 0, now: start))
    }

    /// 演示样例必须是 3 条，且按截止时间升序展示
    func testDemoSamplesSorted() {
        let s = Demo.homeworkSamples
        XCTAssertEqual(s.count, 3)
        XCTAssertTrue(s[0].deadlineMs < s[1].deadlineMs)
    }
}