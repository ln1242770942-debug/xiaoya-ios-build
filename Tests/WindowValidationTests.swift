import XCTest
@testable import Xiaoya

/// 时段校验与状态机 —— 逐条对照 Android MainViewModel.addWindow 的语义。
/// Android 版这些错误提示是 P0 修复项（windowHint 曾经一次都没渲染过），
/// 所以 iOS 版必须逐条对得上，不能少一种、也不能多拦一种。
@MainActor
final class WindowValidationTests: XCTestCase {

    private func freshStore() {
        Store.shared.watchWindows = []
        Store.shared.watchPlanDate = ""
    }

    override func setUp() async throws {
        freshStore()
    }

    override func tearDown() async throws {
        freshStore()
    }

    // MARK: - 正常添加

    func testAddValidWindow() {
        let vm = AppModel()
        XCTAssertTrue(vm.addWindow("08:00-10:00"))
        XCTAssertEqual(Store.shared.watchWindows, ["08:00-10:00"])
        XCTAssertEqual(vm.windowHint, "", "成功时不该留提示")
    }

    func testAddClearsPlanDate() {
        Store.shared.watchPlanDate = "2026-11-16"
        let vm = AppModel()
        XCTAssertTrue(vm.addWindow("08:00-10:00"))
        XCTAssertEqual(Store.shared.watchPlanDate, "", "手动改过时段就不能再跟着课表自动变")
    }

    func testAddCrossHour() {
        // Android 原 bug：三个输入框共用一个小时，跨小时输不出来。iOS 四格必须能输。
        let vm = AppModel()
        XCTAssertTrue(vm.addWindow("13:40-15:40"))
        XCTAssertTrue(Store.shared.watchWindows.contains("13:40-15:40"))
    }

    // MARK: - 各类非法输入

    func testRejectBadFormat() {
        let vm = AppModel()
        XCTAssertFalse(vm.addWindow("8点-10点"))
        // 分得开但时刻非法 → 走「不是有效时刻」，与 Android 同一句
        XCTAssertTrue(vm.windowHint.contains("不是有效时刻"), "实际: \(vm.windowHint)")
    }

    func testRejectNoDash() {
        let vm = AppModel()
        XCTAssertFalse(vm.addWindow("0800"))
        XCTAssertTrue(vm.windowHint.contains("格式"), "实际: \(vm.windowHint)")
    }

    func testRejectSingleTime() {
        let vm = AppModel()
        XCTAssertFalse(vm.addWindow("08:00"))
        XCTAssertTrue(vm.windowHint.contains("格式"))
    }

    func testRejectInvalidHour() {
        let vm = AppModel()
        XCTAssertFalse(vm.addWindow("25:00-26:00"))
        XCTAssertTrue(vm.windowHint.contains("不是有效时刻"), "实际: \(vm.windowHint)")
        XCTAssertTrue(vm.windowHint.contains("00:00–23:59"), "要把合法范围写清楚")
    }

    func testRejectInvalidMinute() {
        let vm = AppModel()
        XCTAssertFalse(vm.addWindow("08:70-10:00"))
        XCTAssertTrue(vm.windowHint.contains("不是有效时刻"), "实际: \(vm.windowHint)")
    }

    func testRejectEqualStartEnd() {
        let vm = AppModel()
        XCTAssertFalse(vm.addWindow("10:00-10:00"))
        XCTAssertTrue(vm.windowHint.contains("不能相同"))
    }

    func testRejectStartAfterEnd() {
        // ★ Android 明确拒绝 起>止，绝不偷偷当跨午夜（那是 23 小时的窗口）
        let vm = AppModel()
        XCTAssertFalse(vm.addWindow("18:50-18:10"))
        XCTAssertTrue(vm.windowHint.contains("早于"))
        XCTAssertTrue(Store.shared.watchWindows.isEmpty, "被拒绝的时段不能落盘")
    }

    func testRejectDuplicate() {
        let vm = AppModel()
        XCTAssertTrue(vm.addWindow("08:00-10:00"))
        XCTAssertFalse(vm.addWindow("08:00-10:00"))
        XCTAssertTrue(vm.windowHint.contains("已经有了"))
        XCTAssertEqual(Store.shared.watchWindows.count, 1)
    }

