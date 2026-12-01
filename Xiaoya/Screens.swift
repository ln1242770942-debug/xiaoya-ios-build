import SwiftUI

/// 未登录时的引导卡
struct NotSignedInCard: View {
    @EnvironmentObject var vm: AppModel
    var body: some View {
        HStack(spacing: S.m) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .font(.system(size: 24, weight: .light))
                .foregroundColor(A.orange)
            VStack(alignment: .leading, spacing: 3) {
                Text("未连接学校账号")
                    .font(.xy(T.body, .semibold))
                    .foregroundColor(A.ink)
                Text("登录后开启自动签到")
                    .font(.xy(T.caption))
                    .foregroundColor(A.stone)
            }
            Spacer(minLength: 0)
            ContentButton(title: "去登录", style: .tinted, size: .compact) {
                vm.navTab = 4
            }
        }
        .padding(S.card)
        .xyCard()
    }
}

// ============================================================
//  主界面 —— 原生 iOS 底部 5 Tab 导航
// ============================================================
struct HomeScreen: View {
    @EnvironmentObject var vm: AppModel

    var body: some View {
        TabView(selection: $vm.navTab) {
            SignCenterView()
                .tag(0)
                .tabItem { Label("签到", systemImage: "checkmark.shield.fill") }
                .toolbarBackground(A.card, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)

            TimetableView()
                .tag(1)
                .tabItem { Label("课表", systemImage: "calendar") }
                .toolbarBackground(A.card, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)

            LogView()
                .tag(2)
                .tabItem { Label("日志", systemImage: "clock.arrow.circlepath") }
                .toolbarBackground(A.card, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)

            AgentView()
                .tag(3)
                .tabItem { Label("AI", systemImage: "sparkles") }
                .toolbarBackground(A.card, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)

            SettingsView()
                .tag(4)
                .tabItem { Label("设置", systemImage: "gearshape.fill") }
                .toolbarBackground(A.card, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)
        }
        .tint(A.green)
        .sheet(isPresented: $vm.slotPlanShowing) {
            SlotPlanSheet()
                .environmentObject(vm)
                .presentationDetents([.medium, .large])
        }
    }
}

// ============================================================
//  签到中心 —— 星火慕课 / 雨课堂 顶部分段直达
// ============================================================
struct SignCenterView: View {
    @EnvironmentObject var vm: AppModel

    var body: some View {
        VStack(spacing: 0) {
            // 顶部：大标题 + 状态胶囊 + 双平台分段切换
            VStack(spacing: S.m) {
                HStack(alignment: .center) {
                    Text("签到")
                        .font(.xy(T.h1, .bold))
                        .foregroundColor(A.ink)
                        .tracking(-0.4)
                    Spacer()
                    if !Store.shared.savedAccount.isEmpty {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(topDotColor)
                                .frame(width: 7, height: 7)
                            Text(Store.shared.savedAccount)
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundColor(A.graphite)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(A.card)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(A.border, lineWidth: 0.6))
                    }
                }

                SegmentedBar(
                    items: [(0, "星火慕课"), (1, "雨课堂")],
                    selection: $vm.signPlatform
                )
            }
            .padding(.horizontal, S.page)
            .padding(.top, S.s)
            .padding(.bottom, S.m)

            if vm.signPlatform == 0 {
                SignTab()
            } else {
                YuketangTab()
            }
        }
        .hardBackdrop()
    }

    private var topDotColor: Color {
        let snap = vm.live
        if !vm.monitorOn { return A.stone }
        if snap.blocked || snap.stale { return A.red }
        if snap.runningNow { return A.green }
        return A.orange
    }
}

// ============================================================
//  星火慕课签到页 —— 焦点仪表盘 + 今日课程 + 策略
// ============================================================
struct SignTab: View {
    @EnvironmentObject var vm: AppModel
    @Environment(\.openURL) private var openURL

    /// 小雅（星火慕课）正在上课
    @State private var nxLive: [NxAPI.LiveCourse] = []
    @State private var nxLiveLoading = false
    @State private var nxSigning = ""
    @State private var nxSignMsg: [String: String] = [:]
    @State private var nxLiveStatus: [String: Int] = [:]

