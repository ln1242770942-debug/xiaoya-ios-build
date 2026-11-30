import SwiftUI

// ============================================================
//  设置页 —— 严格对照 Android APK
//  结构：授权状态（大数字）/ 检查间隔（分段）/ 检查更新 / 扫描设置 / 推送 / 关于
// ============================================================
struct SettingsView: View {
    @EnvironmentObject var vm: AppModel
    @State private var showClear = false
    @State private var showLogout = false
    @State private var pollSeconds = Store.shared.pollSeconds
    @StateObject private var themeMgr = ThemeManager.shared

    var body: some View {
        ScrollView {
            VStack(spacing: S.l) {
                PageHeader(title: "设置与授权")

                accountCard
                yuketangCard
                authCard
                pollCard
                themeCard
                scanCard
                pushCard
                aboutCard

                HStack(spacing: S.s) {
                    ContentButton(title: "清除本地数据", style: .ghost, size: .compact) { showClear = true }
                    Spacer()
                }

                Spacer().frame(height: S.xxl)
            }
            .padding(.horizontal, S.page)
            .frame(maxWidth: G.maxContent)
            .frame(maxWidth: .infinity)
        }
        .confirmationDialog("退出学校账号？", isPresented: $showLogout) {
            Button("退出", role: .destructive) {
                Haptic.warning()
                vm.logout()
            }
            Button("取消", role: .cancel) {}
        }
        .confirmationDialog("清除全部本地数据？", isPresented: $showClear) {
            Button("清除", role: .destructive) {
                Haptic.warning()
                Store.shared.logout()
                Store.shared.jwCache = ""
                Store.shared.clearLogs()
                Store.shared.watchWindows = []
                vm.tick &+= 1
            }
            Button("取消", role: .cancel) {}
        }
    }

    // ---------------- 雨课堂（Cookie 认证，独立于学校账号）----------------
    @State private var showYuketang = false

    private var yuketangCard: some View {
        SectionPanel("雨课堂", accent: A.blue,
                     trailing: AnyView(
                        Pill(text: YuketangAPI.configured ? "已配置" : "未配置",
                             fg: YuketangAPI.configured ? A.green : A.stone,
                             bg: YuketangAPI.configured ? A.greenSoft : A.cardAlt)
                     )) {
            VStack(alignment: .leading, spacing: S.s) {
                Text("雨课堂单独用 Cookie 登录，和上面的学校账号互不影响。")
                    .font(.system(size: T.caption))
                    .foregroundColor(A.graphite)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                ContentButton(title: YuketangAPI.configured ? "管理雨课堂登录" : "配置雨课堂",
                              style: .tinted, size: .compact) {
                    showYuketang = true
                }
            }
            .padding(.vertical, S.s)
        }
        .sheet(isPresented: $showYuketang) {
            YuketangSettingsView()
        }
    }