    // MARK: - 重叠

    /// ★ 对齐 Android：重叠**允许**，只给提示（扫描按并集处理）。
    /// 之前我把它写成"直接拒绝"，那是和 Android 不一致的行为，测试也跟着错。
    func testOverlapAllowedWithHint() {
        let vm = AppModel()
        XCTAssertTrue(vm.addWindow("08:00-10:00"))
        let ok = vm.addWindow("09:00-11:00")
        XCTAssertTrue(ok, "重叠是合法的，不能拦")
        XCTAssertEqual(Store.shared.watchWindows.count, 2)
        XCTAssertTrue(vm.windowHint.contains("重叠"), "但要明确告诉用户会按并集处理")
    }

    func testAdjacentNotOverlap() {
        let vm = AppModel()
        XCTAssertTrue(vm.addWindow("08:00-10:00"))
        XCTAssertTrue(vm.addWindow("10:00-12:00"), "端点相接不算重叠")
        XCTAssertEqual(Store.shared.watchWindows.count, 2)
    }

    // MARK: - 删除

    func testRemoveWindow() {
        let vm = AppModel()
        XCTAssertTrue(vm.addWindow("08:00-10:00"))
        vm.removeWindow("08:00-10:00")
        XCTAssertTrue(Store.shared.watchWindows.isEmpty)
    }

    func testRemoveClearsPlanDate() {
        let vm = AppModel()
        XCTAssertTrue(vm.addWindow("08:00-10:00"))
        Store.shared.watchPlanDate = "2026-11-16"
        vm.removeWindow("08:00-10:00")
        XCTAssertEqual(Store.shared.watchPlanDate, "")
    }

    // MARK: - 提示清理

    func testClearWindowHint() {
        let vm = AppModel()
        _ = vm.addWindow("bad")
        XCTAssertFalse(vm.windowHint.isEmpty)
        vm.clearWindowHint()
        XCTAssertTrue(vm.windowHint.isEmpty)
    }

    // MARK: - 监控开关

    func testStopMonitorSetsClosedByUser() {
        let vm = AppModel()
        vm.startMonitor()
        XCTAssertTrue(Store.shared.monitorOn)
        XCTAssertFalse(Store.shared.monitorClosedByUser)

        vm.stopMonitor()
        XCTAssertFalse(Store.shared.monitorOn)
        XCTAssertTrue(Store.shared.monitorClosedByUser, "用户主动关要记住，之后登录不自动开")
    }

    func testStartMonitorClearsClosedByUser() {
        let vm = AppModel()
        vm.stopMonitor()
        XCTAssertTrue(Store.shared.monitorClosedByUser)
        vm.startMonitor()
        XCTAssertFalse(Store.shared.monitorClosedByUser)
    }

    // MARK: - 登录校验

    func testLoginRejectsEmptyAccount() async {
        let vm = AppModel()
        vm.account = ""
        vm.password = "x"
        await vm.doLogin()
        XCTAssertEqual(vm.loginError, "请输入学号")
    }

    func testLoginRejectsEmptyPassword() async {
        let vm = AppModel()
        vm.account = "2025000001"
        vm.password = ""
        await vm.doLogin()
        XCTAssertEqual(vm.loginError, "请输入密码")
    }

    // MARK: - 课程开关（allCourses 语义）

    func testAllCoursesDefaultTrue() {
        let s = Store.shared
        let oldAll = s.allCourses, oldSel = s.selectedGroups
        defer { s.allCourses = oldAll; s.enabledGroups = oldSel }

        s.enabledGroups = []
        s.allCourses = true
        XCTAssertTrue(s.allCourses)
        XCTAssertTrue(s.enabledGroups.isEmpty, "全部模式 → 引擎看到空集合")
    }

    func testExplicitNoCourseUsesSentinel() {
        let s = Store.shared
        let oldAll = s.allCourses, oldSel = s.selectedGroups
        defer { s.allCourses = oldAll; s.enabledGroups = oldSel }

        s.allCourses = false
        s.enabledGroups = []
        XCTAssertEqual(s.enabledGroups, ["__none__"],
                       "一门都没勾时必须给哨兵，不能被引擎当成「全部」")
    }
}
