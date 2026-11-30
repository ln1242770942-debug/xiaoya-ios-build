import SwiftUI

// ============================================================
//  免责声明页 —— 对应 Android DisclaimerScreen.kt
//  独立状态位，老用户直接放行
// ============================================================
struct DisclaimerScreen: View {
    var onAccept: () -> Void
    var onExit: () -> Void

    private let items: [(String, String)] = [
        ("这是什么",
         "小雅助手是一个辅助工具：在你自己已经登录的学校平台上，"
         + "按课表时间自动检查并提交签到。它不代你登录，也不修改学校系统的任何数据。"),
        ("它做什么",
         "· 读取你的课表，算出每节课的开签时段\n"
         + "· 在时段内按你设定的间隔检查是否有新签到\n"
         + "· 二维码/一键签到自动提交；定位签到需要本人在教室，App 不会代签"),
        ("你需要知道",
         "· 签到是否成功，最终由学校平台判定，本工具不保证结果\n"
         + "· 学校若调整签到规则或接口，功能可能失效\n"
         + "· 使用本工具产生的一切后果由使用者自行承担"),
        ("你的数据在哪",
         "账号、密码、课表全部只存在这台手机里。密码保存在系统钥匙串，"
         + "不会上传到任何服务器。"),
    ]

    @State private var agreed = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: S.l) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("使用前须知")
                            .font(.xy(T.h1, .bold))
                            .foregroundColor(A.ink)
                        Text("请你先读完下面四条")
                            .font(.xy(T.label))
                            .foregroundColor(A.stone)
                    }
                    .padding(.top, S.xl)

                    ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(it.0)
                                .font(.xy(T.body, .semibold))
                                .foregroundColor(A.ink)
                            Text(it.1)
                                .font(.xy(T.label))
                                .foregroundColor(A.graphite)
                                .lineSpacing(4)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(S.card)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .xyCard()
                    }

                    Spacer().frame(height: S.l)
                }
                .padding(.horizontal, S.page)
            }

            // 底部操作条
            VStack(spacing: S.m) {
                Sep()
                Button {
                    Haptic.tap()
                    agreed.toggle()
                } label: {
                    HStack(spacing: S.s) {
                        Image(systemName: agreed ? "checkmark.square.fill" : "square")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(agreed ? A.green : A.stone)
                        Text("我已阅读并同意以上说明")
                            .font(.xy(T.label))
                            .foregroundColor(A.graphite)
                        Spacer()
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                PrimaryButton(text: "同意并继续", enabled: agreed) {
                    Haptic.success()
                    onAccept()
                }

                Button(action: onExit) {
                    Text("退出")
                        .font(.xy(T.label))
                        .foregroundColor(A.stone)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, S.page)
            .padding(.bottom, S.s)
            .background(A.paper)
        }
        .hardBackdrop()
    }
}

// ============================================================
//  失败置顶横幅 —— 对应 Android FailureBanner.kt
//  只保留一处"登录已过期"，避免与横幅层重复
// ============================================================
struct FailureBanner: View {
    @EnvironmentObject var vm: AppModel
    var onRelogin: (() -> Void)? = nil

    var body: some View {
        // 登录过期由 StatusBanners 统一呈现，这里只处理"本轮失败"这类
        let failed = !vm.lastResults.isEmpty && vm.lastResults.allSatisfy { !$0.ok }
        if failed, let first = vm.lastResults.first {
            HStack(alignment: .top, spacing: S.m) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(A.orange)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text("本轮没有签上")
                        .font(.xy(T.label, .semibold))
                        .foregroundColor(A.ink)
                    Text(PlainWords.explain(first.detail))
                        .font(.xy(T.caption))
                        .foregroundColor(A.graphite)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if let onRelogin {
                    Button(action: onRelogin) {
                        Text("重试")
                            .font(.xy(T.caption, .semibold))
                            .foregroundColor(A.orange)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, S.m)
            .padding(.vertical, S.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(A.orangeSoft)
            .clipShape(RoundedRectangle(cornerRadius: S.radiusMd, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: S.radiusMd, style: .continuous)
                    .stroke(A.orange.opacity(0.3), lineWidth: 1)
            )
        }
    }
}

// ============================================================
//  时段确认弹窗 —— 对应 Android SlotPlanDialog.kt
// ============================================================
struct SlotPlanSheet: View {
    @EnvironmentObject var vm: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let week = MissGuard.currentWeek(termStartMs: Store.shared.termStartMs,
                                        manualWeek: Store.shared.timetableWeek)
        let slots = TimetableWindows.today(courses: vm.jwCourses,
                                           weekday: MissGuard.weekday(),
                                           week: week,
                                           summer: Store.shared.summerTime)

        VStack(alignment: .leading, spacing: S.l) {
            Text("按今天课表生成时段")
                .font(.xy(T.h2, .semibold))
                .foregroundColor(A.ink)

            if slots.isEmpty {
                Text("今天按课表没有课，生成不了时段。\n可以先去课表页同步课表，或者手动填一个时段。")
                    .font(.xy(T.label))
                    .foregroundColor(A.graphite)
                    .lineSpacing(3)
            } else {
                Text("每节从「上课前 20 分钟」扫到下课（含 5 分钟缓冲）：")
                    .font(.xy(T.label))
                    .foregroundColor(A.graphite)

                ScrollView {
                    VStack(spacing: S.s) {
                        ForEach(slots) { s in
                            HStack {
                                Text(s.text)
                                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                                    .foregroundColor(A.ink)
                                Spacer()
                                Text(s.courses.joined(separator: "、"))
                                    .font(.xy(T.caption))
                                    .foregroundColor(A.stone)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 40)
                            .background(A.cardAlt)
                            .clipShape(RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous))
                        }
                    }
                }
                .frame(maxHeight: 220)
            }

            Spacer()
            HStack(spacing: S.m) {
                GhostButton(text: "取消") { dismiss() }
                PrimaryButton(text: "按这个生成", enabled: !slots.isEmpty) {
                    Haptic.success()
                    vm.smartMode = true
                    Store.shared.smartMode = true
                    vm.planWindowsFromTimetable()
                    dismiss()
                }
            }
        }
        .padding(S.page)
        .hardBackdrop()
        .presentationDetents([.medium, .large])
    }
}
