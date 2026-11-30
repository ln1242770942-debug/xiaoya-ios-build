import SwiftUI

/// 雨课堂签到页 —— 独立分段，与小雅签到互不干扰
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

    /// 自动签到
    @State private var autoOn = UserDefaults.standard.bool(forKey: "yt_auto_on")
    @State private var cooldown: [String: Date] = [:]
    @State private var autoTask: Task<Void, Never>? = nil
    @State private var dynBackoff: [String: Date] = [:]

    private var configured: Bool { YuketangAPI.configured }

    var body: some View {
        ScrollView {
            VStack(spacing: S.l) {
                PageHeader(title: "雨课堂")

                if !configured {
                    setupCard
                } else if authExpired {
                    expiredCard
                } else {
                    statusPanel
                    autoCard
                    lessonSection
                    invitePanel
                    qrCard
                }

                Spacer().frame(height: 28)
            }
            .padding(.horizontal, S.page)
            .frame(maxWidth: G.maxContent)
            .frame(maxWidth: .infinity)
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
        }
        .onDisappear { autoTask?.cancel(); autoTask = nil }
    }

    // MARK: - 未配置 / 失效

    private var setupCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: S.m) {
                StatusDot(color: A.orange, text: "未登录")
                Text("雨课堂用 Cookie 认证。点下面打开网页登录一次，之后 App 会自己记住。")
                    .font(.system(size: T.caption))
                    .foregroundColor(A.graphite)
                    .lineSpacing(3)
                ContentButton(title: "去配置", style: .filled) { showSettings = true }
            }
            .padding(S.card)
        }
    }

    private var expiredCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: S.m) {
                StatusDot(color: A.red, text: "登录已失效")
                Text("服务器返回「Session not exists」——不是没课，是这个 Cookie 过期了。重新登录一次就好。")
                    .font(.system(size: T.caption))
                    .foregroundColor(A.graphite)
                    .lineSpacing(3)
                HStack(spacing: S.s) {
                    ContentButton(title: "重新登录", style: .filled) { showSettings = true }
                    ContentButton(title: "再试一次", style: .ghost, size: .compact) {
                        Task { await refresh() }
                    }
                }
            }
            .padding(S.card)
        }
    }

    // MARK: - 状态

    private var statusPanel: some View {
        HighlightPanel(active: !onLessons.isEmpty) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    let live = !onLessons.isEmpty
                    StatusDot(color: live ? A.green : A.stone,
                              text: live ? "正在上课 · \(onLessons.count) 个课堂" : "当前无课")
                    Spacer()
                    Button {
                        Task { await refresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(A.graphite)
                    }
                    .disabled(loading)
                }
                Spacer().frame(height: 8)
                Text(subLine)
                    .font(.system(size: T.caption))
                    .foregroundColor(A.graphite)
                    .lineSpacing(3)
                if !err.isEmpty {
                    Spacer().frame(height: 8)
                    Text(err)
                        .font(.system(size: T.caption))
                        .foregroundColor(A.orange)
                }
                if !statusHint.isEmpty {
                    Spacer().frame(height: 8)
                    HStack(spacing: 6) {
                        ProgressView().scaleEffect(0.6)
                        Text(statusHint)
                            .font(.system(size: T.caption))
                            .foregroundColor(A.blue)
                    }
                }
                if lastChecked > 0 {
                    Spacer().frame(height: 6)
                    Text("上次检查 " + TimeText.hm(lastChecked)
                         + (detectVia.isEmpty ? "" : " · " + shortVia))
                        .font(.system(size: T.caption))
                        .foregroundColor(A.stone)
                }
            }
            .padding(S.card)
        }
    }

    private var shortVia: String {
        if detectVia.contains("upcoming") { return "on-lesson" }
        if detectVia.contains("course-scan") { return "课程扫描" }
        if detectVia.contains("on_lesson_courses") { return "课程元数据" }
        return detectVia
    }

    private var subLine: String {
        if loading { return "正在查询正在上课的课堂…" }
        if !onLessons.isEmpty { return "点「一键签到」直接进课堂登记出勤，不需要扫码" }
        return "没课的时候不用管，等上课了再回来看"
    }

    // MARK: - 自动签到

    private var autoCard: some View {
        SectionPanel("自动签到", accent: autoOn ? A.green : A.graphite,
                     trailing: AnyView(
                        Pill(text: autoOn ? "运行中" : "已关闭",
                             fg: autoOn ? A.green : A.stone,
                             bg: autoOn ? A.greenSoft : A.cardAlt)
                     )) {
            VStack(alignment: .leading, spacing: S.s) {
                HStack {
                    Text("每 5 秒检测在课课堂，自动用 source=5 进课堂登记出勤")
                        .font(.system(size: T.caption))
                        .foregroundColor(A.graphite)
                        .lineSpacing(2)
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
                if autoOn {
                    Text("命中 50070（只认动态二维码）会停手 30 秒，不再狂刷")
                        .font(.system(size: T.micro))
                        .foregroundColor(A.stone)
                }
            }
            .padding(.vertical, S.s)
        }
        .onAppear {
            if autoOn { startAuto() }
        }
    }

    // MARK: - 课堂列表

    private var lessonSection: some View {
        VStack(spacing: S.m) {
            if !onLessons.isEmpty {
                ForEach(onLessons) { les in
                    lessonCard(les)
                }
            } else if !loading {
                Panel {
                    VStack(spacing: S.s) {
                        Text("没有正在进行的课堂")
                            .font(.xy(T.body, .medium))
                            .foregroundColor(A.graphite)
                        Text("雨课堂只在老师开启课堂后才显示")
                            .font(.system(size: T.caption))
                            .foregroundColor(A.stone)
                    }
                    .padding(.vertical, S.xl)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func lessonCard(_ les: YuketangAPI.OnLesson) -> some View {
        let r = results[les.lessonId]
        let busy = busyId == les.lessonId
        let cooling = coolingLeft(les.lessonId) > 0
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
                                .font(.system(size: T.caption))
                                .foregroundColor(A.stone)
                        }
                    }
                    Spacer(minLength: 0)
                    if let r {
                        Pill(text: r.ok ? "已签到" : (r.verified == true ? "已确认" : "失败"),
                             fg: r.ok ? A.green : A.red,
                             bg: r.ok ? A.greenSoft : A.redSoft)
                    }
                }
                HStack(spacing: S.s) {
                    ContentButton(title: busy ? "签到中…" : (cooling ? "已签到" : "一键签到"),
                                  style: r?.ok == true ? .tinted : .filled,
                                  size: .compact) {
                        Task { await doSign(les) }
                    }
                    .disabled(busy || r?.ok == true || cooling)
                    if let r, !r.ok, !r.msg.isEmpty {
                        Text(r.msg)
                            .font(.system(size: T.caption))
                            .foregroundColor(A.red)
                            .lineLimit(1)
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

    // MARK: - 暗号签到

    private var invitePanel: some View {
        SectionPanel("课堂暗号", accent: A.blue) {
            VStack(alignment: .leading, spacing: S.s) {
                Text("老师口头报的 5 位数字，输入后直接提交")
                    .font(.system(size: T.caption))
                    .foregroundColor(A.stone)
                HStack(spacing: S.s) {
                    TextField("", text: $inviteCode, prompt: Text("12345").foregroundColor(A.stone))
                        .keyboardType(.numberPad)
                        .font(.system(size: 17, design: .monospaced))
                        .foregroundColor(A.ink)
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(A.cardAlt)
                        .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous)
                                .stroke(A.border, lineWidth: 1)
                        )
                        .frame(maxWidth: 160)
                    ContentButton(title: "提交", style: .filled, size: .compact) {
                        Task { await doInvite() }
                    }
                    Spacer(minLength: 0)
                }
                if !inviteMsg.isEmpty {
                    Text(inviteMsg)
                        .font(.system(size: T.caption))
                        .foregroundColor(inviteMsg.contains("成功") ? A.green : A.orange)
                }
            }
            .padding(.vertical, S.s)
        }
    }

    // MARK: - 动态二维码（仅当平台返回 50070 时才需要）

    private var qrCard: some View {
        SectionPanel("动态二维码", accent: A.orange,
                     trailing: AnyView(
                        Pill(text: "备用", fg: A.orange, bg: A.orangeSoft)
                     )) {
            VStack(alignment: .leading, spacing: S.s) {
                Text("只有平台明确返回\"必须扫二维码\"时才会用到。平时一键签到就够了。")
                    .font(.system(size: T.caption))
                    .foregroundColor(A.graphite)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                ContentButton(title: "打开扫码 / 选图", style: .ghost, size: .compact) {
                    showQR = true
                }
            }
            .padding(.vertical, S.s)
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

        if r.unauthenticated || r.code == 50000 {
            authExpired = true
            onLessons = []
            return
        }
        authExpired = false
        onLessons = r.lessons
        detectVia = r.via
        Store.shared.addLog(LogItem(
            ts: lastChecked,
            course: "雨课堂",
            action: "检查课堂",
            ok: true,
            detail: r.lessons.isEmpty ? "无进行中的课" : "发现 \(r.lessons.count) 个"
        ))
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

        var last = YuketangAPI.SignResult(ok: false, code: -1, msg: "无可用路径", via: "")

        // ① 一键签到：source=5 走「正在上课」入口，不需要任何扫码
        for src in [5, 1] {
            last = await YuketangAPI.checkin(lessonId: les.lessonId, source: src)
            if last.ok { break }
            if last.code == YuketangAPI.CODE_LESSON_END { break }
            if last.code == YuketangAPI.CODE_DYNAMIC_QR { break }
        }

        // ② 命中 50070：这堂课只认动态码。
        //    ★ 关键：二维码不用相机拍，直接向服务端要。
        //      GET /api/v3/lesson/fetch-dynamic-invitation?lessonId=&v=2
        //      拿回 c/t/s 后立刻按 14→21→5→1 提交，全程无人值守。
        if !last.ok && last.code == YuketangAPI.CODE_DYNAMIC_QR {
            statusHint = "这堂课要动态码，正在自动获取…"
            let inv = await YuketangAPI.fetchDynamicInvitation(lessonId: les.lessonId)
            if let tk = inv.ticket {
                statusHint = "已取到动态码，正在提交…"
                for src in [14, 21, 5, 1] {
                    last = await YuketangAPI.checkin(lessonId: les.lessonId, source: src, ticket: tk)
                    if last.ok { break }
                    if last.code == YuketangAPI.CODE_LESSON_END { break }
                }
                if !last.ok {
                    last.msg = "动态码提交失败：\(last.msg)"
                }
            } else {
                // 服务端没给：可能是老师还没生成，或者这堂课压根不是动态码
                last.msg = "这堂课只认动态码，但平台暂未下发（稍后再试）"
                dynBackoff[les.lessonId] = Date().addingTimeInterval(30)
            }
            statusHint = ""
        }

        // ③ 仍失败：暗号（如果有填）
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

        // 回查 valid==1 才算真签到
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
