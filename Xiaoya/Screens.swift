import SwiftUI

/// 未登录时的占位引导（不是登录页，只是提示）
struct NotSignedInCard: View {
    @EnvironmentObject var vm: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: S.s) {
            Text("还没连上学校账号")
                .font(.xy(T.body, .semibold))
                .foregroundColor(A.ink)
            Text("签到监控用的是星火慕课账号。到设置页登录一次就能开始。")
                .font(.xy(T.label))
                .foregroundColor(A.graphite)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                Haptic.tap()
                vm.navTab = 4
            } label: {
                Text("去设置页登录")
                    .font(.xy(T.label, .semibold))
                    .foregroundColor(A.green)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(S.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .xyCard()
    }
}

// ============================================================
//  主界面 —— 对应 HomeScreen
// ============================================================
struct HomeScreen: View {
    @EnvironmentObject var vm: AppModel

    var body: some View {
        VStack(spacing: 0) {
            hero
            Sep()
            tabBar
            Sep()
            content
        }
        .hardBackdrop()
        .sheet(isPresented: $vm.slotPlanShowing) {
            SlotPlanSheet()
                .environmentObject(vm)
                .presentationDetents([.medium])
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: S.s)
            // ★ 恢复 APK 的 hero 结构：眉标在上、大标题在下
            //   （上一版我按"通用设计规范"删掉了眉标，反而丢了原生识别度）
            VStack(alignment: .leading, spacing: 2) {
                Text("宁夏理工学院 · 星火慕课")
                    .font(.xy(11.5, .medium))
                    .foregroundColor(A.stone)
                    .tracking(1.6)
                Text("小雅助手")
                    .font(.system(size: T.hero, weight: .black))
                    .foregroundColor(A.ink)
                    .tracking(0.5)
            }
            Spacer().frame(height: S.m)

            let snap = vm.live
            let alive = snap.runningNow && !snap.blocked
            HStack(spacing: S.s) {
                Text(Store.shared.savedAccount.isEmpty ? "未登录" : Store.shared.savedAccount)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(A.graphite)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(A.cardAlt)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(A.border, lineWidth: 1))

                let topText: String = {
                    if !vm.monitorOn { return "监控未开启" }
                    if snap.blocked { return "已停" }
                    if alive { return "监控中" }
                    if snap.stale { return "已停" }
                    if snap.pendingDead || snap.neverScanned { return "启动中" }
                    return "监控未开启"
                }()
                let topColor: Color = {
                    if !vm.monitorOn { return A.stone }
                    if snap.blocked { return A.red }
                    if alive { return A.green }
                    return A.orange
                }()
                Text(topText)
                    .font(.xy(11, .semibold))
                    .foregroundColor(topColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(alive ? A.greenSoft : A.cardAlt)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(alive ? A.green.opacity(0.4) : A.border, lineWidth: 1))
                Spacer()
            }
            Spacer().frame(height: S.m)
        }
        .padding(.horizontal, S.page)
    }

    private var tabBar: some View {
        let tabs = ["签到", "雨课堂", "课表", "日志", "设置", "AI"]
        return GeometryReader { geo in
            let segW = geo.size.width / CGFloat(tabs.count)
            let pillW = segW * 0.86
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: S.radiusContainer, style: .continuous)
                    .fill(A.cardAlt)
                    .overlay(
                        RoundedRectangle(cornerRadius: S.radiusContainer, style: .continuous)
                            .stroke(A.border, lineWidth: 1)
                    )
                    .frame(width: pillW, height: 38)
                    .offset(x: segW * CGFloat(vm.navTab) + (segW - pillW) / 2)
                    .animation(.spring(response: 0.32, dampingFraction: 0.80), value: vm.navTab)

                HStack(spacing: 0) {
                    ForEach(Array(tabs.enumerated()), id: \.offset) { i, name in
                        Button {
                            withAnimation(.easeOut(duration: 0.16)) { vm.navTab = i }
                        } label: {
                            // ★ 6 个 Tab 比原来的 5 个更挤：字号从 body(14.5) 降到 12.5，
                            //   并允许极端情况下缩排，避免"雨课堂"被截成"雨课…"
                            Text(name)
                                .font(.xy(12.5, vm.navTab == i ? .semibold : .regular))
                                .foregroundColor(vm.navTab == i ? A.ink : A.graphite)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(height: 38)
        }
        .frame(height: 38)
        .padding(.horizontal, S.m)
        .padding(.vertical, S.s)
        .background(A.paper)
    }

    @ViewBuilder
    private var content: some View {
        switch vm.navTab {
        case 0: SignTab()
        case 1: YuketangTab()
        case 2: TimetableView()
        case 3: LogView()
        case 4: SettingsView()
        default: AgentView()
        }
    }
}

// ============================================================
//  签到页 —— 对应 SignTab
// ============================================================
struct SignTab: View {
    @EnvironmentObject var vm: AppModel

    var body: some View {
        ScrollView {
            VStack(spacing: S.l) {
                PageHeader(title: "自动监控")

                if !vm.loggedIn {
                    NotSignedInCard()
                }

                StatusBanners(
                    onRevive: {
                        if !vm.monitorOn { vm.startMonitor() }
                        vm.signNow()
                    },
                    onRelogin: { Task { _ = await vm.autoRelogin() } },
                    onStopMonitor: { vm.stopMonitor() },
                    onGoTimetable: { vm.navTab = 2 }
                )

                StatusTrio()

                TimetableReadyBar(onGoTimetable: { vm.navTab = 2 })

                TodayCard(onOpenTimetable: { vm.navTab = 2 })

                MissTraceCard()

                statusCard

                scanModeCard

                // 主按钮：按内容定宽，不再 100% 拉满
                HStack(spacing: S.s) {
                    ContentButton(title: vm.scanning ? "检查中" : "立即检查一次",
                                  style: .filled) {
                        vm.signNow()
                    }
                    if vm.scanning {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: A.text3))
                            .scaleEffect(0.8)
                    }
                    Spacer(minLength: 0)
                }

                courseSection

                Spacer().frame(height: 28)
            }
            .padding(.horizontal, S.page)
            .frame(maxWidth: G.maxContent)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var statusCard: some View {
        let snap = vm.live
        let alive = snap.runningNow && !snap.blocked
        let noClass = vm.noClassToday()

        return HighlightPanel(active: vm.monitorOn && alive) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    let liveText: String = {
                        if !vm.monitorOn { return "监控未开启" }
                        if snap.blocked { return "已停" }
                        if alive {
                            return vm.smartMode && !vm.watchWindows.isEmpty
                                ? "正在监控 · 按时段" : "正在监控 · 全天"
                        }
                        if snap.stale { return "已停" }
                        if snap.pendingDead || snap.neverScanned { return "启动中" }
                        return "监控未开启"
                    }()
                    let liveColor: Color = {
                        if !vm.monitorOn { return A.stone }
                        if snap.blocked { return A.red }
                        if alive { return A.green }
                        return A.orange
                    }()
                    StatusDot(color: liveColor, text: liveText,
                              textColor: vm.monitorOn ? A.ink : A.graphite)
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { vm.monitorOn },
                        set: { on in vm.toggleMonitor(on) }
                    ))
                    .labelsHidden()
                    .tint(A.green)
                }
                Spacer().frame(height: 10)
                Text(subLine(alive: alive, snap: snap, noClass: noClass))
                    .font(.system(size: T.caption))
                    .foregroundColor(A.graphite)
                    .lineSpacing(3)

                let shown = statusLineText()
                if !shown.isEmpty {
                    Spacer().frame(height: 12)
                    VStack(alignment: .leading, spacing: 0) {
                        let expired = Store.shared.sessionExpired
                        Text(expired ? "登录已过期 · 点此重新登录" : shown)
                            .font(.xy(T.caption, expired ? .medium : .regular))
                            .foregroundColor(expired ? A.orange : A.graphite)
                            .lineLimit(1)
                        if !expired && vm.monitorOn {
                            Spacer().frame(height: 5)
                            let lastAt = Store.shared.lastHeartbeatAt
                            let shouldScan = !vm.smartMode || vm.watchWindows.isEmpty
                                || WatchWindow.inWindow(WatchWindow.parse(vm.watchWindows))
                            let stale = shouldScan && lastAt > 0
                                && Int64(Date().timeIntervalSince1970 * 1000) - lastAt > 180_000
                            let hbText = lastAt <= 0 ? "正在启动监控…"
                                : "上次扫描 " + TimeText.hm(lastAt)
                            Text(stale
                                 ? "\(hbText) · 已超过 3 分钟没动静，点这里恢复监控"
                                 : (shouldScan ? hbText : "\(hbText) · 当前不在监控时段"))
                                .font(.system(size: T.caption))
                                .foregroundColor(stale ? A.orange : A.stone)
                        }
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(A.cardAlt)
                    .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
                    .onTapGesture {
                        if Store.shared.sessionExpired { vm.relogin() }
                    }
                }
            }
            .padding(S.card)
        }
    }

    private func subLine(alive: Bool, snap: LiveSnapshot, noClass: Bool) -> String {
        if !vm.monitorOn { return "都设置好了，打开开关就开始签到" }
        if snap.blocked { return "登录或授权恢复后才能继续" }
        if snap.stale { return "点这里恢复监控" }
        if snap.pendingDead { return "点这里立即检查一次" }
        if snap.neverScanned { return "正在启动监控…" }
        if noClass { return "今天没课，先不用管" }
        return "有课开签会自动处理"
    }

    private func statusLineText() -> String {
        if vm.manualResultFresh() && !vm.statusLine.isEmpty { return vm.statusLine }
        if vm.scanning && !vm.step.isEmpty { return vm.step }
        if vm.monitorOn {
            let left = (vm.nextScanAt - Int64(Date().timeIntervalSince1970 * 1000)) / 1000
            let base = vm.lastResult.isEmpty ? "正在启动监控…" : vm.lastResult
            let waiting = base.contains("待命")
                || base.contains(TimetableWindows.IDLE_NOTE)
                || base.contains(TimetableWindows.STALE_NOTE)
            if waiting { return base }
            return base + "  ·  " + (left > 0
                ? "下次 " + String(TimeText.clock(vm.nextScanAt).prefix(5))
                : "即将扫描")
        }
        return vm.statusLine
    }

    private var scanModeCard: some View {
        let snap = vm.live
        return HighlightPanel(active: vm.monitorOn && vm.smartMode && snap.runningNow && !snap.blocked) {
            VStack(alignment: .leading, spacing: 0) {
                Text("扫描模式")
                    .font(.xy(T.body, .medium))
                    .foregroundColor(A.ink)
                Spacer().frame(height: 4)
                Text(modeSub)
                    .font(.system(size: T.caption))
                    .foregroundColor(A.graphite)
                    .lineSpacing(2)
                Spacer().frame(height: 14)

                HStack(spacing: 9) {
                    modeChip(title: "按时段", sub: "省电 · 防风控",
                             selected: vm.monitorOn && vm.smartMode,
                             enabled: vm.monitorOn) {
                        vm.requestWindowMode()
                    }
                    modeChip(title: "全天", sub: "持续扫描",
                             selected: vm.monitorOn && !vm.smartMode,
                             enabled: vm.monitorOn) {
                        vm.smartMode = false
                        Store.shared.smartMode = false
                    }
                }

                if vm.smartMode {
                    Spacer().frame(height: 16)
                    let wins = vm.watchWindows.sorted()
                    if wins.isEmpty {
                        Text("没有时段，实际按全天频率在扫（更耗电）。填一个时段，或回上面点「按时段」按课表生成。")
                            .font(.system(size: T.caption))
                            .foregroundColor(A.orange)
                    } else {
                        VStack(spacing: S.s) {
                            ForEach(wins, id: \.self) { w in
                                WatchRow(text: w) { vm.removeWindow(w) }
                                    .background(A.cardAlt)
                                    .clipShape(RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous))
                            }
                        }
                    }
                    Spacer().frame(height: S.m)
                    WindowInput()
                    if !vm.windowHint.isEmpty {
                        Spacer().frame(height: S.s)
                        let isErr = vm.windowHint.hasPrefix("格式") || vm.windowHint.hasPrefix("开始")
                            || vm.windowHint.hasPrefix("结束") || vm.windowHint.contains("早于")
                            || vm.windowHint.contains("不能相同") || vm.windowHint.contains("不是有效")
                            || vm.windowHint.contains("已经有了") || vm.windowHint.contains("都要填")
                            || vm.windowHint.contains("重叠") || vm.windowHint.contains("太短")
                        Text(vm.windowHint)
                            .font(.xy(T.caption))
                            .foregroundColor(isErr ? A.red : A.stone)
                    }
                }
            }
            .padding(S.card)
        }
    }

    private var modeSub: String {
        if !vm.monitorOn { return "先打开上方监控开关，再选择扫描方式" }
        if vm.smartMode && vm.watchWindows.isEmpty {
            return "还没有时段，实际按全天频率在扫——更耗电，也更容易被平台注意到。点「按时段」按今天课表生成"
        }
        if vm.smartMode { return "只在上课时段扫描，其余时间不发请求" }
        return "全天每 \(Store.shared.pollSeconds) 秒扫一次，更耗电、被平台注意的概率也更高"
    }

    private func modeChip(title: String, sub: String, selected: Bool, enabled: Bool,
                          action: @escaping () -> Void) -> some View {
        Button(action: { if enabled { action() } }) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.xy(T.label, .semibold))
                    .foregroundColor(selected ? A.ink : (enabled ? A.graphite : A.stone))
                Text(sub)
                    .font(.xy(T.micro))
                    .foregroundColor(A.stone)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(selected ? A.blueSoft : A.cardAlt)
            .clipShape(RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous)
                    .stroke(selected ? A.green.opacity(0.5) : A.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.55)
    }

    private var courseSection: some View {
        VStack(alignment: .leading, spacing: S.m) {
            Spacer().frame(height: 8)
            HStack {
                Text("监控的课程")
                    .font(.xy(12, .semibold))
                    .foregroundColor(A.stone)
                    
                Spacer()
                Text(Store.shared.allCourses ? "全部" : "\(Store.shared.selectedGroups.count) 门")
                    .font(.xy(12))
                    .foregroundColor(A.stone)
            }

            if vm.courses.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text("还没拉到课程")
                        .font(.xy(T.subhead, .medium))
                        .foregroundColor(A.ink)
                    Spacer().frame(height: 5)
                    Text("签到是按课程列表走的。这里空着就先没有任何课会被监控——点下面重试；一直空就是登录状态有问题。")
                        .font(.system(size: T.caption))
                        .foregroundColor(A.graphite)
                    Spacer().frame(height: 10)
                    Button("重新拉取课程") {
                        Task { await vm.loadCourses() }
                    }
                    .font(.xy(T.label, .semibold))
                    .foregroundColor(A.blue)
                }
                .padding(S.card)
                .frame(maxWidth: .infinity, alignment: .leading)
                .xyCard()
            } else {
                Panel {
                    ForEach(Array(vm.courses.enumerated()), id: \.element.id) { i, c in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(c.name)
                                    .font(.xy(T.body))
                                    .foregroundColor(A.ink)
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
                        .padding(.vertical, 13)
                        if i < vm.courses.count - 1 { Sep(startInset: 16) }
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
            // 从"全部"切到显式：先放入所有课，再移除/保留
            if on { return }
            set = Set(vm.courses.map { $0.groupId })
            Store.shared.allCourses = false
        }
        if on { set.insert(gid) } else { set.remove(gid) }
        Store.shared.enabledGroups = set
        vm.tick &+= 1
    }
}

