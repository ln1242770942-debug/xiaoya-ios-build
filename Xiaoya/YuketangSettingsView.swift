import SwiftUI
import WebKit

/// 雨课堂设置页：Cookie 获取（WKWebView 登录）+ 手动粘贴 + 连通性自检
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
                VStack(spacing: S.l) {
                    header

                    SectionPanel("登录态", accent: A.green) {
                        VStack(alignment: .leading, spacing: S.m) {
                            Text(YuketangAPI.configured
                                 ? "已配置 · csrftoken \(YuketangAPI.csrfToken.prefix(8))…"
                                 : "未配置，签到功能不可用")
                                .font(.system(size: T.caption))
                                .foregroundColor(YuketangAPI.configured ? A.green : A.orange)

                            ContentButton(title: "打开雨课堂登录", style: .filled) {
                                sheetWeb = true
                            }
                            ContentButton(title: "清空登录态", style: .ghost) {
                                YuketangAPI.cookie = ""
                                cookieDraft = ""
                                status = "已清空"
                                statusOK = false
                                courses = []
                            }
                        }
                        .padding(.vertical, S.s)
                    }

                    SectionPanel("手动粘贴 Cookie", accent: A.blue) {
                        VStack(alignment: .leading, spacing: S.s) {
                            Text("从浏览器 F12 → Network → 任意请求 → Cookie 里复制整串，需要包含 sessionid 和 csrftoken。")
                                .font(.system(size: T.caption))
                                .foregroundColor(A.stone)
                                .lineSpacing(2)

                            TextEditor(text: $cookieDraft)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(A.ink)
                                .frame(height: 96)
                                .scrollContentBackground(.hidden)
                                .padding(8)
                                .background(A.cardAlt)
                                .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous)
                                        .stroke(A.border, lineWidth: 1)
                                )

                            HStack(spacing: S.s) {
                                ContentButton(title: "保存", style: .filled, size: .compact) {
                                    YuketangAPI.cookie = cookieDraft
                                    Haptic.tap()
                                    status = YuketangAPI.configured ? "已保存" : "格式不完整：缺 sessionid 或 csrftoken"
                                    statusOK = YuketangAPI.configured
                                }
                                ContentButton(title: "自检", style: .tinted, size: .compact) {
                                    Task { await probe() }
                                }
                                if checking {
                                    ProgressView().scaleEffect(0.7)
                                }
                                Spacer(minLength: 0)
                            }

                            if !status.isEmpty {
                                Text(status)
                                    .font(.system(size: T.caption))
                                    .foregroundColor(statusOK ? A.green : A.orange)
                            }
                        }
                        .padding(.vertical, S.s)
                    }

                    if !courses.isEmpty {
                        SectionPanel("检测到 \(courses.count) 门课", accent: A.green) {
                            VStack(alignment: .leading, spacing: S.s) {
                                ForEach(courses.prefix(12)) { c in
                                    HStack(spacing: S.s) {
                                        StatusDot(color: A.green, text: c.name)
                                            .lineLimit(1)
                                        Spacer(minLength: 0)
                                        Text(c.teacher.isEmpty ? c.term : c.teacher)
                                            .font(.system(size: T.micro))
                                            .foregroundColor(A.stone)
                                            .lineLimit(1)
                                    }
                                }
                            }
                            .padding(.vertical, S.s)
                        }
                    }
                }
                .padding(.horizontal, S.page)
                .padding(.bottom, S.xxl)
            }
            .background(A.paper.ignoresSafeArea())
            .navigationTitle("雨课堂")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .foregroundColor(A.green)
                }
            }
            .sheet(isPresented: $sheetWeb) {
                YuketangLoginWeb(
                    onCookie: { raw in
                        YuketangAPI.cookie = raw
                        cookieDraft = raw
                        sheetWeb = false
                        status = "已从网页抓取登录态"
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

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("雨课堂签到")
                .font(.system(size: T.h1, weight: .bold))
                .foregroundColor(A.ink)
            Text("www.yuketang.cn · Cookie 认证，不代登录")
                .font(.xy(T.caption))
                .foregroundColor(A.stone)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, S.m)
    }

    private func probe() async {
        checking = true
        status = "正在验证登录态…"

        // ★ 先读身份：401 / 50000 立刻判为 Cookie 失效，
        //   不能因为「课程列表为空」就说连不上。
        let me = await YuketangAPI.me()
        if !me.ok {
            checking = false
            courses = []
            status = "Cookie 已过期（Session not exists），请重新登录"
            statusOK = false
            return
        }

        status = "已登录 \(me.name)，正在读课程…"
        let list = await YuketangAPI.courses()
        checking = false
        courses = list
        if list.isEmpty {
            status = "已登录 \(me.name)，但没读到课程（可能是本学期无课）"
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
                // ★ CookieStore 回调在后台线程，@State 必须在主线程写
                DispatchQueue.main.async { self.onCookie(merged) }
            }
        }
    }
}