    // ---------------- 学校账号（星火慕课，签到必需）----------------
    private var accountCard: some View {
        SectionPanel("学校账号", accent: A.green,
                     trailing: AnyView(
                        Pill(text: vm.loggedIn ? "已登录" : "未登录",
                             fg: vm.loggedIn ? A.green : A.orange,
                             bg: vm.loggedIn ? A.greenSoft : A.orangeSoft)
                     )) {
            if vm.loggedIn {
                VStack(alignment: .leading, spacing: S.s) {
                    HStack {
                        Text(Store.shared.savedAccount)
                            .font(.system(size: 15, weight: .medium, design: .monospaced))
                            .foregroundColor(A.ink)
                        Spacer()
                        Button {
                            Haptic.warning()
                            showLogout = true
                        } label: {
                            Text("退出登录")
                                .font(.xy(T.caption, .semibold))
                                .foregroundColor(A.red)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                    Text("签到监控用的是这个账号。")
                        .font(.xy(10))
                        .foregroundColor(A.stone)
                }
            } else {
                VStack(spacing: S.s) {
                    FieldRow(label: "学号", value: $vm.account, placeholder: "输入学号",
                             numeric: true, mono: true, showSep: true,
                             onEdited: { vm.loginError = "" })
                    FieldRow(label: "密码", value: $vm.password, placeholder: "输入密码",
                             password: true, onEdited: { vm.loginError = "" })

                    if !vm.loginError.isEmpty {
                        ErrorBar(title: vm.loginError)
                    }
                    if !vm.loginHint.isEmpty {
                        Text(vm.loginHint)
                            .font(.xy(T.caption))
                            .foregroundColor(A.stone)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    PrimaryButton(text: "登录学校账号", loading: vm.loginLoading) {
                        Task { await vm.doLogin() }
                    }
                    Text("用于签到监控。密码存在本机钥匙串，不上传。")
                        .font(.xy(10))
                        .foregroundColor(A.stone)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    // ---------------- 授权状态（APK：大数字 + 学号 + 状态徽章）----------------
    private var authCard: some View {
        SectionPanel("授权状态", accent: A.green,
                     trailing: AnyView(
                        Pill(text: "无卡密",
                             fg: A.green, bg: A.greenSoft)
                     )) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("直接使用")
                        .font(.system(size: 40, weight: .semibold, design: .rounded))
                        .foregroundColor(A.green)
                    Text("学号 \(Store.shared.savedAccount.isEmpty ? "未登录" : Store.shared.savedAccount)")
                        .font(.xy(T.label))
                        .foregroundColor(A.graphite)
                }
                Spacer()
                Text("正常")
                    .font(.xy(T.label, .semibold))
                    .foregroundColor(A.green)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(A.greenSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }

    // ---------------- 检查间隔（APK：3s 5s 10s 30s 分段）----------------
    private var pollCard: some View {
        SectionPanel("检查间隔", accent: A.blue) {
            SegmentedBar(
                items: [(3, "3s"), (5, "5s"), (10, "10s"), (30, "30s")],
                selection: Binding(
                    get: { pollSeconds },
                    set: { v in
                        pollSeconds = v
                        Store.shared.pollSeconds = v
                        vm.tick &+= 1
                    }
                )
            )
            Text("间隔越短抢得越快，也越耗电。默认 5 秒。")
                .font(.xy(10))
                .foregroundColor(A.stone)
                .padding(.top, S.s)
        }
    }

    // ---------------- 主题 ----------------
    private var themeCard: some View {
        SectionPanel("主题", accent: A.blue) {
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 10),
                          GridItem(.flexible(), spacing: 10)],
                spacing: 10
            ) {
                ForEach(Themes.all, id: \.id) { p in
                    let on = themeMgr.currentId == p.id
                    Button {
                        Haptic.tap()
                        themeMgr.select(p.id)
                    } label: {
                        HStack(spacing: 8) {
                            // 三色小圆点预览
                            HStack(spacing: 3) {
                                ForEach(Array(p.preview.enumerated()), id: \.offset) { _, c in
                                    Circle()
                                        .fill(c)
                                        .frame(width: 10, height: 10)
                                        .overlay(Circle().stroke(A.border, lineWidth: 0.5))
                                }
                            }
                            Text(p.name)
                                .font(.xy(T.caption, on ? .semibold : .regular))
                                .foregroundColor(on ? A.ink : A.graphite)
                            Spacer(minLength: 0)
                            if on {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(A.green)
                            }
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 40)
                        .background(on ? A.greenSoft : A.cardAlt)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(on ? A.green.opacity(0.45) : A.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PressableStyle())
                }
            }
        }
    }

    // ---------------- 扫描设置 ----------------
    private var scanCard: some View {
        SectionPanel("扫描", accent: A.orange) {
            VStack(spacing: 0) {
                settingRow("扫描模式", vm.smartMode ? "按时段" : "全天") {
                    Haptic.tap()
                    vm.smartMode.toggle()
                    Store.shared.smartMode = vm.smartMode
                    vm.tick &+= 1
                }
                Sep(startInset: 0)
                settingRow("作息", Store.shared.summerTime ? "夏季作息" : "冬季作息") {
                    Haptic.tap()
                    Store.shared.summerTime.toggle()
                    vm.tick &+= 1
                }
                Sep(startInset: 0)
                settingRow("成功提醒", Store.shared.alertOnSuccess ? "已开" : "已关") {
                    Haptic.tap()
                    Store.shared.alertOnSuccess.toggle()
                    vm.tick &+= 1
                }
                Sep(startInset: 0)
                settingRow("免打扰", Store.shared.quietEnabled
                           ? "\(Store.shared.quietStart)–\(Store.shared.quietEnd)" : "未开启") {
                    Haptic.tap()
                    Store.shared.quietEnabled.toggle()
                    vm.tick &+= 1
                }
            }
        }
    }

    private func settingRow(_ label: String, _ value: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(label)
                    .font(.xy(T.body))
                    .foregroundColor(A.graphite)
                Spacer()
                Text(value)
                    .font(.xy(T.body, .medium))
                    .foregroundColor(A.blue)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(A.stone)
            }
            .frame(height: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // ---------------- 推送 ----------------
    private var pushCard: some View {
        SectionPanel("推送到微信", accent: A.green) {
            VStack(alignment: .leading, spacing: 6) {
                Text("SendKey / PushPlus Token")
                    .font(.xy(10, .semibold))
                    .foregroundColor(A.stone)
                TextField("留空则不推送", text: Binding(
                    get: { Store.shared.pushKey },
                    set: { Store.shared.pushKey = $0 }
                ))
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(A.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .frame(minHeight: 32)
            }
        }
    }

    // ---------------- 关于 ----------------
    private var aboutCard: some View {
        SectionPanel("关于", accent: A.graphite, trailing: nil) {
            VStack(spacing: 0) {
                infoRow("版本", "1.1.0 (44)")
                Sep(startInset: 0)
                infoRow("运行方式", "iOS 前台监控 + 后台任务")
                Sep(startInset: 0)
                infoRow("通知", NotifState.granted ? "已开" : "未开")
            }
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.xy(T.body))
                .foregroundColor(A.graphite)
            Spacer()
            Text(value)
                .font(.xy(T.body, .medium))
                .foregroundColor(A.ink)
        }
        .frame(height: 32)
    }
}