/// 四格「时:分–时:分」输入
struct WindowInput: View {
    @EnvironmentObject var vm: AppModel
    @State private var h1 = "08"
    @State private var n1 = "00"
    @State private var h2 = "10"
    @State private var n2 = "00"

    var body: some View {
        HStack(spacing: 2) {
            box($h1); Text(":").font(.xy(T.body)).foregroundColor(A.stone)
            box($n1)
            Text("–").font(.xy(T.body)).foregroundColor(A.stone).padding(.horizontal, S.xs)
            box($h2); Text(":").font(.xy(T.body)).foregroundColor(A.stone)
            box($n2)
            Spacer().frame(width: S.s)
            Button {
                _ = vm.addWindow("\(h1):\(n1)-\(h2):\(n2)")
            } label: {
                Text("添加")
                    .font(.xy(T.label, .semibold))
                    .foregroundColor(A.ink)
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .background(A.cardAlt)
                    .clipShape(RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous)
                            .stroke(A.border, lineWidth: 1)
                    )
            }
            .buttonStyle(PressableStyle())
        }
    }

    private func box(_ binding: Binding<String>) -> some View {
        TextField("", text: binding)
            .font(.system(size: 14, design: .monospaced))
            .foregroundColor(A.ink)
            .multilineTextAlignment(.center)
            .keyboardType(.numberPad)
            .frame(width: 40, height: 40)
            .background(A.cardAlt)
            .clipShape(RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous)
                    .stroke(A.border, lineWidth: 1)
            )
            .onChange(of: binding.wrappedValue) { _, v in
                vm.clearWindowHint()
                if v.count > 2 { binding.wrappedValue = String(v.prefix(2)) }
            }
    }
}

