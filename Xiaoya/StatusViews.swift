import SwiftUI

// ============================================================
//  三格状态（对应 StatusTrio.kt）
// ============================================================

private struct Cell {
    var label: String
    var ok: Bool
    var value: String
    var hint: String
    var red: Bool = false
    var gray: Bool = false
    var note: String = ""
    var clickable: Bool = true
}

struct StatusTrio: View {
    @EnvironmentObject var vm: AppModel
    var onRetry: (() -> Void)? = nil
    var onPlanWindows: (() -> Void)? = nil
    var onOpenNotifSettings: (() -> Void)? = nil

    private func isSameDayAsNow(_ ts: Int64) -> Bool {
        guard ts > 0 else { return false }
        return Store.dateTag(ms: ts) == Store.todayTag()
    }

    var body: some View {
        let live = vm.live
        let scanBlocked = !vm.lastResult.isEmpty && PlainWords.isScanError(vm.lastResult)
        let blocked = live.blocked
        let idle = vm.lastResult.contains(TimetableWindows.IDLE_NOTE)
            || vm.lastResult.contains("没有检测到")
        let noWindow = vm.smartMode && vm.watchWindows.isEmpty
        let noClassToday = vm.noClassToday()

        let scanOk = vm.monitorOn && !live.stale && !live.neverScanned
            && !scanBlocked && !blocked
            && !live.pendingDead && !noWindow && !idle

        let results = vm.lastResults
        let (submitOk, submitValue) = Self.submitState(results: results)
        let submitNote = Self.submitNote(results: results, lastResult: vm.lastResult)

        let notifOk = NotifState.deliverable

        // ★ 文案逐字对齐 Android StatusTrio.kt（真机基准）
        let cells: [Cell] = [
            Cell(label: "扫描", ok: scanOk,
                 value: {
                     if blocked { return "已停" }
                     if !vm.monitorOn { return "监控未开启" }
                     if noWindow { return "无时段" }
                     if live.stale { return "已停" }
                     if live.pendingDead { return "启动中" }
                     if live.neverScanned { return "启动中" }
                     if idle { return "待命" }
                     if vm.scanning { return "进行中" }
                     if let e = vm.lastResult.nonEmpty, PlainWords.isScanError(e) {
                         return PlainWords.headline(e)
                     }
                     return "运行正常"
                 }(),
                 hint: {
                     if blocked { return "登录或授权恢复后才能继续" }
                     if !vm.monitorOn { return "点一下就开始" }
                     if noWindow { return "点这里按今天课表生成" }
                     if live.stale { return "点这里恢复监控" }
                     if live.pendingDead || live.neverScanned { return "点这里立即检查一次" }
                     if idle { return noClassToday ? "今天没课，先不用管" : "有课自动处理" }
                     if vm.scanning { return "正在检查签到" }
                     if let e = vm.lastResult.nonEmpty, PlainWords.isScanError(e) { return "本轮失败" }
                     return "运行正常"
                 }()),
            Cell(label: "提交", ok: submitOk,
                 value: submitValue,
                 hint: submitNote.isEmpty ? PlainWords.submitLine(results) : submitNote,
                 gray: !submitOk, clickable: false),
            Cell(label: "通知", ok: notifOk,
                 value: notifOk ? "已开" : "未开",
                 hint: notifOk ? "结果会推到这里" : "没开通知，签上了你也收不到提醒",
                 red: !notifOk),
        ]

        HStack(spacing: S.m) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, c in
                cellView(c)
            }
        }
    }

    private static func submitState(results: [ScanOutcome]) -> (Bool, String) {
        if !results.isEmpty {
            let okN = results.filter { $0.ok }.count
            return (results.allSatisfy { $0.ok }, "\(okN)/\(results.count)")
        }
        let savedAt = Store.shared.lastScanAt
        let savedNote = Store.shared.lastScanResult
        let idleNow = savedNote.contains(TimetableWindows.IDLE_NOTE)
            || savedNote.contains(TimetableWindows.STALE_NOTE)
        let today = Store.dateTag(ms: savedAt) == Store.todayTag()
        let fresh = savedAt > 0 && today && !idleNow
        guard fresh else { return (false, "暂无") }

        let raw = Store.shared.lastScanOutcomes
        let rows: [[Substring]] = raw
            .split(separator: "\n")
            .map { $0.split(separator: "|") }
        let okN = rows.filter { $0.count >= 3 && $0[2] == "1" }.count
        guard okN > 0 else { return (false, "暂无") }
        return (true, okN == rows.count ? "\(okN) 条" : "\(okN)/\(rows.count)")
    }

    private static func submitNote(results: [ScanOutcome], lastResult: String) -> String {
        if !results.isEmpty { return "" }
        if lastResult.contains(TimetableWindows.IDLE_NOTE) { return "不在时段" }
        if lastResult.contains("没有检测到") || Store.shared.lastScanResult.contains("没有检测到") {
            return "本轮无课"
        }
        return ""
    }

    /// 用 APK 的 StatusCell：独立彩边 + 右上圆点 + 彩色底
    private func cellView(_ c: Cell) -> some View {
        let tone: StatusCell.Tone = c.red ? .danger
            : (c.ok ? .ok : (c.gray ? .idle : .warn))
        return StatusCell(label: c.label, value: c.value, hint: c.hint, tone: tone)
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

// ============================================================
//  状态横幅（对应 StatusBanners.kt）
// ============================================================
struct StatusBanners: View {
    @EnvironmentObject var vm: AppModel
    var onRevive: () -> Void
    var onRelogin: () -> Void
    var onStopMonitor: () -> Void
    var onGoTimetable: () -> Void
    var onOpenNotifSettings: (() -> Void)? = nil
    @State private var keepAliveDismissed = false

    var body: some View {
        VStack(spacing: S.s) {
            let live = vm.live
            let blocked = live.blocked

            // 1) 登录过期（对应 Android StatusBanners「登录已过期，监控已暂停」两支）
            if Store.shared.sessionExpired {
                if Store.shared.hasSavedCredential {
                    banner(icon: "exclamationmark.triangle.fill",
                           title: "登录已过期，监控已暂停",
                           body: "密码还在本机，点一下就自动重新登录，不用重输。",
                           color: A.red, bg: A.redSoft,
                           action: "自动重新登录", onAction: onRelogin)
                } else {
                    banner(icon: "exclamationmark.triangle.fill",
                           title: "登录已过期，监控已暂停",
                           body: "这台设备没保存登录，需要手动登录一次。",
                           color: A.red, bg: A.redSoft,
                           action: "去登录", onAction: onRelogin)
                }
            }

            // 2) 值守服务：被杀 / 首轮 / 还没起来（对应 Android 三分支）
            if vm.monitorOn && !blocked {
                if live.stale {
                    banner(icon: "bolt.slash.fill",
                           title: "监控已停止（上次活动 \(TimeText.ago(nowMs - live.beat))），可能漏签",
                           body: "点「恢复监控」重新拉起，5 秒内会重新开始扫描。",
                           color: A.red, bg: A.redSoft,
                           action: "恢复监控", onAction: onRevive)
                } else if live.neverScanned {
                    banner(icon: "hourglass",
                           title: "正在启动监控…",
                           body: "还没跑完第一轮，稍等几秒。",
                           color: A.graphite, bg: A.cardAlt, action: nil, onAction: {})
                } else if live.pendingDead {
                    banner(icon: "hourglass",
                           title: "监控还没起来",
                           body: "点一下就能起来。",
                           color: A.graphite, bg: A.cardAlt,
                           action: "恢复监控", onAction: onRevive)
                }
            }

            // 3) 通知未开启（对应 Android 「通知未开启」）
            if !NotifState.granted {
                banner(icon: "bell.slash.fill",
                       title: "通知未开启",
                       body: "签到成功、要你补签，你都收不到提醒。开了之后这里会自己消失。",
                       color: A.orange, bg: A.orangeSoft,
                       action: "去开启", onAction: { openNotificationSettings() })
            }

            // 4) 空转：勾选的课都不在课表里（对应 Android ux-idlescan-2）
            if vm.monitorOn && live.runningNow && !blocked && !vm.smartMode && !vm.courses.isEmpty {
                let enabled = Store.shared.enabledGroups
                let targets = enabled.isEmpty ? vm.courses : vm.courses.filter { enabled.contains($0.groupId) }
                if targets.isEmpty {
                    banner(icon: "exclamationmark.circle",
                           title: "勾选的课都不在课表里，现在一节课也签不了",
                           body: "它一直在扫，白费电。回课表页把课程勾回来，或者先关掉监控。",
                           color: A.orange, bg: A.orangeSoft,
                           action: "去课表页", onAction: onGoTimetable)
                }
            }

            // 5) 今天没课但还在按旧时段跑（对应 Android ux-noclass-3）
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
                           title: "今天没课，但监控还按上次的时段在跑",
                           body: "今天不用的话，先把监控关掉就行。",
                           color: A.orange, bg: A.orangeSoft,
                           action: "关掉监控", onAction: onStopMonitor)
                }
            }

            // 6) 今天没课（对应 Android 无课时关监控的引导）
            if vm.monitorOn && !blocked && vm.noClassToday() && !vm.watchWindows.isEmpty {
                banner(icon: "calendar",
                       title: "今天没课",
                       body: "按课表今天没有要上的课，先把监控关掉就行。",
                       color: A.graphite, bg: A.cardAlt,
                       action: "关闭监控", onAction: onStopMonitor)
            }

            // 7) 没课表（对应 Android TimetableReadyBar）
            if Store.shared.jwCache.isEmpty && vm.loggedIn {
                banner(icon: "tablecells",
                       title: "还没登录学校教务系统",
                       body: "这不影响 App 里的登录和值守。去课表页登一次教务，就能同步课表。",
                       color: A.green, bg: A.greenSoft,
                       action: "去登教务", onAction: onGoTimetable)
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
        HStack(alignment: .top, spacing: S.m) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(color)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.xy(T.label, .semibold))
                    .foregroundColor(A.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(body)
                    .font(.xy(T.caption))
                    .foregroundColor(A.graphite)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let action {
                Button(action: onAction) {
                    Text(action)
                        .font(.xy(T.caption, .semibold))
                        .foregroundColor(color)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(color.opacity(0.12))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(S.m)
        .background(bg)
        .clipShape(RoundedRectangle(cornerRadius: S.radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: S.radius, style: .continuous)
                .stroke(color.opacity(0.3), lineWidth: 1)
        )
    }
}

// ============================================================
//  今日课程卡（对应 TodayCard.kt）
// ============================================================
struct TodayCard: View {
    @EnvironmentObject var vm: AppModel
    var onOpenTimetable: () -> Void

    var body: some View {
        let rows = vm.todayCourses()
        let hasTimetable = !Store.shared.jwCache.isEmpty
        // ★ 对齐 Android TodayCard：有课表但今天没课 → 显示「今天没有课」（不整卡消失）
        if rows.isEmpty && hasTimetable && vm.loggedIn {
            HStack {
                Text("今天没有课")
                    .font(.xy(T.body, .semibold))
                    .foregroundColor(A.ink)
                Spacer()
                Text("课表 ›")
                    .font(.xy(T.caption))
                    .foregroundColor(A.stone)
            }
            .padding(.horizontal, S.card)
            .padding(.vertical, 14)
            .xyCard()
            .contentShape(Rectangle())
            .onTapGesture { onOpenTimetable() }
        }
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("今天 \(rows.count) 节课")
                        .font(.xy(T.body, .semibold))
                        .foregroundColor(A.ink)
                    Spacer()
                    Text("课表 ›")
                        .font(.xy(T.caption))
                        .foregroundColor(A.stone)
                }
                .padding(.horizontal, S.card)
                .padding(.top, 14)

                let nextText = vm.nextCourseText(rows)
                if !nextText.isEmpty {
                    Text(nextText)
                        .font(.xy(T.caption, .medium))
                        .foregroundColor(A.blue)
                        .padding(.horizontal, S.card)
                        .padding(.top, 3)
                }

                VStack(spacing: 7) {
                    ForEach(rows) { r in
                        HStack(spacing: 0) {
                            Circle()
                                .fill(color(for: r.state))
                                .frame(width: 5, height: 5)
                            Spacer().frame(width: S.s)
                            Text(r.span)
                                .font(.xy(T.caption))
                                .foregroundColor(A.graphite)
                                .lineLimit(1)
                                .frame(minWidth: 88, alignment: .leading)
                                .padding(.trailing, S.m)
                            Text(r.course.name)
                                .font(.xy(13, r.isNext ? .semibold : .regular))
                                .foregroundColor(A.ink)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(r.state.label)
                                .font(.xy(T.caption, r.isNext ? .semibold : .regular))
                                .foregroundColor(color(for: r.state))
                        }
                    }
                }
                .padding(.horizontal, S.card)
                .padding(.top, 10)
                .padding(.bottom, 14)
            }
            .xyCard()
            .contentShape(Rectangle())
            .onTapGesture { onOpenTimetable() }
        }
    }

    /// 已签=绿、待签=灰、已过=橙（与 Android TodayCard 同一口径）
    private func color(for s: AppModel.TodayRow.State) -> Color {
        switch s {
        case .signed: return A.green
        case .pending: return A.stone
        case .past: return A.orange
        }
    }
}

