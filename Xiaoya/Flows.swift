import SwiftUI

// ============================================================
//  免责声明页 —— 单卡四行，一屏清晰可读
// ============================================================
struct DisclaimerScreen: View {
    var onAccept: () -> Void
    var onExit: () -> Void

    private let items: [(icon: String, title: String, body: String)] = [
        ("sparkles.rectangle.stack",
         "辅助签到",
         "在你已登录的学校平台上按课表自动检查并提交签到，不修改学校系统数据。"),
        ("bolt.shield",
         "支持范围",
         "自动处理二维码与一键签到；定位签到需本人在教室完成，本机不会代签。"),
        ("exclamationmark.triangle",
         "使用须知",
         "签到结果以学校平台为准；若平台调整规则功能可能失效，使用后果自负。"),
        ("lock.shield",
         "本地隐私",
         "账号、密码与课表仅保存在本机及系统钥匙串中，不上传至任何服务器。"),
    ]

    @State private var agreed = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: S.xl) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("小雅助手")
                            .font(.xy(T.hero, .bold))
                            .foregroundColor(A.ink)
                            .tracking(-0.5)
                        Text("开始前请确认以下四点说明")
                            .font(.xy(T.body))
                            .foregroundColor(A.stone)
                    }
                    .padding(.top, S.xl)

                    Panel {
                        ForEach(Array(items.enumerated()), id: \.offset) { idx, it in
                            HStack(alignment: .top, spacing: 14) {
                                Image(systemName: it.icon)
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(A.green)
                                    .frame(width: 28, height: 28)
                                    .padding(.top, 1)

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(it.title)
                                        .font(.xy(T.body, .semibold))
                                        .foregroundColor(A.ink)
                                    Text(it.body)
                                        .font(.xy(T.label))
                                        .foregroundColor(A.graphite)
                                        .lineSpacing(3)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(S.card)
                            if idx < items.count - 1 { Sep(startInset: S.card + 42) }
                        }
                    }
                }
                .padding(.horizontal, S.page)
                .padding(.bottom, S.xl)
            }

            VStack(spacing: S.m) {
                Sep()
                Button {
                    Haptic.tap()
                    agreed.toggle()
                } label: {
                    HStack(spacing: S.s) {
                        Image(systemName: agreed ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(agreed ? A.green : A.stone)
                        Text("我已阅读并同意以上说明")
                            .font(.xy(T.label, .medium))
                            .foregroundColor(A.ink)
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
                        .frame(minHeight: 40)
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
//  失败横幅
// ============================================================
struct FailureBanner: View {
    @EnvironmentObject var vm: AppModel
    var onRelogin: (() -> Void)? = nil

    var body: some View {
        let failed = !vm.lastResults.isEmpty && vm.lastResults.allSatisfy { !$0.ok }
        if failed, let first = vm.lastResults.first {
            HStack(alignment: .center, spacing: S.m) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(A.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("本轮未签上")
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
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .background(A.orange.opacity(0.14))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(A.orangeSoft)
            .clipShape(RoundedRectangle(cornerRadius: S.radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: S.radius, style: .continuous)
                    .stroke(A.orange.opacity(0.28), lineWidth: 0.6)
            )
        }
    }
}

// ============================================================
//  时段确认弹窗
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
            VStack(alignment: .leading, spacing: 4) {
                Text("按今日课表生成时段")
                    .font(.xy(20, .bold))
                    .foregroundColor(A.ink)
                Text(slots.isEmpty ? "今日无课或尚未同步课表" : "课前 20 分钟至下课自动值守")
                    .font(.xy(T.label))
                    .foregroundColor(A.stone)
            }

            if !slots.isEmpty {
                ScrollView {
                    Panel {
                        ForEach(Array(slots.enumerated()), id: \.element.id) { idx, s in
                            HStack(spacing: S.m) {
                                Text(s.text)
                                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                    .foregroundColor(A.ink)
                                Spacer()
                                Text(s.courses.joined(separator: "、"))
                                    .font(.xy(T.caption))
                                    .foregroundColor(A.stone)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, S.card)
                            .frame(height: 46)
                            if idx < slots.count - 1 { Sep(startInset: S.card) }
                        }
                    }
                }
                .frame(maxHeight: 240)
            }

            Spacer()

            HStack(spacing: S.m) {
                GhostButton(text: "取消") { dismiss() }
                PrimaryButton(text: "生成时段", enabled: !slots.isEmpty) {
                    Haptic.success()
                    vm.smartMode = true
                    Store.shared.smartMode = true
                    vm.planWindowsFromTimetable()
                    dismiss()
                }
            }
        }
        .padding(S.page)
        .padding(.top, S.s)
        .hardBackdrop()
    }
}
