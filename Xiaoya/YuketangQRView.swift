import SwiftUI
import PhotosUI

/// 动态二维码签到 —— 对应 yuketang-box 的「动态二维码签到」卡片
///
/// 三条输入：拍照 / 相册选图 / 直接粘贴链接。
/// ticket 只有 10 秒时效（扣 1.5 秒网络余量 → 8.5 秒），所以识别完要立刻提交。
struct YuketangQRView: View {
    @Environment(\.dismiss) private var dismiss

    var lessons: [YuketangAPI.OnLesson]
    var onDone: (YuketangAPI.SignResult) -> Void

    @State private var picked: PhotosPickerItem?
    // 识别用的图不入库，避免把二维码照片留在内存里
    @State private var hasImage = false
    @State private var pasted = ""
    @State private var ticket: YuketangQR.Ticket?
    @State private var error = ""
    @State private var submitting = false
    @State private var result: YuketangAPI.SignResult?
    @State private var lessonId = ""
    @State private var ticker: Timer?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: S.l) {
                    targetCard
                    inputCard
                    if let t = ticket { ticketCard(t) }
                    if let r = result { resultCard(r) }
                }
                .padding(.horizontal, S.page)
                .padding(.bottom, S.xxl)
            }
            .background(A.paper.ignoresSafeArea())
            .navigationTitle("动态二维码签到")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }.foregroundColor(A.graphite)
                }
            }
            .onAppear {
                if lessonId.isEmpty, let f = lessons.first { lessonId = f.lessonId }
                // 1 秒刷一次剩余秒数
                ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
                    if let t = ticket, t.expired { ticket = nil; error = "二维码已过期（超过 10 秒），请重新识别" }
                }
            }
            .onDisappear { ticker?.invalidate(); ticker = nil }
            .onChange(of: picked) { _, item in
                guard let item else { return }
                Task { await loadImage(item) }
            }
        }
    }

    // MARK: - 目标课堂

    private var targetCard: some View {
        SectionPanel("目标课堂", accent: A.green) {
            VStack(alignment: .leading, spacing: S.s) {
                if lessons.isEmpty {
                    Text("当前没有在课课堂，请先到雨课堂页刷新")
                        .font(.system(size: T.caption))
                        .foregroundColor(A.orange)
                    TextField("", text: $lessonId, prompt: Text("手填 lessonId").foregroundColor(A.stone))
                        .font(.system(size: 14, design: .monospaced))
                        .foregroundColor(A.ink)
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(A.cardAlt)
                        .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
                } else {
                    Menu {
                        ForEach(lessons) { l in
                            Button("\(l.courseName) · \(l.lessonId)") { lessonId = l.lessonId }
                        }
                    } label: {
                        HStack {
                            Text(lessons.first(where: { $0.lessonId == lessonId })?.courseName ?? "选择课堂")
                                .font(.xy(T.body, .medium))
                                .foregroundColor(A.ink)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(A.stone)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(A.cardAlt)
                        .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
                    }
                }
            }
            .padding(.vertical, S.s)
        }
    }

    // MARK: - 三条输入

    private var inputCard: some View {
        SectionPanel("识别二维码", accent: A.blue) {
            VStack(alignment: .leading, spacing: S.m) {
                PhotosPicker(selection: $picked, matching: .images) {
                    HStack(spacing: S.s) {
                        Image(systemName: "photo.on.rectangle")
                        Text("从相册选图")
                        Spacer()
                    }
                    .font(.xy(T.body, .medium))
                    .foregroundColor(A.ink)
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .background(A.cardAlt)
                    .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
                }

                HStack(spacing: S.s) {
                    TextField("", text: $pasted,
                              prompt: Text("或粘贴二维码里的链接").foregroundColor(A.stone))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(A.ink)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(A.cardAlt)
                        .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
                        .onChange(of: pasted) { _, v in
                            if let t = YuketangQR.parse(v) { adopt(t) }
                        }
                    ContentButton(title: "解析", style: .tinted, size: .compact) {
                        if let t = YuketangQR.parse(pasted) { adopt(t) }
                        else { error = "链接里缺 c / t / s，不是签到二维码" }
                    }
                }

                if !error.isEmpty {
                    Text(error)
                        .font(.system(size: T.caption))
                        .foregroundColor(A.orange)
                        .lineSpacing(2)
                }
            }
            .padding(.vertical, S.s)
        }
    }

    private func ticketCard(_ t: YuketangQR.Ticket) -> some View {
        let left = t.remainingSec
        return HighlightPanel(active: left > 0) {
            VStack(alignment: .leading, spacing: S.s) {
                HStack {
                    StatusDot(color: left > 3 ? A.green : A.orange,
                              text: "已识别 · 剩余 \(left)s")
                    Spacer()
                }
                Text(t.summary)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(A.stone)
                    .lineLimit(2)
                ContentButton(title: submitting ? "提交中…" : "立即提交",
                              style: .filled) {
                    Task { await submit(t) }
                }
                .disabled(submitting || left <= 0 || lessonId.isEmpty)
            }
            .padding(S.card)
        }
    }

    private func resultCard(_ r: YuketangAPI.SignResult) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: S.s) {
                StatusDot(color: r.ok ? A.green : A.red,
                          text: r.ok ? "签到成功" : "签到失败")
                Text("\(r.via) · code=\(r.code) · \(r.msg)")
                    .font(.system(size: T.caption))
                    .foregroundColor(A.graphite)
                    .lineSpacing(2)
            }
            .padding(S.card)
        }
    }

    // MARK: - 动作

    private func adopt(_ t: YuketangQR.Ticket) {
        error = ""
        if t.expired {
            error = "这个二维码已经超过 10 秒了，让老师重开一个"
            ticket = nil
            return
        }
        ticket = t
        Haptic.tap()
    }

    private func loadImage(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self),
              let img = UIImage(data: data) else {
            error = "读图失败"
            return
        }
        hasImage = true
        if let raw = YuketangQR.decode(image: img), let t = YuketangQR.parse(raw) {
            adopt(t)
        } else {
            error = "图里没识别出二维码。对着屏幕重拍一张，尽量正对、不要反光"
        }
    }

    private func submit(_ t: YuketangQR.Ticket) async {
        submitting = true
        defer { submitting = false }
        let payload: [String: Any] = ["ticket": t.c, "t": t.t, "s": t.s]

        // 与 v1.1 一致：source 14→21 并发尝，再退 5→1
        var last = YuketangAPI.SignResult(ok: false, code: -1, msg: "无可用路径", via: "")
        for src in [14, 21, 5, 1] {
            last = await YuketangAPI.checkin(lessonId: lessonId, source: src, ticket: payload)
            if last.ok { break }
            if last.code == YuketangAPI.CODE_LESSON_END { break }
        }
        if last.ok {
            let v = await YuketangAPI.studentDetail(lessonId: lessonId, classroomId: "")
            last.verified = (v.valid == 1)
            Haptic.success()
        }
        result = last
        onDone(last)
        Store.shared.addLog(LogItem(
            ts: Int64(Date().timeIntervalSince1970 * 1000),
            course: lessons.first(where: { $0.lessonId == lessonId })?.courseName ?? "雨课堂",
            action: "二维码签到",
            ok: last.ok,
            detail: "\(last.via) code=\(last.code) \(last.msg)"
        ))
    }
}