    /// 小雅（星火慕课）作业预警
    @State private var nxTasks: [NxAPI.NxTask] = []
    @State private var nxLoading = false
    @State private var nxSyncedAt: Date? = nil

    var body: some View {
        ScrollView {
            VStack(spacing: S.l) {
                if !vm.loggedIn {
                    NotSignedInCard()
                }

                // ① 主控仪表卡：开关 + 三项核心遥测 + 立即检查（三合一焦点）
                monitorHeroCard

                // ①.5 星火慕课·正在上课（老师开课后显示，同雨课堂同款窗口）
                nxLiveSection

                // ② 异常/漏签提醒（仅在需要处理时出现）
                StatusBanners(
                    onRevive: {
                        if !vm.monitorOn { vm.startMonitor() }
                        vm.signNow()
                    },
                    onRelogin: { Task { _ = await vm.autoRelogin() } },
                    onStopMonitor: { vm.stopMonitor() },
                    onGoTimetable: { vm.navTab = 1 }
                )

                MissTraceCard()

                // ③ 今日课程时间表
                TimetableReadyBar(onGoTimetable: { vm.navTab = 1 })
                TodayCard(onOpenTimetable: { vm.navTab = 1 })

                // ③.5 小雅作业预警（仅未完成的作业/测练）
                nxHomeworkCard

                // ④ 扫描策略（按时段 / 全天）
                scanStrategySection

                // ⑤ 监控课程
                courseSection

                Spacer().frame(height: S.xl)
            }
            .padding(.horizontal, S.page)
            .padding(.top, 2)
            .frame(maxWidth: G.maxContent)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable {
            Haptic.tap()
            await vm.scanRound()
            await loadNxTasks()
            await loadNxLive()
        }
        .task {
            await loadNxTasks()
            await loadNxLive()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                if vm.loggedIn { await loadNxLive() }
            }
        }
    }

    // ---------------- 星火慕课·正在上课 ----------------

