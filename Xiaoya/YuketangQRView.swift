import SwiftUI
import PhotosUI

/// 动态二维码签到 —— 相册选图 / 粘贴链接，识别后即时提交
struct YuketangQRView: View {
    @Environment(\.dismiss) private var dismiss

    var lessons: [YuketangAPI.OnLesson]
    var onDone: (YuketangAPI.SignResult) -> Void

    @State private var picked: PhotosPickerItem?
    @State private var hasImage = false
    @State private var pasted = ""
    @State private var ticket: YuketangQR.Ticket?
    @State private var error = ""
    @State private var submitting = false
    @State private var result: YuketangAPI.SignResult?
    @State private var lessonId = ""
    @State private var ticker: Timer?
    @State private var tickCount = 0
    @State private var showScanner = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: S.xl) {
                    targetCard
                    inputCard
                    if let t = ticket { ticketCard(t) }
                    if let r = result { resultCard(r) }
                }
                .padding(.horizontal, S.page)
                .padding(.top, S.m)
                .padding(.bottom, S.xxl)
            }
            .hardBackdrop()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("动态二维码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                        .foregroundColor(A.graphite)
                }
            }
            .onAppear {
                if lessonId.isEmpty, let f = lessons.first { lessonId = f.lessonId }
                ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
                    tickCount &+= 1
                    if let t = ticket, t.expired {
                        ticket = nil
                        error = "二维码已过期，请重新识别"
                    }
                }
            }
            .onDisappear { ticker?.invalidate(); ticker = nil }
            .sheet(isPresented: $showScanner) {
            QRScanSheet(
                onTicket: { tk in
                    showScanner = false
                    adopt(tk)
                    if !tk.expired {
                        Task { await submit(tk) }
                    }
                },
                onCancel: { showScanner = false }
            )
        }
        .onChange(of: picked) { _, item in
                guard let item else { return }
                Task { await loadImage(item) }
            }
        }
    }

    // MARK: - 目标课堂

    private var targetCard: some View {
        SectionPanel("目标课堂") {
            VStack(alignment: .leading, spacing: S.s) {
                if lessons.isEmpty {
                    Text("当前无在课课堂，可手填课堂 ID")
                        .font(.xy(T.caption))
                        .foregroundColor(A.orange)
                    TextField("", text: $lessonId, prompt: Text("lessonId").foregroundColor(A.stone))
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
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(A.stone)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(A.cardAlt)
                        .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
                    }
                }
            }
        }
    }

    // MARK: - 识别输入

    private var inputCard: some View {
        SectionPanel("识别来源") {
            VStack(alignment: .leading, spacing: S.m) {
                Button {
                    Haptic.tap()
                    showScanner = true
                } label: {
                    HStack(spacing: S.s) {
                        Image(systemName: "camera.viewfinder")
                            .foregroundColor(A.green)
                        Text("打开相机扫码（10 秒时效）")
                            .foregroundColor(A.ink)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(A.stone)
                    }
                    .font(.xy(T.body, .medium))
                    .padding(.horizontal, 12)
                    .frame(height: 46)
                    .background(A.cardAlt)
                    .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
                }
                .buttonStyle(.plain)

                PhotosPicker(selection: $picked, matching: .images) {
                    HStack(spacing: S.s) {
                        Image(systemName: "photo.on.rectangle")
                            .foregroundColor(A.green)
                        Text("从相册选择二维码图片")
                            .foregroundColor(A.ink)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(A.stone)
                    }
                    .font(.xy(T.body, .medium))
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .background(A.cardAlt)
                    .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
                }

                HStack(spacing: S.s) {
                    TextField("", text: $pasted,
                              prompt: Text("或粘贴二维码链接").foregroundColor(A.stone))
                        .font(.system(size: 13, design: .monospaced))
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
                        else { error = "未识别到有效签到二维码参数" }
                    }
                }

                if !error.isEmpty {
                    Text(error)
                        .font(.xy(T.caption))
                        .foregroundColor(A.orange)
                        .lineSpacing(2)
                }
            }
        }
    }

    private func ticketCard(_ t: YuketangQR.Ticket) -> some View {
        let _ = tickCount
        let left = t.remainingSec
        return HighlightPanel(active: left > 0) {
            VStack(alignment: .leading, spacing: S.m) {
                HStack {
                    StatusDot(color: left > 3 ? A.green : A.orange,
                              text: "有效 · 剩余 \(left) 秒")
                    Spacer()
                }
                Text(t.summary)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(A.stone)
                    .lineLimit(2)
                PrimaryButton(text: submitting ? "提交中…" : "立即提交",
                              loading: submitting,
                              enabled: left > 0 && !lessonId.isEmpty) {
                    Task { await submit(t) }
                }
            }
            .padding(S.card)
        }
    }

    private func resultCard(_ r: YuketangAPI.SignResult) -> some View {
        Panel {
            VStack(alignment: .leading, spacing: S.s) {
                StatusDot(color: r.ok ? A.green : A.red,
                          text: r.ok ? "签到成功" : "签到失败")
                Text(r.msg.isEmpty ? r.via : r.msg)
                    .font(.xy(T.caption))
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
            error = "该二维码已超时，请获取最新二维码"
            ticket = nil
            return
        }
        ticket = t
        Haptic.tap()
    }

    private func loadImage(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self),
              let img = UIImage(data: data) else {
            error = "图片读取失败"
            return
        }
        hasImage = true
        if let raw = YuketangQR.decode(image: img), let t = YuketangQR.parse(raw) {
            adopt(t)
        } else {
            error = "未识别到二维码，请尽量正对屏幕拍摄"
        }
    }

    private func submit(_ t: YuketangQR.Ticket) async {
        submitting = true
        defer { submitting = false }
        let dyn = YuketangAPI.DynamicQR(c: t.c, t: t.t, s: t.s)
        var last = await YuketangAPI.checkinQR(dyn, lessonId: lessonId)
        if last.ok {
            let cid = lessons.first(where: { $0.lessonId == lessonId })?.classroomId ?? ""
            let v = await YuketangAPI.studentDetail(lessonId: lessonId, classroomId: cid)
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
