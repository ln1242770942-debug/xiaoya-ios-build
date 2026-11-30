import SwiftUI

// ============================================================
//  设置页 —— 原生 iOS 分组列表（去冗余授权卡与旁白）
// ============================================================
struct SettingsView: View {
    @EnvironmentObject var vm: AppModel
    @State private var showClear = false
    @State private var showLogout = false
    @State private var showYuketang = false
    @State private var pollSeconds = Store.shared.pollSeconds
    @StateObject private var themeMgr = ThemeManager.shared

    var body: some View {
        ScrollView {
            VStack(spacing: S.xl) {
                PageHeader(title: "设置")

                accountGroup
                themeGroup
                monitorGroup
                pushGroup
                aboutGroup

                Button {
                    Haptic.warning()
                    showClear = true
                } label: {
                    Text("清除本地数据")
                        .font(.xy(T.body, .medium))
                        .foregroundColor(A.red)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .xyCard()
                }
                .buttonStyle(PressableStyle())

                Spacer().frame(height: S.xl)
            }
            .padding(.horizontal, S.page)
            .frame(maxWidth: G.maxContent)
            .frame(maxWidth: .infinity)
        }
        .hardBackdrop()
        .scrollDismissesKeyboard(.interactively)
        .sheet(isPresented: $showYuketang) {
            YuketangSettingsView()
        }
        .confirmationDialog("退出学校账号？", isPresented: $showLogout) {
            Button("退出登录", role: .destructive) {
                Haptic.warning()
                vm.logout()
            }
            Button("取消", role: .cancel) {}
        }
        .confirmationDialog("清除全部本地数据？", isPresented: $showClear) {
            Button("清除数据", role: .destructive) {
                Haptic.warning()
                Store.shared.logout()
                Store.shared.jwCache = ""
                Store.shared.clearLogs()
                Store.shared.watchWindows = []
                vm.refreshLogs()
                vm.tick &+= 1
            }
            Button("取消", role: .cancel) {}
        }
    }