    private var nxLiveSection: some View {
        VStack(alignment: .leading, spacing: S.s) {
            HStack {
                Text("正在上课")
                    .font(.xy(T.label, .medium))
                    .foregroundColor(A.stone)
                    .padding(.horizontal, 4)
                Spacer()
                if nxLiveLoading {
                    ProgressView().scaleEffect(0.6).padding(.trailing, 4)
                } else {
                    Button {
                        Haptic.tap()
                        Task { await loadNxLive() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(A.stone)
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 4)
                }
            }

            Panel {
                if nxLiveLoading && nxLive.isEmpty {
                    HStack(spacing: S.s) {
                        ProgressView().scaleEffect(0.8)
                        Text("正在检测课堂…")
                            .font(.xy(T.body, .medium))
                            .foregroundColor(A.graphite)
                        Spacer()
                    }
                    .padding(S.card)
                } else if nxLive.isEmpty {
                    HStack(spacing: S.s) {
                        Image(systemName: "book.closed")
                            .font(.system(size: 18))
                            .foregroundColor(A.stone)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("当前无课")
                                .font(.xy(T.body, .medium))
                                .foregroundColor(A.ink)
                            Text("老师开启课堂后会显示在这里")
                                .font(.xy(T.caption))
                                .foregroundColor(A.stone)
                        }
                        Spacer()
                    }
                    .padding(S.card)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(nxLive.enumerated()), id: \.offset) { i, c in
                            if i > 0 { Sep(startInset: S.card) }
                            nxLiveRow(c)
                        }
                    }
                }
            }
        }
    }

    private func nxLiveRow(_ c: NxAPI.LiveCourse) -> some View {
        let reg = c.current
        return HStack(alignment: .center, spacing: S.s) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(c.name)
                        .font(.xy(T.h2, .semibold))
                        .foregroundColor(A.ink)
                        .lineLimit(2)
                    Pill(text: "正在上课", fg: A.green, bg: A.greenSoft)
                }
                if let reg {
                    Text("签到方式：\(nxTypeName(reg.signInType))" + (reg.createdAt > 0 ? " · " + TimeText.hm(reg.createdAt) : ""))
                        .font(.xy(T.caption))
                        .foregroundColor(A.stone)
                } else {
                    Text("老师已开课，暂未发签到")
                        .font(.xy(T.caption))
                        .foregroundColor(A.orange)
                }
                if let msg = nxSignMsg[c.id], !msg.isEmpty {
                    Text(msg)
                        .font(.xy(T.micro))
                        .foregroundColor(msg.contains("成功") ? A.green : A.red)
                }
            }
            Spacer(minLength: 8)
            if let reg {
                if nxLiveStatus[reg.id] == 1 {
                    Pill(text: "已签到", fg: A.green, bg: A.greenSoft)
                } else {
                    ContentButton(title: nxSigning == c.id ? "签到中…" : "一键签到",
                                  style: .filled, size: .compact) {
                        Task { await signNxLive(c, reg) }
                    }
                    .disabled(nxSigning == c.id)
                }
            }
        }
        .padding(S.card)
    }

    private func nxTypeName(_ t: Int) -> String {
        switch t {
        case 1: return "二维码"
        case 2: return "一键"
        case 3: return "定位"
        default: return "未知"
        }
    }

    private func loadNxLive() async {
        guard !Store.shared.accessToken.isEmpty else { return }
        await MainActor.run { nxLiveLoading = true }
        let rows = await NxAPI.liveCourses()
        var st: [String: Int] = [:]
        for c in rows {
            if let reg = c.current, let s = await NxAPI.myStatus(groupId: c.groupId, registerId: reg.id) {
                st[reg.id] = s
            }
        }
        await MainActor.run {
            nxLive = rows
            nxLiveStatus = st
            nxLiveLoading = false
        }
    }

    private func signNxLive(_ c: NxAPI.LiveCourse, _ reg: NxAPI.Register) async {
        nxSigning = c.id
        nxSignMsg[c.id] = ""
        defer { nxSigning = "" }

        // 先查真实签到状态：已签到就直接显示，绝不重复提交
        if let s = await NxAPI.myStatus(groupId: c.groupId, registerId: reg.id), s == 1 {
            nxSignMsg[c.id] = "已签到"
            await loadNxLive()
            return
        }

        var r: NxAPI.SignResult
        switch reg.signInType {
        case 2:
            r = await NxAPI.oneClick(groupId: c.groupId, courseId: c.courseId, checkType: 7)
            if !r.ok { r = await NxAPI.oneClick(groupId: c.groupId, courseId: c.courseId, checkType: 6) }
        case 1:
            let code = await NxAPI.freshCode(groupId: c.groupId, courseId: c.courseId, registerId: reg.id)
            if code.isEmpty {
                nxSignMsg[c.id] = "取不到签到码（可能已关闭）"
                await loadNxLive()
                return
            }
            // ★ check_type 必须用 1（App 扫码通道）；4 是 web 输码通道，会被“不允许签到码签到”拒绝
            r = await NxAPI.signByCode(groupId: c.groupId, courseId: c.courseId, code: code, checkType: 1)
        default:
            nxSignMsg[c.id] = "定位签到暂不支持"
            return
        }

        // 提交后再查一次真实状态：以平台记录为准
        let after = await NxAPI.myStatus(groupId: c.groupId, registerId: reg.id)
        if after == 1 {
            nxSignMsg[c.id] = "签到成功"
            Haptic.success()
        } else if r.ok {
            nxSignMsg[c.id] = "已提交，待平台确认"
        } else {
            nxSignMsg[c.id] = r.msg.isEmpty ? "签到失败" : r.msg
        }
        await loadNxLive()
    }

    // ---------------- 小雅作业预警 ----------------

    private var nxTaskItems: [NxAPI.NxTask] {
        if Demo.enabled && nxTasks.isEmpty { return Demo.nxTaskSamples }
        return nxTasks
    }

    private var nxHomeworkCard: some View {
        let items = nxTaskItems
        return VStack(alignment: .leading, spacing: S.s) {
            HStack {
                Text("作业预警")
                    .font(.xy(T.label, .medium))
                    .foregroundColor(A.stone)
                    .padding(.horizontal, 4)
                Spacer()
                if nxLoading {
                    ProgressView().scaleEffect(0.6).padding(.trailing, 4)
                } else {
                    Button {
                        Haptic.tap()
                        Task { await loadNxTasks() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(A.stone)
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 4)
                }
            }

            Panel {
                if items.isEmpty {
                    HStack(spacing: S.s) {
                        Image(systemName: "checkmark.seal")
                            .font(.system(size: 18))
                            .foregroundColor(A.green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(nxLoading ? "正在查询作业…" : "没有待完成的作业")
                                .font(.xy(T.body, .medium))
                                .foregroundColor(A.ink)
                            Text("来自星火慕课的作业 / 测练任务")
                                .font(.xy(T.caption))
                                .foregroundColor(A.stone)
                        }
                        Spacer()
                    }
                    .padding(S.card)
                } else {
                    TimelineView(.periodic(from: Date(), by: 60)) { ctx in
                        let now = Int64(ctx.date.timeIntervalSince1970 * 1000)
                        VStack(spacing: 0) {
                            nxTaskHero(items[0], now: now)
                            ForEach(Array(items.dropFirst().prefix(3))) { item in
                                Sep(startInset: S.card)
                                nxTaskRow(item, now: now)
                            }
                        }
                    }
                    if let at = nxSyncedAt {
                        Text("上次同步 " + TimeText.hm(Int64(at.timeIntervalSince1970 * 1000)))
                            .font(.xy(T.micro))
                            .foregroundColor(A.stone)
                            .padding(.horizontal, S.card)
                            .padding(.bottom, 8)
                    }
                }
            }
        }
    }

    private func nxColor(_ urgency: Int) -> Color {
        switch urgency {
        case 2: return A.red
        case 1: return A.orange
        case 3: return A.stone
        default: return A.green
        }
    }

    private func nxTaskHero(_ item: NxAPI.NxTask, now: Int64) -> some View {
        let u = HomeworkBoard.urgency(item.endMs, now: now)
        return Button {
            if let u = URL(string: "https://nxist.ai-augmented.com/app/jx-web/mycourse/\(item.groupId)") {
                openURL(u)
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(item.courseName)
                        .font(.xy(T.micro, .medium))
                        .foregroundColor(A.stone)
                        .lineLimit(1)
                    Spacer()
                    Text(HomeworkBoard.deadlineText(item.endMs) + " 截止")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundColor(A.stone)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(item.title)
                        .font(.xy(17, .bold))
                        .foregroundColor(A.ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Text(HomeworkBoard.left(item.endMs, now: now))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(nxColor(u))
                        .monospacedDigit()
                }
                Text(u >= 2 ? "快到截止时间了，尽快提交" : "点此打开课程")
                    .font(.xy(T.micro))
                    .foregroundColor(u >= 2 ? A.red : A.stone)
            }
            .padding(S.card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func nxTaskRow(_ item: NxAPI.NxTask, now: Int64) -> some View {
        let u = HomeworkBoard.urgency(item.endMs, now: now)
        return Button {
            if let u = URL(string: "https://nxist.ai-augmented.com/app/jx-web/mycourse/\(item.groupId)") {
                openURL(u)
            }
        } label: {
            HStack(spacing: S.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.xy(T.body, .medium))
                        .foregroundColor(A.ink)
                        .lineLimit(1)
                    Text(item.courseName + " · " + HomeworkBoard.deadlineText(item.endMs) + " 截止")
                        .font(.xy(T.micro))
                        .foregroundColor(A.stone)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(HomeworkBoard.left(item.endMs, now: now))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(nxColor(u))
                    .monospacedDigit()
            }
            .padding(.horizontal, S.card)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func loadNxTasks() async {
        if Demo.enabled {
            await MainActor.run { nxTasks = Demo.nxTaskSamples; nxSyncedAt = Date() }
            return
        }
        guard !Store.shared.accessToken.isEmpty else { return }
        await MainActor.run { nxLoading = true }
        let rows = await NxAPI.unfinishedTasks()
        await MainActor.run {
            nxTasks = rows
            nxSyncedAt = Date()
            nxLoading = false
        }
        HomeworkBoard.scheduleNxAlerts(rows)
    }

    // ---------------- 主控仪表卡 ----------------
    private var monitorHeroCard: some View {
        let snap = vm.live
        let alive = snap.runningNow && !snap.blocked
        let expired = Store.shared.sessionExpired

        let headline: String = {
            if !vm.monitorOn { return "自动监控已关闭" }
            if snap.blocked { return "监控已暂停" }
            if alive { return "正在监控" }
            if snap.stale { return "监控已中断" }
            if snap.pendingDead || snap.neverScanned { return "正在启动" }
            return "自动监控已关闭"
        }()

        let dotColor: Color = {
            if !vm.monitorOn { return A.stone }
            if snap.blocked || snap.stale { return A.red }
            if alive { return A.green }
            return A.orange
        }()

        let modeTag = vm.smartMode && !vm.watchWindows.isEmpty ? "按时段" : "全天"
        let (submitOk, submitVal) = StatusTrio.submitSummary(results: vm.lastResults)
        let notifOk = NotifState.deliverable

        return HighlightPanel(active: vm.monitorOn && alive) {
            VStack(alignment: .leading, spacing: 0) {
                // 顶部：状态 + 主开关
                HStack(alignment: .center, spacing: S.m) {
                    ZStack {
                        Circle()
                            .fill(dotColor.opacity(0.16))
                            .frame(width: 36, height: 36)
                        Circle()
                            .fill(dotColor)
                            .frame(width: 10, height: 10)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(headline)
                                .font(.xy(18, .bold))
                                .foregroundColor(A.ink)
                            if vm.monitorOn && alive {
                                Chip(text: modeTag, fg: A.green, bg: A.greenSoft, border: A.green.opacity(0.25))
                            }
                        }
                        Text(heroSubtitle(alive: alive, snap: snap))
                            .font(.xy(T.caption))
                            .foregroundColor(expired ? A.orange : A.stone)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    Toggle("", isOn: Binding(
                        get: { vm.monitorOn },
                        set: { on in vm.toggleMonitor(on) }
                    ))
                    .labelsHidden()
                    .tint(A.green)
                }
                .padding(.horizontal, S.card)
                .padding(.top, S.card)
                .padding(.bottom, 14)

                // 中部：三列紧凑指标（无截断）
                HStack(spacing: 8) {
                    telemetryPill(
                        label: "扫描",
                        value: scanTelemetryValue(snap: snap, alive: alive),
                        color: dotColor
                    )
                    telemetryPill(
                        label: "本轮",
                        value: submitVal,
                        color: submitOk ? A.green : A.stone
                    )
                    Button {
                        if !notifOk, let u = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(u)
                        }
                    } label: {
                        telemetryPill(
                            label: "通知",
                            value: notifOk ? "已开启" : "未开启",
                            color: notifOk ? A.green : A.red
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, S.card)
                .padding(.bottom, 14)

                Sep()

                // 底部动作条：上次扫描时间 + 立即检查
                HStack(spacing: S.s) {
                    HStack(spacing: 6) {
                        if vm.scanning {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: A.green))
                                .scaleEffect(0.75)
                        } else {
                            Image(systemName: "clock")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(A.stone)
                        }
                        Text(footerStatusText())
                            .font(.xy(T.caption))
                            .monospacedDigit()
                            .foregroundColor(expired ? A.orange : A.stone)
                            .lineLimit(1)
                    }
                    .onTapGesture {
                        if expired { vm.relogin() }
                    }

                    Spacer(minLength: 8)

                    Button {
                        Haptic.impact()
                        vm.signNow()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12, weight: .semibold))
                            Text(vm.scanning ? "检查中" : "立即检查")
                                .font(.xy(T.label, .semibold))
                        }
                        .foregroundColor(A.paper)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(A.blue)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(vm.scanning)
                }
                .padding(.horizontal, S.card)
                .padding(.vertical, 10)
                .background(A.cardAlt.opacity(0.55))
            }
        }
    }

    private func telemetryPill(label: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(label)
                    .font(.xy(T.micro, .medium))
                    .foregroundColor(A.stone)
            }
            Text(value)
                .font(.xy(14, .semibold))
                .monospacedDigit()
                .foregroundColor(A.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(A.cardAlt)
        .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
    }

    private func scanTelemetryValue(snap: LiveSnapshot, alive: Bool) -> String {
        if !vm.monitorOn { return "已关闭" }
        if snap.blocked || snap.stale { return "已停" }
        if vm.scanning { return "扫描中" }
        if snap.pendingDead || snap.neverScanned { return "启动中" }
        if vm.lastResult.contains(TimetableWindows.IDLE_NOTE) { return "待命" }
        return alive ? "正常" : "待命"
    }

    private func heroSubtitle(alive: Bool, snap: LiveSnapshot) -> String {
        if Store.shared.sessionExpired { return "登录已过期，点下方重新登录" }
        if !vm.monitorOn { return "打开开关后自动处理签到" }
        if snap.blocked { return "登录恢复后自动继续" }
        if snap.stale { return "超过 3 分钟无响应，点立即检查恢复" }
        if vm.noClassToday() { return "今天无课" }
        return "每 \(Store.shared.pollSeconds) 秒自动检查"
    }

    private func footerStatusText() -> String {
        if Store.shared.sessionExpired { return "点此重新登录" }
        if vm.scanning && !vm.step.isEmpty { return vm.step }
        let lastAt = Store.shared.lastHeartbeatAt
        if lastAt <= 0 {
            return vm.monitorOn ? "准备首次扫描…" : "未开始"
        }
        let hm = TimeText.hm(lastAt)
        if !vm.monitorOn { return "上次 \(hm)" }
        let left = (vm.nextScanAt - Int64(Date().timeIntervalSince1970 * 1000)) / 1000
        if left > 0 {
            return "上次 \(hm) · 下次 \(String(TimeText.clock(vm.nextScanAt).prefix(5)))"
        }
        return "上次 \(hm) · 即将扫描"
    }

    // ---------------- 扫描策略 ----------------
    private var scanStrategySection: some View {
        SectionPanel("扫描策略",
                     trailing: vm.smartMode ? AnyView(
                        Button {
                            Haptic.tap()
                            vm.requestWindowMode()
                        } label: {
                            Label("按课表生成", systemImage: "wand.and.stars")
                                .font(.xy(T.caption, .semibold))
                                .foregroundColor(A.green)
                        }
                        .buttonStyle(.plain)
                     ) : nil) {
            VStack(alignment: .leading, spacing: S.m) {
                SegmentedBar(
                    items: [(true, "按时段"), (false, "全天")],
                    selection: Binding(
                        get: { vm.smartMode },
                        set: { smart in
                            if smart {
                                if vm.watchWindows.isEmpty {
                                    vm.requestWindowMode()
                                } else {
                                    vm.smartMode = true
                                    Store.shared.smartMode = true
                                }
                            } else {
                                vm.smartMode = false
                                Store.shared.smartMode = false
                            }
                        }
                    )
                )

                if vm.smartMode {
                    let wins = vm.watchWindows.sorted()
                    if wins.isEmpty {
                        HStack(spacing: S.s) {
                            Image(systemName: "info.circle")
                                .font(.system(size: 13))
                                .foregroundColor(A.orange)
                            Text("暂未设置时段，当前按全天频率扫描")
                                .font(.xy(T.caption))
                                .foregroundColor(A.orange)
                        }
                    } else {
                        VStack(spacing: 6) {
                            ForEach(wins, id: \.self) { w in
                                WatchRow(text: w) { vm.removeWindow(w) }
                                    .background(A.cardAlt)
                                    .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
                            }
                        }
                    }

                    WindowInput()

                    if !vm.windowHint.isEmpty {
                        let isErr = vm.windowHint.contains("早于") || vm.windowHint.contains("相同")
                            || vm.windowHint.contains("不是有效") || vm.windowHint.contains("格式")
                            || vm.windowHint.contains("已经有了") || vm.windowHint.contains("都要填")
                            || vm.windowHint.contains("重叠") || vm.windowHint.contains("太短")
                        Text(vm.windowHint)
                            .font(.xy(T.caption))
                            .foregroundColor(isErr ? A.red : A.stone)
                    }
                }
            }
        }
    }

    // ---------------- 监控课程 ----------------
    private var courseSection: some View {
        VStack(alignment: .leading, spacing: S.s) {
            HStack {
                Text("监控课程")
                    .font(.xy(T.label, .medium))
                    .foregroundColor(A.stone)
                Spacer()
                Text(Store.shared.allCourses ? "全部" : "\(Store.shared.selectedGroups.count) 门")
                    .font(.xy(T.caption, .medium))
                    .monospacedDigit()
                    .foregroundColor(A.stone)
            }
            .padding(.horizontal, 4)

            if vm.courses.isEmpty {
                HStack(spacing: S.m) {
                    Text("暂未同步课程列表")
                        .font(.xy(T.label))
                        .foregroundColor(A.stone)
                    Spacer()
                    ContentButton(title: "重新拉取", style: .tinted, size: .compact) {
                        Task { await vm.loadCourses() }
                    }
                }
                .padding(S.card)
                .xyCard()
            } else {
                Panel {
                    ForEach(Array(vm.courses.enumerated()), id: \.element.id) { i, c in
                        HStack(spacing: S.m) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.name)
                                    .font(.xy(T.body, .medium))
                                    .foregroundColor(A.ink)
                                    .lineLimit(1)
                                if !c.teacher.isEmpty {
                                    Text(c.teacher)
                                        .font(.xy(T.caption))
                                        .foregroundColor(A.stone)
                                }
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { isCourseEnabled(c.groupId) },
                                set: { on in toggleCourse(c.groupId, on) }
                            ))
                            .labelsHidden()
                            .tint(A.green)
                        }
                        .padding(.horizontal, S.card)
                        .padding(.vertical, 12)
                        if i < vm.courses.count - 1 { Sep(startInset: S.card) }
                    }
                }
            }
        }
    }

    private func isCourseEnabled(_ gid: String) -> Bool {
        Store.shared.allCourses || Store.shared.selectedGroups.contains(gid)
    }

    private func toggleCourse(_ gid: String, _ on: Bool) {
        var set = Store.shared.selectedGroups
        if Store.shared.allCourses {
            if on { return }
            set = Set(vm.courses.map { $0.groupId })
            Store.shared.allCourses = false
        }
        if on { set.insert(gid) } else { set.remove(gid) }
        Store.shared.enabledGroups = set
        vm.tick &+= 1
    }
}

