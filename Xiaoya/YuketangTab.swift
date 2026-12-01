import SwiftUI
import UIKit

/// 雨课堂签到页 —— 内嵌于签到中心「雨课堂」分段
struct YuketangTab: View {
    @State private var onLessons: [YuketangAPI.OnLesson] = []
    @State private var loading = false
    @State private var err = ""
    @State private var authExpired = false
    @State private var busyId = ""
    @State private var results: [String: YuketangAPI.SignResult] = [:]
    @State private var lastChecked: Int64 = 0
    @State private var inviteCode = ""
    @State private var inviteMsg = ""
    @State private var showSettings = false
    @State private var showQR = false
    @State private var statusHint = ""
    @State private var detectVia = ""

    /// 作业预警
    @State private var homework: [YuketangAPI.Homework] = []
    @State private var hwLoading = false
    @State private var hwSyncedAt: Date? = nil
    @State private var hwError = ""

    /// 自动签到
    @State private var autoOn = UserDefaults.standard.bool(forKey: "yt_auto_on")
    @State private var cooldown: [String: Date] = [:]
    @State private var autoTask: Task<Void, Never>? = nil
    @State private var dynBackoff: [String: Date] = [:]

    private var configured: Bool { YuketangAPI.configured }

    var body: some View {
        ScrollView {
            VStack(spacing: S.l) {
                if !configured {
                    setupCard
                    if Demo.enabled { homeworkPanel }
                } else if authExpired {
                    expiredCard
                } else {
                    heroCard
                    homeworkPanel
                    lessonSection
                    auxToolsSection
                }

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
            if configured { await refresh() }
        }
        .sheet(isPresented: $showSettings) {
            YuketangSettingsView()
        }
        .sheet(isPresented: $showQR) {
            YuketangQRView(lessons: onLessons) { r in
                if let first = onLessons.first {
                    results[first.lessonId] = r
                }
            }
        }
        .task {
            if configured { await refresh() }
            else if Demo.enabled { await refreshHomework() }
            // 前台每 30 秒刷新一次在课状态（即使自动签到关闭，也不会停在旧状态）
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                if configured { await lightRefresh() }
            }
        }
        .onAppear {
            if configured && autoOn { startAuto() }
        }
        .onDisappear { autoTask?.cancel(); autoTask = nil }
    }

    // MARK: - 未连接 / 登录失效

    private var setupCard: some View {
        Panel {
            VStack(spacing: S.m) {
                Image(systemName: "link.badge.plus")
                    .font(.system(size: 30, weight: .light))
                    .foregroundColor(A.green)
                    .frame(width: 60, height: 60)
                    .background(A.greenSoft)
                    .clipShape(Circle())

                VStack(spacing: 4) {
                    Text("连接雨课堂")
                        .font(.xy(18, .bold))
                        .foregroundColor(A.ink)
                    Text("网页登录一次后，开课自动检测并签到")
                        .font(.xy(T.label))
                        .foregroundColor(A.stone)
                        .multilineTextAlignment(.center)
                }

                PrimaryButton(text: "去登录") {
                    showSettings = true
                }
                .padding(.top, 4)
            }
            .padding(24)
        }
    }

