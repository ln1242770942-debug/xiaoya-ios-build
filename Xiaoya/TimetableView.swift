import SwiftUI

// ============================================================
//  课表页 —— 周次导航 + 今日/整周 + 时间轴课卡
// ============================================================
struct TimetableView: View {
    @EnvironmentObject var vm: AppModel
    @State private var showTermDialog = false
    @State private var showGrades = false
    @State private var onlyToday = true
    @State private var weekOffset = 0

    private var currentWeek: Int {
        MissGuard.currentWeek(termStartMs: Store.shared.termStartMs,
                              manualWeek: Store.shared.timetableWeek)
    }

    private var activeWeek: Int {
        currentWeek + weekOffset
    }

    var body: some View {
        ScrollView {
            VStack(spacing: S.l) {
                headerBar

                if Store.shared.jwCache.isEmpty {
                    loginCard
                } else {
                    controlStrip
                    timetableBody
                }

                Spacer().frame(height: S.xl)
            }
            .padding(.horizontal, S.page)
            .frame(maxWidth: G.maxContent)
            .frame(maxWidth: .infinity)
        }
        .hardBackdrop()
        .scrollDismissesKeyboard(.interactively)
        .refreshable {
            Haptic.tap()
            if Store.shared.jwCache.isEmpty { await vm.fetchCaptcha() }
            else { await vm.syncTimetable() }
        }
        .sheet(isPresented: $showTermDialog) { termSheet }
        .sheet(isPresented: $showGrades) { GradesView() }
    }

