import SwiftUI
import WebKit

/// 雨课堂设置页：内嵌网页登录 + 手动粘贴 Cookie + 连通性自检
struct YuketangSettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var cookieDraft = YuketangAPI.cookie
    @State private var sheetWeb = false
    @State private var checking = false
    @State private var status: String = ""
    @State private var statusOK = false
    @State private var courses: [YuketangAPI.Course] = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: S.xl) {
                    SectionPanel(
                        "登录态",
                        trailing: AnyView(
                            Pill(text: YuketangAPI.configured ? "已配置" : "未配置",
                                 fg: YuketangAPI.configured ? A.green : A.orange,
                                 bg: YuketangAPI.configured ? A.greenSoft : A.orangeSoft)
                        )
                    ) {
                        VStack(alignment: .leading, spacing: S.m) {
                            if YuketangAPI.configured {
                                Text("csrftoken · \(YuketangAPI.csrfToken.prefix(8))…")
                                    .font(.system(size: 13, design: .monospaced))
                                    .foregroundColor(A.graphite)
                            }

                            PrimaryButton(text: "打开雨课堂网页登录") {
                                sheetWeb = true
                            }

                            if YuketangAPI.configured {
                                Button {
                                    Haptic.warning()
                                    YuketangAPI.cookie = ""
                                    cookieDraft = ""
                                    status = "已清空登录态"
                                    statusOK = false
                                    courses = []
                                } label: {
                                    Text("清空登录态")
                                        .font(.xy(T.label, .medium))
                                        .foregroundColor(A.red)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 36)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    SectionPanel("手动粘贴 Cookie") {
                        VStack(alignment: .leading, spacing: S.m) {
                            TextEditor(text: $cookieDraft)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(A.ink)
                                .frame(height: 92)
                                .scrollContentBackground(.hidden)
                                .padding(10)
                                .background(A.cardAlt)
                                .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous)
                                        .stroke(A.border, lineWidth: 0.6)
                                )

                            HStack(spacing: S.s) {
                                ContentButton(title: "保存", style: .filled, size: .compact) {
                                    YuketangAPI.cookie = cookieDraft
                                    Haptic.tap()
                                    status = YuketangAPI.configured ? "已保存" : "缺少 sessionid 或 csrftoken"
                                    statusOK = YuketangAPI.configured
                                }
                                ContentButton(title: "连通性自检", style: .tinted, size: .compact) {
                                    Task { await probe() }
                                }
                                if checking {
                                    ProgressView().scaleEffect(0.75)
                                }
                                Spacer(minLength: 0)
                            }

                            if !status.isEmpty {
                                Text(status)
                                    .font(.xy(T.caption, .medium))
                                    .foregroundColor(statusOK ? A.green : A.orange)
                            }
                        }
                    }

                    if !courses.isEmpty {
                        PlainGroup("已同步课程 (\(courses.count))") {
                            Panel {
                                ForEach(Array(courses.prefix(12).enumerated()), id: \.element.id) { idx, c in
                                    HStack(spacing: S.s) {
                                        Circle()
                                            .fill(A.green)
                                            .frame(width: 6, height: 6)
                                        Text(c.name)
                                            .font(.xy(T.body, .medium))
                                            .foregroundColor(A.ink)
                                            .lineLimit(1)
                                        Spacer(minLength: 4)
                                        Text(c.teacher.isEmpty ? c.term : c.teacher)
                                            .font(.xy(T.caption))
                                            .foregroundColor(A.stone)
                                            .lineLimit(1)
                                    }
                                    .padding(.horizontal, S.card)
                                    .frame(height: 44)
                                    if idx < min(courses.count, 12) - 1 { Sep(startInset: S.card) }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, S.page)
                .padding(.top, S.m)
                .padding(.bottom, S.xxl)
            }
            .hardBackdrop()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("雨课堂")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                        .foregroundColor(A.green)
                }
            }
            .sheet(isPresented: $sheetWeb) {
                YuketangLoginWeb(
                    onCookie: { raw in
                        YuketangAPI.cookie = raw
                        cookieDraft = raw
                        sheetWeb = false
                        status = "已自动获取登录态"
                        statusOK = YuketangAPI.configured
                        Task { await probe() }
                    },
                    onCancel: { sheetWeb = false }
                )
            }
            .task {
                if YuketangAPI.configured { await probe() }
            }
        }
    }

    private func probe() async {
        checking = true
        status = "正在验证登录态…"

        let me = await YuketangAPI.me()
        if !me.ok {
            checking = false
            courses = []
            status = "登录态已过期，请重新登录"
            statusOK = false
            return
        }

        status = "已登录 \(me.name)，正在读取课程…"
        let list = await YuketangAPI.courses()
        checking = false
        courses = list
        if list.isEmpty {
            status = "连接正常 · \(me.name) · 当前无在修课程"
            statusOK = true
        } else {
            status = "连接正常 · \(me.name) · \(list.count) 门课"
            statusOK = true
        }
        Haptic.success()
    }
}

// ============================================================
//  内嵌登录页 —— 用户自己登录，App 只读走 Cookie
// ============================================================

struct YuketangLoginWeb: View {
    var onCookie: (String) -> Void
    var onCancel: () -> Void

    var body: some View {
        NavigationStack {
            YuketangWebView { raw in
                onCookie(raw)
            }
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle("登录雨课堂")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { onCancel() }
                        .foregroundColor(A.graphite)
                }
            }
        }
    }
}

private struct YuketangWebView: UIViewRepresentable {
    var onCookie: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onCookie: onCookie) }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.navigationDelegate = context.coordinator
        wv.customUserAgent = YuketangAPI.ua
        if let u = URL(string: YuketangAPI.host + "/v2/web/index") {
            wv.load(URLRequest(url: u))
        }
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let onCookie: (String) -> Void
        private var fired = false

        init(onCookie: @escaping (String) -> Void) { self.onCookie = onCookie }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !fired else { return }
            guard let host = webView.url?.host, host.contains("yuketang") else { return }
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
                let pairs = cookies
                    .filter { $0.domain.contains("yuketang") }
                    .map { "\($0.name)=\($0.value)" }
                guard let sid = cookies.first(where: { $0.name == "sessionid" && !$0.value.isEmpty }),
                      let csrf = cookies.first(where: { $0.name == "csrftoken" }),
                      !sid.value.isEmpty, !csrf.value.isEmpty
                else { return }
                self.fired = true
                let merged = pairs.joined(separator: "; ") + ";"
                DispatchQueue.main.async { self.onCookie(merged) }
            }
        }
    }
}
