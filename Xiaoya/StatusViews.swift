import SwiftUI

// ============================================================
//  三格状态（保留供外部复用 + 提供给主控卡的汇总工具方法）
// ============================================================

private struct Cell {
    var label: String
    var ok: Bool
    var value: String
    var hint: String
    var red: Bool = false
    var gray: Bool = false
}

struct StatusTrio: View {
    @EnvironmentObject var vm: AppModel
    var onRetry: (() -> Void)? = nil
    var onPlanWindows: (() -> Void)? = nil
    var onOpenNotifSettings: (() -> Void)? = nil

    static func submitSummary(results: [ScanOutcome]) -> (Bool, String) {
        if !results.isEmpty {
            let okN = results.filter { $0.ok }.count
            if okN == 0 { return (false, "待处理") }
            return (true, okN == results.count ? "\(okN) 条" : "\(okN)/\(results.count)")
        }
        let raw = Store.shared.lastScanOutcomes
        let rows: [[Substring]] = raw
            .split(separator: "\n")
            .map { $0.split(separator: "|") }
        let okN = rows.filter { $0.count >= 3 && $0[2] == "1" }.count
        guard okN > 0 else { return (false, "暂无") }
        return (true, okN == rows.count ? "\(okN) 条" : "\(okN)/\(rows.count)")
    }

    var body: some View {
        let live = vm.live
        let scanBlocked = !vm.lastResult.isEmpty && PlainWords.isScanError(vm.lastResult)
        let blocked = live.blocked
        let idle = vm.lastResult.contains(TimetableWindows.IDLE_NOTE)
            || vm.lastResult.contains("没有检测到")
        let noWindow = vm.smartMode && vm.watchWindows.isEmpty

        let scanOk = vm.monitorOn && !live.stale && !live.neverScanned
            && !scanBlocked && !blocked
            && !live.pendingDead && !noWindow && !idle

        let (submitOk, submitValue) = Self.submitSummary(results: vm.lastResults)
        let notifOk = NotifState.deliverable

        let cells: [Cell] = [
            Cell(label: "扫描", ok: scanOk,
                 value: blocked || live.stale ? "已停" : (!vm.monitorOn ? "已关闭" : (idle ? "待命" : "正常")),
                 hint: ""),
            Cell(label: "提交", ok: submitOk, value: submitValue, hint: "", gray: !submitOk),
            Cell(label: "通知", ok: notifOk, value: notifOk ? "已开" : "未开", hint: "", red: !notifOk),
        ]

        HStack(spacing: S.s) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, c in
                let tone: StatusCell.Tone = c.red ? .danger
                    : (c.ok ? .ok : (c.gray ? .idle : .warn))
                StatusCell(label: c.label, value: c.value, hint: c.hint, tone: tone)
            }
        }
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