/// 紧凑四格「HH:mm – HH:mm」时段输入
struct WindowInput: View {
    @EnvironmentObject var vm: AppModel
    @State private var h1 = "08"
    @State private var n1 = "00"
    @State private var h2 = "10"
    @State private var n2 = "00"

    var body: some View {
        HStack(spacing: 4) {
            box($h1)
            Text(":").font(.xy(T.body, .medium)).foregroundColor(A.stone)
            box($n1)
            Text("–").font(.xy(T.body)).foregroundColor(A.stone).padding(.horizontal, 2)
            box($h2)
            Text(":").font(.xy(T.body, .medium)).foregroundColor(A.stone)
            box($n2)
            Spacer(minLength: 6)
            Button {
                Haptic.tap()
                _ = vm.addWindow("\(h1):\(n1)-\(h2):\(n2)")
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(A.paper)
                    .frame(width: 40, height: 40)
                    .background(A.blue)
                    .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
            }
            .buttonStyle(PressableStyle())
        }
    }

    private func box(_ binding: Binding<String>) -> some View {
        TextField("", text: binding)
            .font(.system(size: 14, weight: .medium, design: .monospaced))
            .foregroundColor(A.ink)
            .multilineTextAlignment(.center)
            .keyboardType(.numberPad)
            .frame(width: 40, height: 40)
            .background(A.cardAlt)
            .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous)
                    .stroke(A.border, lineWidth: 0.6)
            )
            .onChange(of: binding.wrappedValue) { _, v in
                vm.clearWindowHint()
                if v.count > 2 { binding.wrappedValue = String(v.prefix(2)) }
            }
    }
}
