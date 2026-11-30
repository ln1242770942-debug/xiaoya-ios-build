import SwiftUI

// ============================================================
//  日志页 —— 严格对照 Android APK
//  结构：按天分组 + "今天 N 次 · M 成功" + 每条独立卡片（红/绿点 + 时间 + 动作·详情）
// ============================================================
struct LogView: View {
    @EnvironmentObject var vm: AppModel

    private var grouped: [(day: String, items: [LogItem])] {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        var order: [String] = []
        var map: [String: [LogItem]] = [:]
        for it in vm.logs {
            let k = f.string(from: Date(timeIntervalSince1970: Double(it.ts) / 1000))
            if map[k] == nil { order.append(k) }
            map[k, default: []].append(it)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: S.l) {
                PageHeader(title: "运行日志")

                if vm.logs.isEmpty {
                    EmptyState(icon: "list.bullet.rectangle",
                               title: "还没有运行记录",
                               detail: "打开监控后，每次检测到签到都会记在这里。")
                        .xyCard()
                } else {
                    ForEach(Array(grouped.enumerated()), id: \.offset) { _, g in
                        daySection(g.day, g.items)
                    }

                    GhostButton(text: "清空日志") {
                        Haptic.warning()
                        Store.shared.clearLogs()
                        vm.refreshLogs()
                    }
                    .padding(.top, S.s)
                }

                Spacer().frame(height: S.xxl)
            }
            .padding(.horizontal, S.page)
            .frame(maxWidth: G.maxContent)
            .frame(maxWidth: .infinity)
        }
        .refreshable {
            Haptic.tap()
            vm.refreshLogs()
        }
    }

    private func daySection(_ day: String, _ items: [LogItem]) -> some View {
        let okN = items.filter { $0.ok }.count
        return VStack(alignment: .leading, spacing: S.m) {
            // APK：今天 / N 次 · M 成功
            HStack(spacing: S.s) {
                Text(dayLabel(day))
                    .font(.xy(T.h2, .semibold))
                    .foregroundColor(A.ink)
                Text("\(items.count) 次 · \(okN) 成功")
                    .font(.xy(T.caption))
                    .foregroundColor(A.stone)
            }
            .padding(.top, S.s)

            ForEach(items) { it in
                logCard(it)
            }
        }
    }

    private func logCard(_ it: LogItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: S.s) {
                Circle()
                    .fill(it.ok ? A.green : A.red)
                    .frame(width: 6, height: 6)
                Text(it.course)
                    .font(.xy(T.body, .medium))
                    .foregroundColor(A.ink)
                    .lineLimit(1)
                Spacer()
                Text(tsText(it.ts))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(A.stone)
            }
            HStack(spacing: 4) {
                Text(it.action)
                    .font(.xy(T.caption))
                    .foregroundColor(it.ok ? A.graphite : A.red.opacity(0.9))
                if !it.detail.isEmpty {
                    Text("·")
                        .font(.xy(T.caption))
                        .foregroundColor(A.stone)
                    Text(it.detail)
                        .font(.xy(T.caption))
                        .foregroundColor(it.ok ? A.stone : A.red.opacity(0.9))
                        .lineLimit(2)
                }
            }
        }
        .padding(.horizontal, G.cardPad)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(A.card)
        .clipShape(RoundedRectangle(cornerRadius: G.rCard, style: .continuous))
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

    private func tsText(_ ms: Int64) -> String {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm"
        return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }
}
