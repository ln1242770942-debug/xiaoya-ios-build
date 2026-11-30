import SwiftUI

// ============================================================
//  日志页 —— 筛选条 + 按天分组原生列表
// ============================================================
struct LogView: View {
    @EnvironmentObject var vm: AppModel
    @State private var filter = 0 // 0=全部, 1=成功, 2=失败
    @State private var showClear = false

    private var filteredLogs: [LogItem] {
        switch filter {
        case 1: return vm.logs.filter { $0.ok }
        case 2: return vm.logs.filter { !$0.ok }
        default: return vm.logs
        }
    }

    private var grouped: [(day: String, items: [LogItem])] {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        var order: [String] = []
        var map: [String: [LogItem]] = [:]
        for it in filteredLogs {
            let k = f.string(from: Date(timeIntervalSince1970: Double(it.ts) / 1000))
            if map[k] == nil { order.append(k) }
            map[k, default: []].append(it)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: S.l) {
                headerBar

                if !vm.logs.isEmpty {
                    SegmentedBar(
                        items: [(0, "全部"), (1, "成功"), (2, "未签")],
                        selection: $filter
                    )
                }

                if vm.logs.isEmpty {
                    EmptyState(
                        icon: "clock.arrow.circlepath",
                        title: "暂无运行记录",
                        detail: "开启监控后，每次签到记录会显示在这里"
                    )
                    .xyCard()
                } else if filteredLogs.isEmpty {
                    EmptyState(
                        icon: filter == 2 ? "checkmark.circle" : "tray",
                        title: filter == 2 ? "没有失败记录" : "暂无匹配记录",
                        detail: ""
                    )
                    .xyCard()
                } else {
                    ForEach(Array(grouped.enumerated()), id: \.offset) { _, g in
                        daySection(g.day, g.items)
                    }
                }

                Spacer().frame(height: S.xl)
            }
            .padding(.horizontal, S.page)
            .frame(maxWidth: G.maxContent)
            .frame(maxWidth: .infinity)
        }
        .hardBackdrop()
        .refreshable {
            Haptic.tap()
            vm.refreshLogs()
        }
        .confirmationDialog("清空全部运行日志？", isPresented: $showClear) {
            Button("清空日志", role: .destructive) {
                Haptic.warning()
                Store.shared.clearLogs()
                vm.refreshLogs()
            }
            Button("取消", role: .cancel) {}
        }
    }

    private var headerBar: some View {
        HStack(alignment: .center) {
            Text("日志")
                .font(.xy(T.h1, .bold))
                .foregroundColor(A.ink)
                .tracking(-0.4)
            Spacer()
            if !vm.logs.isEmpty {
                Button {
                    Haptic.tap()
                    showClear = true
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(A.stone)
                        .frame(width: 36, height: 36)
                        .background(A.card)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(A.border, lineWidth: 0.6))
                }
                .buttonStyle(PressableStyle())
                .hit44()
            }
        }
        .padding(.top, S.s)
    }

    private func daySection(_ day: String, _ items: [LogItem]) -> some View {
        let okN = items.filter { $0.ok }.count
        return VStack(alignment: .leading, spacing: S.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(dayLabel(day))
                    .font(.xy(T.label, .semibold))
                    .foregroundColor(A.stone)
                Spacer()
                Text("\(okN)/\(items.count) 成功")
                    .font(.xy(T.caption, .medium))
                    .monospacedDigit()
                    .foregroundColor(A.stone)
            }
            .padding(.horizontal, 4)

            Panel {
                ForEach(Array(items.enumerated()), id: \.element.id) { idx, it in
                    logRow(it)
                    if idx < items.count - 1 { Sep(startInset: S.card + 24) }
                }
            }
        }
    }

    private func logRow(_ it: LogItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: it.ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(it.ok ? A.green : A.red)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: S.s) {
                    Text(it.course)
                        .font(.xy(T.body, .medium))
                        .foregroundColor(A.ink)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(timeText(it.ts))
                        .font(.system(size: 12, design: .monospaced))
                        .monospacedDigit()
                        .foregroundColor(A.stone)
                }

                let desc = it.detail.isEmpty ? it.action : "\(it.action) · \(it.detail)"
                Text(desc)
                    .font(.xy(T.caption))
                    .foregroundColor(it.ok ? A.graphite : A.red.opacity(0.9))
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, S.card)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func dayLabel(_ key: String) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let today = f.string(from: Date())
        let cal = Calendar.current
        let yesterday = f.string(from: cal.date(byAdding: .day, value: -1, to: Date()) ?? Date())
        if key == today { return "今天" }
        if key == yesterday { return "昨天" }
        return String(key.suffix(5))
    }

    private func timeText(_ ms: Int64) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }
}
