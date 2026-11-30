import SwiftUI
import Foundation

/// 教务成绩单：四年所有课程 + 学分 + 绩点。
/// 数据源与课表同一条教务会话（JwAPI 的 cookie 罐）。
struct GradesView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var list: [JwAPI.Grade] = []
    @State private var loading = true
    @State private var msg = ""

    var body: some View {
        ZStack {
            A.paper.ignoresSafeArea()
            ScrollView {
                VStack(spacing: S.l) {
                    header
                    if loading {
                        loadingCard
                    } else if !msg.isEmpty {
                        errorCard
                    } else if list.isEmpty {
                        emptyCard
                    } else {
                        summaryCard
                        ForEach(Array(years.enumerated()), id: \.offset) { _, pair in
                            yearSection(pair.0, pair.1)
                        }
                    }
                    Spacer().frame(height: S.xl)
                }
                .padding(.horizontal, S.page)
                .padding(.top, S.m)
                .frame(maxWidth: G.maxContent)
                .frame(maxWidth: .infinity)
            }
        }
        .task { await load() }
    }

    // MARK: - 头

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("成绩单")
                    .font(.xy(T.h1, .bold))
                    .foregroundColor(A.ink)
                Text("教务系统 · 全部学年")
                    .font(.xy(T.caption))
                    .foregroundColor(A.stone)
            }
            Spacer()
            Button {
                Haptic.tap()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(A.graphite)
                    .frame(width: 34, height: 34)
                    .background(A.cardAlt)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
    }

    private var loadingCard: some View {
        Panel {
            HStack(spacing: S.s) {
                ProgressView().scaleEffect(0.8)
                Text("正在读取教务成绩…")
                    .font(.xy(T.body, .medium))
                    .foregroundColor(A.graphite)
                Spacer()
            }
            .padding(S.card)
        }
    }

    private var errorCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: S.s) {
                HStack(spacing: S.s) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(A.orange)
                    Text(msg)
                        .font(.xy(T.body, .medium))
                        .foregroundColor(A.ink)
                }
                Text("教务会话与课表共用：先在设置里完成一次教务登录（含验证码），再回来打开成绩单。")
                    .font(.xy(T.caption))
                    .foregroundColor(A.stone)
                    .lineSpacing(3)
                Button {
                    Task { await load() }
                } label: {
                    Text("重试")
                        .font(.xy(T.body, .semibold))
                        .foregroundColor(A.ink)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(A.cardAlt)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(S.card)
        }
    }

    private var emptyCard: some View {
        Panel {
            Text("没有查到成绩记录")
                .font(.xy(T.body, .medium))
                .foregroundColor(A.graphite)
                .frame(maxWidth: .infinity)
                .padding(S.card)
        }
    }

    // MARK: - 汇总

    private var summaryCard: some View {
        let credits = list.reduce(0) { $0 + $1.credits }
        let numeric = list.compactMap { g -> (Double, Double)? in
            guard let s = g.numericScore else { return nil }
            return (s, g.credits)
        }
        let numCredits = numeric.reduce(0) { $0 + $1.1 }
        let weighted = numCredits > 0 ? numeric.reduce(0) { $0 + $1.0 * $1.1 } / numCredits : 0
        let gpaCredits = list.filter { $0.gpa > 0 }.reduce(0) { $0 + $1.credits }
        let gpa = gpaCredits > 0 ? list.filter { $0.gpa > 0 }.reduce(0) { $0 + $1.gpa * $1.credits } / gpaCredits : 0
        return Panel {
            VStack(spacing: S.m) {
                HStack {
                    metric("总学分", String(format: "%.1f", credits))
                    sepLine
                    metric("加权平均", String(format: "%.2f", weighted))
                    sepLine
                    metric("平均绩点", String(format: "%.2f", gpa))
                }
                Text("共 \(list.count) 门课程 · \(Set(list.map { $0.year }).count) 个学年")
                    .font(.xy(T.micro))
                    .foregroundColor(A.stone)
            }
            .padding(S.card)
        }
    }

    private var sepLine: some View {
        Rectangle().fill(A.border).frame(width: 1, height: 26)
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundColor(A.ink)
                .monospacedDigit()
            Text(title)
                .font(.xy(T.micro))
                .foregroundColor(A.stone)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 学年分组

    private var years: [(String, [JwAPI.Grade])] {
        Dictionary(grouping: list) { $0.year.isEmpty ? "未知学年" : $0.year }
            .map { ($0.key, $0.value.sorted { $0.term < $1.term }) }
            .sorted { $0.0 > $1.0 }
    }

    private func yearSection(_ year: String, _ rows: [JwAPI.Grade]) -> some View {
        let credits = rows.reduce(0) { $0 + $1.credits }
        return VStack(alignment: .leading, spacing: S.s) {
            HStack {
                Text(year)
                    .font(.xy(T.label, .semibold))
                    .foregroundColor(A.graphite)
                Spacer()
                Text(String(format: "%.1f 学分", credits))
                    .font(.xy(T.micro))
                    .foregroundColor(A.stone)
            }
            .padding(.horizontal, 4)

            Panel {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, g in
                        if i > 0 { Sep(startInset: S.card) }
                        gradeRow(g)
                    }
                }
            }
        }
    }

    private func gradeRow(_ g: JwAPI.Grade) -> some View {
        HStack(alignment: .center, spacing: S.s) {
            VStack(alignment: .leading, spacing: 3) {
                Text(g.course)
                    .font(.xy(T.body, .medium))
                    .foregroundColor(A.ink)
                    .lineLimit(2)
                Text(subtitle(g))
                    .font(.xy(T.micro))
                    .foregroundColor(A.stone)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(g.score.isEmpty ? "—" : g.score)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundColor(scoreColor(g.score))
                    .monospacedDigit()
                if g.gpa > 0 {
                    Text(String(format: "绩点 %.2f", g.gpa))
                        .font(.xy(T.micro))
                        .foregroundColor(A.stone)
                        .monospacedDigit()
                }
            }
        }
        .padding(.horizontal, S.card)
        .padding(.vertical, 10)
    }

    private func subtitle(_ g: JwAPI.Grade) -> String {
        var parts: [String] = []
        if !g.category.isEmpty { parts.append(g.category) }
        parts.append(String(format: "%.1f 学分", g.credits))
        if !g.teacher.isEmpty { parts.append(g.teacher) }
        if !g.exam.isEmpty { parts.append(g.exam) }
        return parts.joined(separator: " · ")
    }

    private func scoreColor(_ s: String) -> Color {
        let t = s.trimmingCharacters(in: .whitespaces)
        if let n = Double(t) {
            if n < 60 { return A.red }
            if n >= 90 { return A.green }
            return A.ink
        }
        if t.contains("不及格") || t.contains("不合格") { return A.red }
        if t.contains("合格") || t.contains("优秀") || t.contains("良好") { return A.green }
        return A.ink
    }

    // MARK: - 数据

    private func load() async {
        await MainActor.run { loading = true; msg = "" }
        let r = await JwAPI.grades()
        await MainActor.run {
            list = r.list ?? []
            msg = r.msg
            loading = false
        }
    }
}