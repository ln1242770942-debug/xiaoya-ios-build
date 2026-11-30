import SwiftUI

// ============================================================
//  课表页 —— 严格对照 Android APK
//  结构：周次切换器 + 今天/整周分段 + 作息标签 + 日期标题 + 课卡（时间轴+色条+徽章）
// ============================================================
struct TimetableView: View {
    @EnvironmentObject var vm: AppModel
    @State private var showTermDialog = false
    @State private var onlyToday = true
    @State private var weekOffset = 0

    private var currentWeek: Int {
        MissGuard.currentWeek(termStartMs: Store.shared.termStartMs,
                              manualWeek: Store.shared.timetableWeek)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: S.l) {
                PageHeader(title: "本周课程")

                if Store.shared.jwCache.isEmpty {
                    loginCard
                } else {
                    weekSwitcher
                    timetableBody
                }

                Spacer().frame(height: S.xxl)
            }
            .padding(.horizontal, S.page)
            .frame(maxWidth: G.maxContent)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable {
            Haptic.tap()
            if Store.shared.jwCache.isEmpty { await vm.fetchCaptcha() }
            else { await vm.syncTimetable() }
        }
        .sheet(isPresented: $showTermDialog) { termSheet }
    }

    // ---------------- 周次切换器 ----------------
    private var weekSwitcher: some View {
        VStack(spacing: S.m) {
            HStack(spacing: S.m) {
                // ‹ 第 N 周 ›
                HStack(spacing: 0) {
                    Button {
                        Haptic.tap()
                        weekOffset -= 1
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(A.graphite)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)

                    Text(weekLabel)
                        .font(.xy(15, .semibold))
                        .foregroundColor(A.ink)
                        .frame(minWidth: 76)

                    Button {
                        Haptic.tap()
                        weekOffset += 1
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(A.graphite)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                }
                .background(A.cardAlt)
                .clipShape(RoundedRectangle(cornerRadius: S.radiusMd, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: S.radiusMd, style: .continuous)
                        .stroke(A.border, lineWidth: 1)
                )

                Spacer()

                // 今天 / 整周
                HStack(spacing: 0) {
                    segBtn("今天", on: onlyToday) { onlyToday = true }
                    segBtn("整周", on: !onlyToday) { onlyToday = false }
                }
                .background(A.cardAlt)
                .clipShape(RoundedRectangle(cornerRadius: S.radiusMd, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: S.radiusMd, style: .continuous)
                        .stroke(A.border, lineWidth: 1)
                )
            }

            // 作息 / 学期 标签
            HStack(spacing: S.s) {
                Button {
                    Haptic.tap()
                    Store.shared.summerTime.toggle()
                    vm.tick &+= 1
                } label: {
                    Text(Store.shared.summerTime ? "夏季作息" : "冬季作息")
                        .font(.xy(T.caption, .semibold))
                        .foregroundColor(A.green)
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(A.greenSoft)
                        .clipShape(RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous)
                                .stroke(A.green.opacity(0.35), lineWidth: 1)
                        )
                }
                .buttonStyle(PressableStyle())

                Button {
                    showTermDialog = true
                } label: {
                    Text(Store.shared.termStartMs > 0 ? "学期已设" : "设开学日")
                        .font(.xy(T.caption, .semibold))
                        .foregroundColor(A.graphite)
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(A.cardAlt)
                        .clipShape(RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous)
                                .stroke(A.border, lineWidth: 1)
                        )
                }
                .buttonStyle(PressableStyle())
                Spacer()
            }
        }
    }

    private func segBtn(_ t: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptic.tap()
            action()
        } label: {
            Text(t)
                .font(.xy(13, .medium))
                .foregroundColor(on ? A.ink : A.stone)
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(on ? A.fill2 : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var weekLabel: String {
        let w = currentWeek + weekOffset
        return w > 0 ? "第 \(w) 周" : "第 ? 周"
    }

    // ---------------- 课表主体 ----------------
    private var timetableBody: some View {
        let week = currentWeek + weekOffset
        let courses = vm.jwCourses
        let today = MissGuard.weekday()

        let days: [Int] = onlyToday ? [today] : Array(1...7)
        let visible = days.filter { d in
            courses.contains { $0.weekday == d && (week <= 0 || MissGuard.matchWeek($0.weekText, week)) }
        }

        return VStack(spacing: S.l) {
            if visible.isEmpty {
                EmptyState(icon: "calendar",
                           title: onlyToday ? "今天没有课" : "这周没有课",
                           detail: "换一周看看，或者去设置开学日让周次算准。")
                    .xyCard()
            } else {
                ForEach(visible, id: \.self) { d in
                    dayBlock(day: d, week: week, isToday: d == today)
                }
            }
        }
    }

    private func dayBlock(day: Int, week: Int, isToday: Bool) -> some View {
        let list = vm.jwCourses
            .filter { $0.weekday == day && (week <= 0 || MissGuard.matchWeek($0.weekText, week)) }
            .sorted { (JwAPI.majorSection($0.startSection), $0.startSection)
                    < (JwAPI.majorSection($1.startSection), $1.startSection) }

        return VStack(alignment: .leading, spacing: S.m) {
            // APK：日期标题 + "N 节课"
            VStack(alignment: .leading, spacing: 2) {
                Text(dayTitle(day))
                    .font(.xy(T.h2, .semibold))
                    .foregroundColor(isToday ? A.ink : A.graphite)
                Text("\(list.count) 节课")
                    .font(.xy(T.caption))
                    .foregroundColor(A.stone)
            }
            .padding(.top, S.s)

            ForEach(list) { c in
                courseCard(c, isToday: isToday)
            }
        }
    }

    private func dayTitle(_ d: Int) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        // 计算该 weekday 对应的日期（本周内）
        let cal = Calendar.current
        let today = Date()
        let todayWd = MissGuard.weekday()
        let delta = d - todayWd
        let date = cal.date(byAdding: .day, value: delta, to: today) ?? today
        return "\(JwAPI.weekdayName(d)) · \(f.string(from: date))"
    }

    /// APK 课卡：左侧时间（上下两行）+ 中间科目色竖条 + 课名/教室/老师 + 右侧第N大节徽章
    private func courseCard(_ c: JwAPI.Course, isToday: Bool) -> some View {
        let span = JwAPI.sectionTime(c.startSection, summer: Store.shared.summerTime)
        let parts = span.components(separatedBy: "-")
        let start = parts.first ?? ""
        let end = parts.count > 1 ? parts[1] : ""
        let major = JwAPI.majorSection(c.startSection)
        let tint = A.subject[abs(c.name.hashValue) % A.subject.count]

        return HStack(alignment: .top, spacing: S.m) {
            // 时间列
            VStack(alignment: .leading, spacing: 2) {
                Text(start)
                    .font(.system(size: 17, weight: .semibold, design: .monospaced))
                    .foregroundColor(A.ink)
                Text(end)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(A.stone)
            }
            .frame(width: 54, alignment: .leading)

            // 科目色竖条
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(tint)
                .frame(width: 3)
                .frame(maxHeight: .infinity)

            // 主信息
            VStack(alignment: .leading, spacing: 3) {
                Text(c.name)
                    .font(.xy(15, .semibold))
                    .foregroundColor(A.ink)
                    .lineLimit(2)
                if !c.room.isEmpty {
                    Text(c.room)
                        .font(.xy(T.caption))
                        .foregroundColor(A.graphite)
                        .lineLimit(1)
                }
                if !c.teacher.isEmpty {
                    Text(c.teacher)
                        .font(.xy(10))
                        .foregroundColor(A.stone)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)

            // 第 N 大节徽章
            Text("第\(major)大节")
                .font(.xy(10, .medium))
                .foregroundColor(tint)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(tint.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .padding(.horizontal, G.cardPad)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(A.card)
        .clipShape(RoundedRectangle(cornerRadius: G.rCard, style: .continuous))
    }

    // ---------------- 未同步：登录表单 ----------------
    private var loginCard: some View {
        VStack(spacing: S.m) {
            Panel {
                FieldRow(label: "教务学号", value: Binding(
                    get: { Store.shared.jwUser },
                    set: { Store.shared.jwUser = $0; vm.jwError = "" }
                ), placeholder: "与星火慕课同一学号", numeric: true, mono: true, showSep: true)

                FieldRow(label: "教务密码", value: Binding(
                    get: { Store.shared.jwPassword },
                    set: { Store.shared.jwPassword = $0; vm.jwError = "" }
                ), placeholder: "教务系统密码", password: true, showSep: true)

                VStack(alignment: .leading, spacing: 6) {
                    Text("验证码")
                        .font(.xy(T.caption, .semibold))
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
                            Task { await vm.fetchCaptcha() }
                        } label: {
                            Group {
                                if let cap = vm.jwCaptcha,
                                   let data = Data(base64Encoded: cap.imageBase64),
                                   let img = UIImage(data: data) {
                                    Image(uiImage: img).resizable().scaledToFit()
                                } else {
                                    Text(vm.jwLoading ? "获取中" : "获取")
                                        .font(.xy(T.caption))
                                        .foregroundColor(A.graphite)
                                }
                            }
                            .frame(width: 100, height: 40)
                            .background(A.cardAlt)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(A.border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, S.card)
                .padding(.vertical, S.m)
            }

            if !vm.jwError.isEmpty {
                ErrorBar(title: vm.jwError)
            }

            PrimaryButton(text: "登录教务并同步课表", loading: vm.jwLoading) {
                Task { await vm.loginJw() }
            }

            Text("教务密码只存在这台手机的钥匙串里，不会上传。")
                .font(.xy(T.caption))
                .foregroundColor(A.stone)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .onAppear {
            if vm.jwCaptcha == nil { Task { await vm.fetchCaptcha() } }
        }
    }

    private var termSheet: some View {
        VStack(alignment: .leading, spacing: S.l) {
            Text("设置开学日")
                .font(.xy(T.h2, .semibold))
                .foregroundColor(A.ink)
            Text("填本学期第一周的周一。App 用它推算当前第几周。")
                .font(.xy(T.label))
                .foregroundColor(A.graphite)
                .lineSpacing(3)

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

            Spacer()
            HStack(spacing: S.m) {
                GhostButton(text: "取消") { showTermDialog = false }
                PrimaryButton(text: "保存修改") {
                    Haptic.success()
                    showTermDialog = false
                    vm.tick &+= 1
                }
            }
        }
        .padding(S.page)
        .hardBackdrop()
        .presentationDetents([.large])
    }
}