    // ---------------- 账号（星火慕课 + 雨课堂合并同组）----------------
    private var accountGroup: some View {
        PlainGroup("账号") {
            Panel {
                if vm.loggedIn {
                    HStack(spacing: S.m) {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.system(size: 28))
                            .foregroundColor(A.green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("星火慕课")
                                .font(.xy(T.body, .semibold))
                                .foregroundColor(A.ink)
                            Text(Store.shared.savedAccount)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundColor(A.stone)
                        }
                        Spacer()
                        Button {
                            Haptic.warning()
                            showLogout = true
                        } label: {
                            Text("退出")
                                .font(.xy(T.label, .medium))
                                .foregroundColor(A.red)
                                .padding(.horizontal, 12)
                                .frame(height: 34)
                                .background(A.redSoft)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(PressableStyle())
                    }
                    .padding(.horizontal, S.card)
                    .padding(.vertical, 14)
                } else {
                    VStack(spacing: 0) {
                        FieldRow(label: "星火慕课学号", value: $vm.account, placeholder: "输入学号",
                                 numeric: true, mono: true, showSep: true,
                                 onEdited: { vm.loginError = "" })
                        FieldRow(label: "密码", value: $vm.password, placeholder: "输入密码",
                                 password: true, onEdited: { vm.loginError = "" })

                        VStack(spacing: S.s) {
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
                        }
                        .padding(.horizontal, S.card)
                        .padding(.bottom, S.card)
                        .padding(.top, S.xs)
                    }
                }

                Sep(startInset: S.card)

                // 雨课堂入口
                Button {
                    Haptic.tap()
                    showYuketang = true
                } label: {
                    HStack(spacing: S.m) {
                        Text("雨课堂")
                            .font(.xy(T.body))
                            .foregroundColor(A.ink)
                        Spacer()
                        Pill(text: YuketangAPI.configured ? "已连接" : "未配置",
                             fg: YuketangAPI.configured ? A.green : A.stone,
                             bg: YuketangAPI.configured ? A.greenSoft : A.cardAlt)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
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

    // ---------------- 外观主题 ----------------
    private var themeGroup: some View {
        SectionPanel("外观") {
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
                            HStack(spacing: 3) {
                                ForEach(Array(p.preview.enumerated()), id: \.offset) { _, c in
                                    Circle()
                                        .fill(c)
                                        .frame(width: 11, height: 11)
                                        .overlay(Circle().stroke(A.border, lineWidth: 0.5))
                                }
                            }
                            Text(p.name)
                                .font(.xy(T.label, on ? .semibold : .medium))
                                .foregroundColor(on ? A.ink : A.graphite)
                            Spacer(minLength: 0)
                            if on {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 14))
                                    .foregroundColor(A.green)
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(on ? A.greenSoft : A.cardAlt)
                        .clipShape(RoundedRectangle(cornerRadius: S.radiusMd, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: S.radiusMd, style: .continuous)
                                .stroke(on ? A.green.opacity(0.45) : A.border, lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(PressableStyle())
                }
            }
        }
    }

    // ---------------- 监控与提醒 ----------------
    private var monitorGroup: some View {
        PlainGroup("监控") {
            Panel {
                VStack(alignment: .leading, spacing: S.s) {
                    HStack {
                        Text("轮询间隔")
                            .font(.xy(T.body))
                            .foregroundColor(A.ink)
                        Spacer()
                        Text("\(pollSeconds) 秒")
                            .font(.xy(T.label, .medium))
                            .monospacedDigit()
                            .foregroundColor(A.stone)
                    }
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
                }
                .padding(S.card)

                Sep(startInset: S.card)

                valueRow("扫描模式", vm.smartMode ? "按时段" : "全天") {
                    Haptic.tap()
                    vm.smartMode.toggle()
                    Store.shared.smartMode = vm.smartMode
                    vm.tick &+= 1
                }

                Sep(startInset: S.card)

                valueRow("课表作息", Store.shared.summerTime ? "夏季" : "冬季") {
                    Haptic.tap()
                    Store.shared.summerTime.toggle()
                    vm.tick &+= 1
                }

                Sep(startInset: S.card)

                toggleRow("签到成功提醒", isOn: Binding(
                    get: { Store.shared.alertOnSuccess },
                    set: { v in
                        Store.shared.alertOnSuccess = v
                        vm.tick &+= 1
                    }
                ))

                Sep(startInset: S.card)

                toggleRow(
                    "夜间免打扰",
                    subtitle: Store.shared.quietEnabled
                        ? "\(Store.shared.quietStart)–\(Store.shared.quietEnd) 静默"
                        : nil,
                    isOn: Binding(
                        get: { Store.shared.quietEnabled },
                        set: { v in
                            Store.shared.quietEnabled = v
                            vm.tick &+= 1
                        }
                    )
                )
            }
        }
    }

    // ---------------- 微信推送 ----------------
    private var pushGroup: some View {
        PlainGroup("微信推送") {
            Panel {
                toggleRow("启用推送", isOn: Binding(
                    get: { Store.shared.pushEnabled },
                    set: { v in
                        Store.shared.pushEnabled = v
                        vm.tick &+= 1
                    }
                ))

                Sep(startInset: S.card)

                FieldRow(
                    label: "Server酱 / PushPlus Key",
                    value: Binding(
                        get: { Store.shared.pushKey },
                        set: { v in
                            Store.shared.pushKey = v
                            if !v.trimmingCharacters(in: .whitespaces).isEmpty && !Store.shared.pushEnabled {
                                Store.shared.pushEnabled = true
                            }
                            vm.tick &+= 1
                        }
                    ),
                    placeholder: "填入 SendKey 或 32 位 Token",
                    mono: true
                )
            }
        }
    }

    // ---------------- 关于 ----------------
    private var aboutGroup: some View {
        PlainGroup("关于") {
            Panel {
                infoRow("版本", AppModel.appVersionString)
                Sep(startInset: S.card)
                Button {
                    if !NotifState.granted, let u = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(u)
                    }
                } label: {
                    HStack {
                        Text("系统通知")
                            .font(.xy(T.body))
                            .foregroundColor(A.ink)
                        Spacer()
                        Text(NotifState.granted ? "已开启" : "去开启")
                            .font(.xy(T.label, .medium))
                            .foregroundColor(NotifState.granted ? A.green : A.orange)
                        if !NotifState.granted {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(A.stone)
                        }
                    }
                    .padding(.horizontal, S.card)
                    .frame(height: 46)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Sep(startInset: S.card)
                infoRow("运行机制", "前台监控 · 后台刷新")
            }
        }
    }

    // ---------------- 通用设置行 ----------------
    private func valueRow(_ label: String, _ value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(label)
                    .font(.xy(T.body))
                    .foregroundColor(A.ink)
                Spacer()
                Text(value)
                    .font(.xy(T.label, .medium))
                    .foregroundColor(A.green)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(A.stone)
            }
            .padding(.horizontal, S.card)
            .frame(height: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func toggleRow(_ label: String, subtitle: String? = nil, isOn: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.xy(T.body))
                    .foregroundColor(A.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(.xy(T.caption))
                        .foregroundColor(A.stone)
                }
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(A.green)
        }
        .padding(.horizontal, S.card)
        .frame(minHeight: 48)
        .padding(.vertical, subtitle == nil ? 0 : 6)
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.xy(T.body))
                .foregroundColor(A.ink)
            Spacer()
            Text(value)
                .font(.xy(T.label, .medium))
                .foregroundColor(A.stone)
        }
        .padding(.horizontal, S.card)
        .frame(height: 46)
    }
}