// ============================================================
//  漏签留痕（对应 MissTraceCard.kt）
// ============================================================
struct MissTraceCard: View {
    @EnvironmentObject var vm: AppModel

    var body: some View {
        let traces = Store.shared.missTraces().filter { !$0.seen }
        if !traces.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(A.red)
                    Text(traces.count > 1 ? MissGuard.traceSummary(traces.count)
                                          : MissGuard.traceTitle(course: traces[0].course,
                                                                 window: traces[0].window))
                        .font(.xy(T.label, .semibold))
                        .foregroundColor(A.ink)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, S.card)
                .padding(.top, S.m)
                .padding(.bottom, 6)

                Text(MissGuard.TRACE_BODY + MissGuard.TRACE_SUB)
                    .font(.xy(T.caption))
                    .foregroundColor(A.graphite)
                    .padding(.horizontal, S.card)
                    .padding(.bottom, S.m)

                ForEach(traces) { t in
                    if t.key != traces[0].key {
                        HStack {
                            Text(t.course)
                                .font(.xy(T.caption))
                                .foregroundColor(A.graphite)
                            Spacer()
                            Text(t.window)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(A.stone)
                        }
                        .padding(.horizontal, S.card)
                        .padding(.bottom, 6)
                    }
                }

                Button {
                    for t in traces { Store.shared.markMissTraceSeen(t.key) }
                    vm.tick &+= 1
                } label: {
                    Text("我知道了")
                        .font(.xy(T.caption, .medium))
                        .foregroundColor(A.graphite)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(A.cardAlt)
                }
                .buttonStyle(.plain)
            }
            .xyCard()
            .overlay(
                RoundedRectangle(cornerRadius: S.radiusContainer, style: .continuous)
                    .stroke(A.red.opacity(0.28), lineWidth: 1)
            )
        }
    }
}

// ============================================================
//  课表就绪引导（对应 TimetableReadyBar）
// ============================================================
struct TimetableReadyBar: View {
    @EnvironmentObject var vm: AppModel
    var onGoTimetable: () -> Void

    var body: some View {
        if Store.shared.jwCache.isEmpty && vm.loggedIn {
            Button(action: onGoTimetable) {
                HStack(spacing: S.m) {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(A.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("先把课表同步一下")
                            .font(.xy(T.label, .semibold))
                            .foregroundColor(A.ink)
                        Text("有课表才知道什么时候该守着")
                            .font(.xy(T.caption))
                            .foregroundColor(A.stone)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(A.stone)
                }
                .padding(S.m)
                .background(A.cardAlt)
                .clipShape(RoundedRectangle(cornerRadius: S.radius, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }
}