// ============================================================
//  状态横幅 —— 只在异常或需操作时出现，去冗余旁白
// ============================================================
struct StatusBanners: View {
    @EnvironmentObject var vm: AppModel
    var onRevive: () -> Void
    var onRelogin: () -> Void
    var onStopMonitor: () -> Void
    var onGoTimetable: () -> Void
    var onOpenNotifSettings: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: S.s) {
            let live = vm.live
            let blocked = live.blocked

            // 1) 登录过期
            if Store.shared.sessionExpired {
                banner(icon: "exclamationmark.triangle.fill",
                       title: "登录已过期",
                       body: Store.shared.hasSavedCredential ? "可一键静默重登" : "请重新登录学校账号",
                       color: A.red, bg: A.redSoft,
                       action: Store.shared.hasSavedCredential ? "自动重登" : "去登录",
                       onAction: onRelogin)
            }

            // 2) 值守中断
            if vm.monitorOn && !blocked {
                if live.stale {
                    banner(icon: "bolt.slash.fill",
                           title: "监控已中断（\(TimeText.ago(nowMs - live.beat))）",
                           body: "可能漏签，建议立即恢复",
                           color: A.red, bg: A.redSoft,
                           action: "恢复", onAction: onRevive)
                } else if live.neverScanned {
                    banner(icon: "hourglass",
                           title: "正在启动首轮扫描…",
                           body: "",
                           color: A.graphite, bg: A.cardAlt, action: nil, onAction: {})
                } else if live.pendingDead {
                    banner(icon: "hourglass",
                           title: "等待恢复扫描",
                           body: "",
                           color: A.orange, bg: A.orangeSoft,
                           action: "立即检查", onAction: onRevive)
                }
            }

            // 3) 通知未开启
            if !NotifState.granted {
                banner(icon: "bell.slash.fill",
                       title: "系统通知未开启",
                       body: "签到与补签提醒将无法送达",
                       color: A.orange, bg: A.orangeSoft,
                       action: "去开启", onAction: { openNotificationSettings() })
            }

            // 4) 空转：所选课程不在课表
            if vm.monitorOn && live.runningNow && !blocked && !vm.smartMode && !vm.courses.isEmpty {
                let enabled = Store.shared.enabledGroups
                let targets = enabled.isEmpty ? vm.courses : vm.courses.filter { enabled.contains($0.groupId) }
                if targets.isEmpty {
                    banner(icon: "exclamationmark.circle",
                           title: "已选课程均不在当前课表",
                           body: "",
                           color: A.orange, bg: A.orangeSoft,
                           action: "看课表", onAction: onGoTimetable)
                }
            }

            // 5) 今天无课但按旧时段跑
            if vm.monitorOn && live.runningNow && !blocked && vm.smartMode {
                let jwC = MissGuard.coursesFromCache(Store.shared.jwCache)
                let week = MissGuard.currentWeek(termStartMs: Store.shared.termStartMs,
                                                manualWeek: Store.shared.timetableWeek)
                let stale = TimetableWindows.runsOnStaleWindowsToday(
                    courses: jwC, weekday: MissGuard.weekday(), week: week,
                    summer: Store.shared.summerTime,
                    watchWindows: Store.shared.watchWindows,
                    watchPlanDate: Store.shared.watchPlanDate)
                if stale {
                    banner(icon: "calendar",
                           title: "今天无课，仍在沿用旧时段",
                           body: "",
                           color: A.orange, bg: A.orangeSoft,
                           action: "关监控", onAction: onStopMonitor)
                }
            }

            // 6) 今天没课
            if vm.monitorOn && !blocked && vm.noClassToday() && !vm.watchWindows.isEmpty {
                banner(icon: "calendar",
                       title: "今天无课",
                       body: "",
                       color: A.graphite, bg: A.cardAlt,
                       action: "关监控", onAction: onStopMonitor)
            }
        }
    }

    private var nowMs: Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    private func openNotificationSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func banner(icon: String, title: String, body: String,
                        color: Color, bg: Color,
                        action: String?, onAction: @escaping () -> Void) -> some View {
        HStack(alignment: .center, spacing: S.m) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.xy(T.label, .semibold))
                    .foregroundColor(A.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if !body.isEmpty {
                    Text(body)
                        .font(.xy(T.caption))
                        .foregroundColor(A.graphite)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if let action {
                Button {
                    Haptic.tap()
                    onAction()
                } label: {
                    Text(action)
                        .font(.xy(T.caption, .semibold))
                        .foregroundColor(color)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(color.opacity(0.14))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(bg)
        .clipShape(RoundedRectangle(cornerRadius: S.radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: S.radius, style: .continuous)
                .stroke(color.opacity(0.24), lineWidth: 0.6)
        )
    }
}

// ============================================================
//  今日课程卡 —— 时间对齐 + 状态胶囊
// ============================================================
struct TodayCard: View {
    @EnvironmentObject var vm: AppModel
    var onOpenTimetable: () -> Void

    var body: some View {
        let rows = vm.todayCourses()
        let hasTimetable = !Store.shared.jwCache.isEmpty

        if rows.isEmpty && hasTimetable && vm.loggedIn {
            Button(action: onOpenTimetable) {
                HStack {
                    Label("今天无课", systemImage: "calendar")
                        .font(.xy(T.body, .medium))
                        .foregroundColor(A.ink)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(A.stone)
                }
                .padding(S.card)
                .xyCard()
            }
            .buttonStyle(.plain)
        }

        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: S.s) {
                HStack(alignment: .firstTextBaseline) {
                    Text("今日课程")
                        .font(.xy(T.label, .medium))
                        .foregroundColor(A.stone)
                    let nextText = vm.nextCourseText(rows)
                    if !nextText.isEmpty {
                        Text("· " + nextText)
                            .font(.xy(T.caption, .medium))
                            .foregroundColor(A.green)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button {
                        Haptic.tap()
                        onOpenTimetable()
                    } label: {
                        HStack(spacing: 3) {
                            Text("课表")
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .font(.xy(T.caption, .medium))
                        .foregroundColor(A.stone)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 4)

                Panel {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { idx, r in
                        HStack(spacing: S.m) {
                            Text(r.span)
                                .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                                .foregroundColor(r.isNext ? A.ink : A.stone)
                                .frame(width: 90, alignment: .leading)

                            Text(r.course.name)
                                .font(.xy(T.body, r.isNext ? .semibold : .regular))
                                .foregroundColor(A.ink)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            Pill(
                                text: r.state.label,
                                fg: color(for: r.state),
                                bg: softBg(for: r.state)
                            )
                        }
                        .padding(.horizontal, S.card)
                        .padding(.vertical, 12)
                        if idx < rows.count - 1 { Sep(startInset: S.card) }
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { onOpenTimetable() }
            }
        }
    }

    private func color(for s: AppModel.TodayRow.State) -> Color {
        switch s {
        case .signed: return A.green
        case .pending: return A.stone
        case .past: return A.orange
        }
    }

    private func softBg(for s: AppModel.TodayRow.State) -> Color {
        switch s {
        case .signed: return A.greenSoft
        case .pending: return A.cardAlt
        case .past: return A.orangeSoft
        }
    }
}

// ============================================================
//  漏签留痕卡
// ============================================================
struct MissTraceCard: View {
    @EnvironmentObject var vm: AppModel

    var body: some View {
        let traces = Store.shared.missTraces().filter { !$0.seen }
        if !traces.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: S.s) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(A.red)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(traces.count > 1 ? MissGuard.traceSummary(traces.count)
                                              : MissGuard.traceTitle(course: traces[0].course,
                                                                     window: traces[0].window))
                            .font(.xy(T.label, .semibold))
                            .foregroundColor(A.ink)
                        Text("未查到签到记录，请检查能否补签")
                            .font(.xy(T.caption))
                            .foregroundColor(A.graphite)
                    }
                    Spacer(minLength: 0)
                    Button {
                        Haptic.tap()
                        for t in traces { Store.shared.markMissTraceSeen(t.key) }
                        vm.tick &+= 1
                    } label: {
                        Text("知道了")
                            .font(.xy(T.caption, .semibold))
                            .foregroundColor(A.ink)
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .background(A.cardAlt)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, S.card)
                .padding(.vertical, 13)

                if traces.count > 1 {
                    Sep(startInset: S.card)
                    VStack(spacing: 6) {
                        ForEach(traces) { t in
                            HStack {
                                Text(t.course)
                                    .font(.xy(T.caption, .medium))
                                    .foregroundColor(A.graphite)
                                Spacer()
                                Text(t.window)
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundColor(A.stone)
                            }
                        }
                    }
                    .padding(.horizontal, S.card)
                    .padding(.vertical, 10)
                }
            }
            .xyCard()
            .overlay(
                RoundedRectangle(cornerRadius: S.radius, style: .continuous)
                    .stroke(A.red.opacity(0.32), lineWidth: 0.8)
            )
        }
    }
}

// ============================================================
//  未同步课表引导条
// ============================================================
struct TimetableReadyBar: View {
    @EnvironmentObject var vm: AppModel
    var onGoTimetable: () -> Void

    var body: some View {
        if Store.shared.jwCache.isEmpty && vm.loggedIn {
            Button {
                Haptic.tap()
                onGoTimetable()
            } label: {
                HStack(spacing: S.m) {
                    Image(systemName: "calendar.badge.plus")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(A.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("同步教务课表")
                            .font(.xy(T.body, .semibold))
                            .foregroundColor(A.ink)
                        Text("同步后自动排期并监测漏签")
                            .font(.xy(T.caption))
                            .foregroundColor(A.stone)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(A.stone)
                }
                .padding(S.card)
                .xyCard()
            }
            .buttonStyle(.plain)
        }
    }
}