    private var expiredCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: S.m) {
                HStack(spacing: S.s) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(A.red)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("登录已失效")
                            .font(.xy(T.h2, .semibold))
                            .foregroundColor(A.ink)
                        Text("会话已过期，重新登录即可恢复检测")
                            .font(.xy(T.caption))
                            .foregroundColor(A.stone)
                    }
                }
                HStack(spacing: S.s) {
                    ContentButton(title: "重新登录", style: .filled, size: .compact) {
                        showSettings = true
                    }
                    ContentButton(title: "重试", style: .ghost, size: .compact) {
                        Task { await refresh() }
                    }
                }
            }
            .padding(S.card)
        }
    }

    // MARK: - 主控卡（课堂状态 + 自动签到合二为一）

    private var heroCard: some View {
        let live = !onLessons.isEmpty
        return HighlightPanel(active: live || autoOn) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: S.m) {
                    ZStack {
                        Circle()
                            .fill((live ? A.green : A.stone).opacity(0.16))
                            .frame(width: 36, height: 36)
                        Circle()
                            .fill(live ? A.green : A.stone)
                            .frame(width: 10, height: 10)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(live ? "正在上课 · \(onLessons.count) 堂" : (loading ? "正在检测课堂…" : "当前无课"))
                            .font(.xy(18, .bold))
                            .foregroundColor(A.ink)
                        if lastChecked > 0 {
                            Text("上次 " + TimeText.hm(lastChecked)
                                 + (detectVia.isEmpty ? "" : " · " + shortVia))
                                .font(.xy(T.caption))
                                .monospacedDigit()
                                .foregroundColor(A.stone)
                        }
                    }

                    Spacer(minLength: 8)

                    Button {
                        Haptic.tap()
                        Task { await refresh() }
                    } label: {
                        Group {
                            if loading {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: A.green))
                                    .scaleEffect(0.75)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(A.ink)
                            }
                        }
                        .frame(width: 38, height: 38)
                        .background(A.cardAlt)
                        .clipShape(Circle())
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(loading)

                    Button {
                        Haptic.tap()
                        showSettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(A.graphite)
                            .frame(width: 38, height: 38)
                            .background(A.cardAlt)
                            .clipShape(Circle())
                    }
                    .buttonStyle(PressableStyle())
                }
                .padding(S.card)

                if !err.isEmpty {
                    Text(err)
                        .font(.xy(T.caption))
                        .foregroundColor(A.orange)
                        .padding(.horizontal, S.card)
                        .padding(.bottom, S.m)
                }

                if !statusHint.isEmpty {
                    HStack(spacing: 6) {
                        ProgressView().scaleEffect(0.7)
                        Text(statusHint)
                            .font(.xy(T.caption))
                            .foregroundColor(A.green)
                    }
                    .padding(.horizontal, S.card)
                    .padding(.bottom, S.m)
                }

                Sep()

                // 自动签到内嵌行
                HStack(spacing: S.m) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("自动签到")
                            .font(.xy(T.body, .medium))
                            .foregroundColor(A.ink)
                        Text(autoOn ? "每 5 秒检测在课课堂并自动登记" : "开启后自动完成在课签到")
                            .font(.xy(T.caption))
                            .foregroundColor(A.stone)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { autoOn },
                        set: { on in
                            autoOn = on
                            UserDefaults.standard.set(on, forKey: "yt_auto_on")
                            Haptic.tap()
                            if on { startAuto() } else { stopAuto() }
                        }
                    ))
                    .labelsHidden()
                    .tint(A.green)
                }
                .padding(.horizontal, S.card)
                .padding(.vertical, 12)
                .background(A.cardAlt.opacity(0.45))
            }
        }
    }

    private var shortVia: String {
        if detectVia.contains("upcoming") { return "on-lesson" }
        if detectVia.contains("course-scan") { return "课程扫描" }
        if detectVia.contains("on_lesson_courses") { return "课程元数据" }
        return detectVia
    }

    // MARK: - 作业预警（仅「作业 + 计分」）

    private var homeworkItems: [YuketangAPI.Homework] {
        if Demo.enabled && homework.isEmpty { return Demo.homeworkSamples }
        return homework
    }

    private var homeworkPanel: some View {
        let items = homeworkItems
        return VStack(alignment: .leading, spacing: S.s) {
            HStack {
                Text("作业预警")
                    .font(.xy(T.label, .medium))
                    .foregroundColor(A.stone)
                    .padding(.horizontal, 4)
                Spacer()
                if hwLoading {
                    ProgressView().scaleEffect(0.6).padding(.trailing, 4)
                } else {
                    Button {
                        Haptic.tap()
                        Task { await refreshHomework() }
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
                            Text(hwLoading ? "正在查询作业…" : "没有待提交的计分作业")
                                .font(.xy(T.body, .medium))
                                .foregroundColor(A.ink)
                            Text("只统计「作业」且「仅计分」的未完成项")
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
                            if let first = items.first {
                                homeworkHero(first, now: now)
                            }
                            ForEach(Array(items.dropFirst().prefix(3))) { item in
                                Sep(startInset: S.card)
                                homeworkRow(item, now: now)
                            }
                        }
                    }
                    if let at = hwSyncedAt {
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

    private func hwColor(_ urgency: Int) -> Color {
        switch urgency {
        case 2: return A.red
        case 1: return A.orange
        case 3: return A.stone
        default: return A.green
        }
    }

    private func homeworkHero(_ item: YuketangAPI.Homework, now: Int64) -> some View {
        let u = HomeworkBoard.urgency(item.deadlineMs, now: now)
        return Button {
            openHomework(item)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(item.courseName)
                        .font(.xy(T.micro, .medium))
                        .foregroundColor(A.stone)
                    Spacer()
                    Text(HomeworkBoard.deadlineText(item.deadlineMs) + " 截止")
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
                    Text(HomeworkBoard.left(item.deadlineMs, now: now))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(hwColor(u))
                        .monospacedDigit()
                }
                Text(u >= 2 ? "快到截止时间了，尽快提交" : "点此打开作业页面")
                    .font(.xy(T.micro))
                    .foregroundColor(u >= 2 ? A.red : A.stone)
            }
            .padding(S.card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func homeworkRow(_ item: YuketangAPI.Homework, now: Int64) -> some View {
        let u = HomeworkBoard.urgency(item.deadlineMs, now: now)
        return Button {
            openHomework(item)
        } label: {
            HStack(spacing: S.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.xy(T.body, .medium))
                        .foregroundColor(A.ink)
                        .lineLimit(1)
                    Text(item.courseName + " · " + HomeworkBoard.deadlineText(item.deadlineMs) + " 截止")
                        .font(.xy(T.micro))
                        .foregroundColor(A.stone)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(HomeworkBoard.left(item.deadlineMs, now: now))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(hwColor(u))
                    .monospacedDigit()
            }
            .padding(.horizontal, S.card)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func openHomework(_ item: YuketangAPI.Homework) {
        guard !item.link.isEmpty, let url = URL(string: item.link) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: - 进行中课堂

    private var lessonSection: some View {
        VStack(alignment: .leading, spacing: S.s) {
            if !onLessons.isEmpty {
                Text("进行中课堂")
                    .font(.xy(T.label, .medium))
                    .foregroundColor(A.stone)
                    .padding(.horizontal, 4)

                ForEach(onLessons) { les in
                    lessonCard(les)
                }
            } else if !loading {
                EmptyState(
                    icon: "book.closed",
                    title: "暂无进行中的课堂",
                    detail: "老师开启课堂后下拉刷新即可一键签到"
                )
                .xyCard()
            }
        }
    }

    private func lessonCard(_ les: YuketangAPI.OnLesson) -> some View {
        let r = results[les.lessonId]
        let busy = busyId == les.lessonId
        let cooling = coolingLeft(les.lessonId) > 0
        let done = r?.ok == true || cooling

        return Panel {
            VStack(alignment: .leading, spacing: S.m) {
                HStack(alignment: .top, spacing: S.s) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(les.courseName)
                            .font(.xy(T.h2, .semibold))
                            .foregroundColor(A.ink)
                            .lineLimit(2)
                        if les.startMs > 0 {
                            Text(windowText(les))
                                .font(.system(size: 12.5, design: .monospaced))
                                .foregroundColor(A.stone)
                        }
                    }
                    Spacer(minLength: 8)
                    if let r {
                        Pill(text: r.ok ? (r.verified == true ? "已确认" : "已签到") : "未成功",
                             fg: r.ok ? A.green : A.red,
                             bg: r.ok ? A.greenSoft : A.redSoft)
                    }
                }

                HStack(spacing: S.m) {
                    ContentButton(
                        title: busy ? "签到中…" : (done ? "已签到" : "一键签到"),
                        style: done ? .tinted : .filled,
                        size: .compact
                    ) {
                        Task { _ = await doSign(les) }
                    }
                    .disabled(busy || done)

                    if let r, !r.ok, !r.msg.isEmpty {
                        Text(r.msg)
                            .font(.xy(T.caption))
                            .foregroundColor(A.red)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(S.card)
        }
    }

    private func windowText(_ les: YuketangAPI.OnLesson) -> String {
        guard les.endMs > les.startMs else { return "课堂进行中" }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        let s = f.string(from: Date(timeIntervalSince1970: Double(les.startMs) / 1000))
        let e = f.string(from: Date(timeIntervalSince1970: Double(les.endMs) / 1000))
        return "\(s)–\(e)"
    }

    // MARK: - 辅助方式（暗号 + 二维码合并为一个分组）

    private var auxToolsSection: some View {
        VStack(alignment: .leading, spacing: S.s) {
            Text("辅助签到")
                .font(.xy(T.label, .medium))
                .foregroundColor(A.stone)
                .padding(.horizontal, 4)

            Panel {
                VStack(alignment: .leading, spacing: S.s) {
                    HStack(spacing: S.s) {
                        Image(systemName: "number")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(A.green)
                            .frame(width: 24)
                        TextField("输入课堂暗号", text: $inviteCode)
                            .keyboardType(.numberPad)
                            .font(.system(size: 15, design: .monospaced))
                            .foregroundColor(A.ink)
                            .frame(height: 40)
                        ContentButton(title: "提交", style: .tinted, size: .compact) {
                            Task { await doInvite() }
                        }
                    }
                    if !inviteMsg.isEmpty {
                        Text(inviteMsg)
                            .font(.xy(T.caption))
                            .foregroundColor(inviteMsg.contains("成功") ? A.green : A.orange)
                            .padding(.leading, 32)
                    }
                }
                .padding(.horizontal, S.card)
                .padding(.vertical, 10)

                Sep(startInset: S.card + 32)

                Button {
                    Haptic.tap()
                    showQR = true
                } label: {
                    HStack(spacing: S.s) {
                        Image(systemName: "qrcode.viewfinder")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(A.orange)
                            .frame(width: 24)
                        Text("动态二维码")
                            .font(.xy(T.body, .medium))
                            .foregroundColor(A.ink)
                        Spacer()
                        Text("扫码 / 选图")
                            .font(.xy(T.caption))
                            .foregroundColor(A.stone)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(A.stone)
                    }
                    .padding(.horizontal, S.card)
                    .frame(height: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - 动作

    private func refresh() async {
        guard configured else { return }
        loading = true
        err = ""
        let r = await YuketangAPI.onLesson()
        loading = false
        lastChecked = Int64(Date().timeIntervalSince1970 * 1000)

        if r.unauthenticated || r.code == 50000 || r.code == 401 {
            authExpired = true
            onLessons = []
            return
        }
        authExpired = false
        onLessons = r.lessons
        detectVia = r.via
        await refreshHomework()
        Store.shared.addLog(LogItem(
            ts: lastChecked,
            course: "雨课堂",
            action: "检查课堂",
            ok: true,
            detail: r.lessons.isEmpty ? "无进行中的课" : "发现 \(r.lessons.count) 个"
        ))
    }

    /// 轻量刷新：只更新在课状态，不写日志
    private func lightRefresh() async {
        guard configured, !authExpired else { return }
        let r = await YuketangAPI.onLesson()
        if r.unauthenticated {
            await MainActor.run { authExpired = true; onLessons = [] }
            return
        }
        await MainActor.run {
            onLessons = r.lessons
            detectVia = r.via
            lastChecked = Int64(Date().timeIntervalSince1970 * 1000)
        }
    }

    /// 拉「未完成 + 计分」作业并重排提醒
    private func refreshHomework() async {
        guard configured || Demo.enabled else { return }
        await MainActor.run { hwLoading = true; hwError = "" }
        let rows: [YuketangAPI.Homework]
        if Demo.enabled {
            rows = Demo.homeworkSamples
        } else {
            rows = await YuketangAPI.homeworks()
        }
        await MainActor.run {
            homework = rows
            hwSyncedAt = Date()
            hwLoading = false
        }
        if !Demo.enabled {
            HomeworkBoard.scheduleAlerts(rows)
        }
    }

    private func coolingLeft(_ lessonId: String) -> Int {
        guard let t = cooldown[lessonId] else { return 0 }
        return max(0, Int(t.timeIntervalSinceNow))
    }

    /// 6 条路径依次尝试，任何一条 code==0 立刻返回
    private func doSign(_ les: YuketangAPI.OnLesson) async -> YuketangAPI.SignResult {
        busyId = les.lessonId
        Haptic.impact()
        defer { busyId = "" }

        // 二次校验：basic-info 明确已下课的，不再发签到请求
        if await YuketangAPI.lessonEnded(lessonId: les.lessonId) {
            let r = YuketangAPI.SignResult(ok: false, code: -2,
                                           msg: "这节课已经结束，签到入口已关闭",
                                           via: "precheck")
            results[les.lessonId] = r
            return r
        }

        var last = YuketangAPI.SignResult(ok: false, code: -1, msg: "无可用路径", via: "")

        // ① 一键签到
        for src in [5, 1] {
            last = await YuketangAPI.checkin(lessonId: les.lessonId, source: src)
            if last.ok { break }
            if last.code == YuketangAPI.CODE_LESSON_END { break }
            if last.code == YuketangAPI.CODE_DYNAMIC_QR { break }
        }

        // ② 命中动态码限制 → 自动向服务端拉取动态二维码
        if !last.ok, last.code == YuketangAPI.CODE_DYNAMIC_QR {
            statusHint = "正在获取动态签到码…"
            if let dyn = await YuketangAPI.fetchDynamicQR(lessonId: les.lessonId) {
                last = await YuketangAPI.checkinQR(dyn, lessonId: les.lessonId)
                if !last.ok {
                    last.msg = "动态码提交失败：\(last.msg)"
                }
            } else {
                last.msg = "需动态二维码签到，暂未下发（稍后再试）"
                dynBackoff[les.lessonId] = Date().addingTimeInterval(30)
            }
            statusHint = ""
        }

        // ③ 暗号兜底
        if !last.ok, last.code != YuketangAPI.CODE_LESSON_END,
           inviteCode.trimmingCharacters(in: .whitespaces).count >= 4 {
            last = await YuketangAPI.checkinInvite(code: inviteCode.trimmingCharacters(in: .whitespaces))
        }

        // ④ 旧接口兜底
        if !last.ok, last.code != YuketangAPI.CODE_LESSON_END {
            last = await YuketangAPI.checkinLegacy(lessonId: les.lessonId, classroomId: les.classroomId)
        }

        // ⑤ 设备侧兜底
        if !last.ok, last.code != YuketangAPI.CODE_LESSON_END {
            last = await YuketangAPI.checkinVote(lessonId: les.lessonId)
        }

        // 回查确认
        if last.ok {
            let v = await YuketangAPI.studentDetail(lessonId: les.lessonId,
                                                    classroomId: les.classroomId)
            last.verified = (v.valid == 1)
            Haptic.success()
            cooldown[les.lessonId] = Date().addingTimeInterval(15 * 60)
        }

        results[les.lessonId] = last
        Store.shared.addLog(LogItem(
            ts: Int64(Date().timeIntervalSince1970 * 1000),
            course: les.courseName,
            action: "雨课堂签到",
            ok: last.ok,
            detail: "\(last.via) code=\(last.code) \(last.msg)"
        ))
        return last
    }

    private func doInvite() async {
        let code = inviteCode.trimmingCharacters(in: .whitespaces)
        guard code.count >= 4 else {
            inviteMsg = "暗号至少 4 位"
            return
        }
        Haptic.impact()
        let r = await YuketangAPI.checkinInvite(code: code)
        inviteCode = ""
        inviteMsg = r.ok ? "签到成功" : "失败：\(r.msg)"
        if r.ok { Haptic.success() }
        Store.shared.addLog(LogItem(
            ts: Int64(Date().timeIntervalSince1970 * 1000),
            course: "雨课堂",
            action: "暗号签到",
            ok: r.ok,
            detail: "code=\(r.code) \(r.msg)"
        ))
    }

    // MARK: - 自动轮询

    private func startAuto() {
        autoTask?.cancel()
        autoTask = Task {
            while !Task.isCancelled {
                await autoTick()
                try? await Task.sleep(nanoseconds: 5_000_000_000)
            }
        }
    }

    private func stopAuto() {
        autoTask?.cancel()
        autoTask = nil
    }

    private func autoTick() async {
        guard configured, !authExpired else { return }
        let r = await YuketangAPI.onLesson()
        if r.unauthenticated {
            await MainActor.run { authExpired = true }
            return
        }
        await MainActor.run { onLessons = r.lessons }
        for les in r.lessons {
            if coolingLeft(les.lessonId) > 0 { continue }
            if let back = dynBackoff[les.lessonId], back > Date() { continue }
            if results[les.lessonId]?.ok == true { continue }
            _ = await doSign(les)
        }
    }
}