    // ---------------- 顶部标题 + 快捷作息/开学日 ----------------
    private var headerBar: some View {
        HStack(alignment: .center, spacing: S.s) {
            Text("课表")
                .font(.xy(T.h1, .bold))
                .foregroundColor(A.ink)
                .tracking(-0.4)

            Spacer()

            if !Store.shared.jwCache.isEmpty {
                Button {
                    Haptic.tap()
                    showGrades = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "graduationcap")
                            .font(.system(size: 12, weight: .medium))
                        Text("成绩")
                            .font(.xy(T.caption, .medium))
                    }
                    .foregroundColor(A.graphite)
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(A.cardAlt)
                    .clipShape(Capsule())
                }
                .buttonStyle(PressableStyle())

                Button {
                    Haptic.tap()
                    Store.shared.summerTime.toggle()
                    vm.tick &+= 1
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: Store.shared.summerTime ? "sun.max.fill" : "snowflake")
                            .font(.system(size: 11, weight: .semibold))
                        Text(Store.shared.summerTime ? "夏令" : "冬令")
                            .font(.xy(T.caption, .semibold))
                    }
                    .foregroundColor(A.green)
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(A.greenSoft)
                    .clipShape(Capsule())
                }
                .buttonStyle(PressableStyle())

                Button {
                    Haptic.tap()
                    showTermDialog = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "calendar.badge.clock")
                            .font(.system(size: 12, weight: .medium))
                        Text(Store.shared.termStartMs > 0 ? "开学日" : "设开学日")
                            .font(.xy(T.caption, .medium))
                    }
                    .foregroundColor(Store.shared.termStartMs > 0 ? A.graphite : A.orange)
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(Store.shared.termStartMs > 0 ? A.cardAlt : A.orangeSoft)
                    .clipShape(Capsule())
                }
                .buttonStyle(PressableStyle())
            }
        }
        .padding(.top, S.s)
    }

    // ---------------- 周次切换 + 今天/整周 ----------------
    private var controlStrip: some View {
        HStack(spacing: S.m) {
            // ‹ 第 N 周 ›（点击中间文字一键回本周）
            HStack(spacing: 0) {
                Button {
                    Haptic.tap()
                    weekOffset -= 1
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(A.graphite)
                        .frame(width: 40, height: 42)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    if weekOffset != 0 {
                        Haptic.tap()
                        withAnimation(Motion.layout) { weekOffset = 0 }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(weekLabel)
                            .font(.xy(T.body, .semibold))
                            .monospacedDigit()
                            .foregroundColor(A.ink)
                        if weekOffset != 0 {
                            Circle()
                                .fill(A.green)
                                .frame(width: 5, height: 5)
                        }
                    }
                    .frame(minWidth: 74, minHeight: 42)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    Haptic.tap()
                    weekOffset += 1
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(A.graphite)
                        .frame(width: 40, height: 42)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .background(A.card)
            .clipShape(RoundedRectangle(cornerRadius: S.radiusMd, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: S.radiusMd, style: .continuous)
                    .stroke(A.border, lineWidth: 0.6)
            )

            Spacer(minLength: 0)

            // 今天 / 整周分段
            SegmentedBar(
                items: [(true, "今天"), (false, "整周")],
                selection: $onlyToday
            )
            .frame(width: 136)
        }
    }

    private var weekLabel: String {
        activeWeek > 0 ? "第 \(activeWeek) 周" : "第 ? 周"
    }

    // ---------------- 课表主体 ----------------
    private var timetableBody: some View {
        let week = activeWeek
        let courses = vm.jwCourses
        let today = MissGuard.weekday()

        let days: [Int] = onlyToday ? [today] : Array(1...7)
        let visible = days.filter { d in
            courses.contains { $0.weekday == d && (week <= 0 || MissGuard.matchWeek($0.weekText, week)) }
        }

        return VStack(spacing: S.l) {
            if visible.isEmpty {
                EmptyState(
                    icon: "calendar",
                    title: onlyToday && weekOffset == 0 ? "今天没有课" : "这周没有课",
                    detail: week <= 0 ? "先设置开学日，周次才会算准" : "切换其他周次查看完整课表",
                    actionTitle: onlyToday ? "查看整周" : (weekOffset != 0 ? "回到本周" : nil),
                    action: onlyToday
                        ? { withAnimation(Motion.layout) { onlyToday = false } }
                        : (weekOffset != 0 ? { withAnimation(Motion.layout) { weekOffset = 0 } } : nil)
                )
                .xyCard()
            } else {
                ForEach(visible, id: \.self) { d in
                    dayBlock(day: d, week: week, isToday: d == today && weekOffset == 0)
                }
            }
        }
    }

    private func dayBlock(day: Int, week: Int, isToday: Bool) -> some View {
        let list = vm.jwCourses
            .filter { $0.weekday == day && (week <= 0 || MissGuard.matchWeek($0.weekText, week)) }
            .sorted { (JwAPI.majorSection($0.startSection), $0.startSection)
                    < (JwAPI.majorSection($1.startSection), $1.startSection) }

        return VStack(alignment: .leading, spacing: S.s) {
            HStack(alignment: .firstTextBaseline, spacing: S.s) {
                Text(dayTitle(day))
                    .font(.xy(T.h2, .semibold))
                    .foregroundColor(isToday ? A.ink : A.graphite)
                if isToday {
                    Pill(text: "今天", fg: A.green, bg: A.greenSoft)
                }
                Spacer()
                Text("\(list.count) 节")
                    .font(.xy(T.caption, .medium))
                    .monospacedDigit()
                    .foregroundColor(A.stone)
            }
            .padding(.horizontal, 4)
            .padding(.top, 2)

            VStack(spacing: 10) {
                ForEach(list) { c in
                    courseCard(c, isToday: isToday)
                }
            }
        }
    }

    private func dayTitle(_ d: Int) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        let cal = Calendar.current
        let today = Date()
        let todayWd = MissGuard.weekday()
        let delta = (d - todayWd) + weekOffset * 7
        let date = cal.date(byAdding: .day, value: delta, to: today) ?? today
        return "\(JwAPI.weekdayName(d)) · \(f.string(from: date))"
    }

    private func courseCard(_ c: JwAPI.Course, isToday: Bool) -> some View {
        let span = JwAPI.sectionTime(c.startSection, summer: Store.shared.summerTime)
        let parts = span.components(separatedBy: "-")
        let start = parts.first ?? ""
        let end = parts.count > 1 ? parts[1] : ""
        let major = JwAPI.majorSection(c.startSection)
        let tint = A.subject[abs(c.name.hashValue) % A.subject.count]

        return HStack(alignment: .center, spacing: S.m) {
            // 左侧时间轴
            VStack(alignment: .leading, spacing: 3) {
                Text(start)
                    .font(.system(size: 16, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(A.ink)
                Text(end)
                    .font(.system(size: 12, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(A.stone)
            }
            .frame(width: 50, alignment: .leading)

            // 科目色标
            Capsule()
                .fill(tint)
                .frame(width: 3, height: 42)

            // 课程信息
            VStack(alignment: .leading, spacing: 4) {
                Text(c.name)
                    .font(.xy(15.5, .semibold))
                    .foregroundColor(A.ink)
                    .lineLimit(2)

                let meta = [c.room, c.teacher].filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta)
                        .font(.xy(T.caption))
                        .foregroundColor(A.graphite)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            // 节次胶囊
            Text("第\(major)大节")
                .font(.xy(T.micro, .semibold))
                .foregroundColor(tint)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(tint.opacity(A.isDark ? 0.14 : 0.10))
                .clipShape(RoundedRectangle(cornerRadius: G.rChip, style: .continuous))
        }
        .padding(.horizontal, S.card)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .xyCard()
    }

    // ---------------- 未同步：登录表单 ----------------
    private var loginCard: some View {
        VStack(spacing: S.m) {
            PlainGroup("教务系统") {
                Panel {
                    FieldRow(label: "教务学号", value: Binding(
                        get: { Store.shared.jwUser },
                        set: { Store.shared.jwUser = $0; vm.jwError = "" }
                    ), placeholder: "与星火慕课相同", numeric: true, mono: true, showSep: true)

                    FieldRow(label: "教务密码", value: Binding(
                        get: { Store.shared.jwPassword },
                        set: { Store.shared.jwPassword = $0; vm.jwError = "" }
                    ), placeholder: "输入教务密码", password: true, showSep: true)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("验证码")
                            .font(.xy(T.caption, .medium))
                            .foregroundColor(A.stone)
                        HStack(spacing: S.m) {
                            TextField("输入验证码", text: $vm.jwCode)
                                .font(.system(size: 16, design: .monospaced))
                                .foregroundColor(A.ink)
                                .keyboardType(.asciiCapable)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .frame(maxWidth: .infinity)

                            Button {
                                Haptic.tap()
                                Task { await vm.fetchCaptcha() }
                            } label: {
                                Group {
                                    if let cap = vm.jwCaptcha,
                                       let data = Data(base64Encoded: cap.imageBase64),
                                       let img = UIImage(data: data) {
                                        Image(uiImage: img).resizable().scaledToFit()
                                    } else {
                                        Text(vm.jwLoading ? "加载中" : "刷新")
                                            .font(.xy(T.caption, .medium))
                                            .foregroundColor(A.graphite)
                                    }
                                }
                                .frame(width: 104, height: 40)
                                .background(A.cardAlt)
                                .clipShape(RoundedRectangle(cornerRadius: G.rChip, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: G.rChip, style: .continuous)
                                        .stroke(A.border, lineWidth: 0.6)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, S.card)
                    .padding(.vertical, S.m)
                }
            }

            if !vm.jwError.isEmpty {
                ErrorBar(title: vm.jwError)
            }

            PrimaryButton(text: "登录并同步课表", loading: vm.jwLoading) {
                Task { await vm.loginJw() }
            }

            Text("密码仅保存于本机钥匙串")
                .font(.xy(T.caption))
                .foregroundColor(A.stone)
        }
        .onAppear {
            if vm.jwCaptcha == nil { Task { await vm.fetchCaptcha() } }
        }
    }

    // ---------------- 开学日选择弹窗 ----------------
    private var termSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: S.m) {
                Text("选择本学期第一周周一")
                    .font(.xy(T.label))
                    .foregroundColor(A.stone)
                    .padding(.horizontal, 4)

                DatePicker("", selection: Binding(
                    get: {
                        Store.shared.termStartMs > 0
                            ? Date(timeIntervalSince1970: Double(Store.shared.termStartMs) / 1000)
                            : Date()
                    },
                    set: { Store.shared.termStartMs = Int64($0.timeIntervalSince1970 * 1000) }
                ), displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .tint(A.green)
                .padding(S.s)
                .xyCard()

                Spacer()
            }
            .padding(S.page)
            .hardBackdrop()
            .navigationTitle("开学日")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showTermDialog = false }
                        .foregroundColor(A.graphite)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        Haptic.success()
                        showTermDialog = false
                        vm.tick &+= 1
                    }
                    .fontWeight(.semibold)
                    .foregroundColor(A.green)
                }
            }
        }
        .presentationDetents([.large])
    }
}
