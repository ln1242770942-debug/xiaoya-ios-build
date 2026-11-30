import SwiftUI

// ============================================================
//  GRID —— 布局栅格与尺寸约束
//
//  解决「每个元素又宽又长」：
//   ① 内容区限宽（可读性上限 ~72 字符）
//   ② 通栏拆成 2/3/4 列
//   ③ 控件按内容定宽，不 100% 拉满
//   ④ 8pt 间距节奏，靠间距分组而非堆分割线
// ============================================================

enum G {
    /// 内容最大宽度（可读性上限）。超出后居中，不再拉伸。
    /// 参照 15-17pt 正文在 iPhone 上约 36-42 字符，iPad/横屏放宽到 72
    static let maxContent: CGFloat = 720
    /// 单列文本最大宽度（长段落用这个，约 65-72 字符）
    static let maxProse: CGFloat = 620

    /// 栅格列间距
    static let gap: CGFloat = 8
    /// 页面左右边距
    static let page: CGFloat = 20
    /// 卡片内边距（比原来 16 收紧）
    static let cardPad: CGFloat = 14
    /// 区块之间的垂直间距
    static let sectionGap: CGFloat = 16

    /// 圆角
    static let rCard: CGFloat = 16
    static let rControl: CGFloat = 10
    static let rChip: CGFloat = 8

    /// 主按钮高度（56 太高，压到 48）
    static let btnH: CGFloat = 48
    /// 行高（列表项）
    static let rowH: CGFloat = 44
    /// 紧凑行高
    static let rowCompact: CGFloat = 38
}

// ============================================================
//  内容容器：限宽 + 居中
// ============================================================
struct ContentWidth<Content: View>: View {
    var maxWidth: CGFloat = G.maxContent
    var content: () -> Content
    init(maxWidth: CGFloat = G.maxContent, @ViewBuilder content: @escaping () -> Content) {
        self.maxWidth = maxWidth
        self.content = content
    }

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(spacing: 0) { content() }
                .frame(maxWidth: maxWidth)
            Spacer(minLength: 0)
        }
    }
}

// ============================================================
//  自适应栅格：窄屏 1 列，宽屏 N 列
// ============================================================
struct AdaptiveGrid<Item: Identifiable, Cell: View>: View {
    var items: [Item]
    /// 每列最小宽度（决定何时换列）
    var minCellWidth: CGFloat = 150
    /// 最多几列
    var maxColumns: Int = 4
    var spacing: CGFloat = G.gap
    @ViewBuilder var cell: (Item) -> Cell

    var body: some View {
        GeometryReader { geo in
            let cols = columns(for: geo.size.width)
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: cols),
                spacing: spacing
            ) {
                ForEach(items) { it in cell(it) }
            }
        }
        .frame(height: estimatedHeight())
    }

    private func columns(for width: CGFloat) -> Int {
        let n = Int((width + spacing) / (minCellWidth + spacing))
        return min(max(n, 1), maxColumns)
    }

    /// GeometryReader 不会自适应高度，按内容粗略估算
    private func estimatedHeight() -> CGFloat {
        // 简化：调用方一般给固定行数；这里返回 nil 高度的替代
        // 实际使用时优先用 LazyVGrid 直接布局（见 GridRow）
        return 0
    }
}

// ============================================================
//  固定列数的等宽网格（最常用，高度自适应）
// ============================================================
struct EqualGrid<Content: View>: View {
    var columns: Int
    var spacing: CGFloat = G.gap
    var content: () -> Content

    init(_ columns: Int, spacing: CGFloat = G.gap, @ViewBuilder content: @escaping () -> Content) {
        self.columns = columns
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: columns),
            spacing: spacing,
            content: content
        )
    }
}

// ============================================================
//  按内容定宽的控件（禁止 100% 拉满）
// ============================================================

/// 内容自适应按钮
struct ContentButton: View {
    var title: String
    var style: Style = .filled
    var size: Size = .regular
    var action: () -> Void

    enum Style { case filled, tinted, ghost }
    enum Size {
        case regular, compact
        var h: CGFloat { self == .regular ? G.btnH : 34 }
        var fontSize: CGFloat { self == .regular ? T.body : T.caption }
        var hPad: CGFloat { self == .regular ? 20 : 14 }
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.xy(size.fontSize, .semibold))
                .foregroundColor(fg)
                .padding(.horizontal, size.hPad)
                .frame(height: size.h)
                .background(bg)
                .clipShape(RoundedRectangle(cornerRadius: G.rControl, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: G.rControl, style: .continuous)
                        .stroke(borderColor, lineWidth: style == .ghost ? 1 : 0)
                )
        }
        .buttonStyle(PressableStyle())
    }

    private var fg: Color {
        switch style {
        case .filled: return A.paper
        case .tinted: return A.green
        case .ghost: return A.graphite
        }
    }
    private var bg: Color {
        switch style {
        case .filled: return A.blue
        case .tinted: return A.greenSoft
        case .ghost: return .clear
        }
    }
    private var borderColor: Color {
        style == .ghost ? A.border : .clear
    }
}

/// 内容自适应标签/胶囊
struct Chip: View {
    var text: String
    var fg: Color = A.graphite
    var bg: Color = A.cardAlt
    var border: Color = A.border

    var body: some View {
        Text(text)
            .font(.xy(10, .medium))
            .foregroundColor(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: G.rChip, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: G.rChip, style: .continuous)
                    .stroke(border, lineWidth: 0.5)
            )
            .fixedSize()
    }
}

/// 内容自适应输入框（不是满宽）
struct InlineField: View {
    var label: String
    @Binding var value: String
    var placeholder: String = ""
    var width: CGFloat = 120
    var mono: Bool = true
    var numeric: Bool = false
    var onEdited: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.xy(10, .medium))
                .foregroundColor(A.stone)
            TextField(placeholder, text: $value)
                .font(mono ? .system(size: 14, weight: .medium, design: .monospaced)
                           : .system(size: 14))
                .foregroundColor(A.ink)
                .keyboardType(numeric ? .numberPad : .default)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 10)
                .frame(width: width, height: 34)
                .background(A.cardAlt)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(A.border, lineWidth: 1)
                )
                .onChange(of: value) { _, _ in onEdited?() }
        }
    }
}

// ============================================================
//  紧凑卡片：靠间距分组，不堆边框
// ============================================================
struct CompactCard<Content: View>: View {
    var content: () -> Content
    init(@ViewBuilder content: @escaping () -> Content) { self.content = content }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(G.cardPad)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(A.card)
            .clipShape(RoundedRectangle(cornerRadius: G.rCard, style: .continuous))
    }
}

/// 无边框分组：只靠间距 + 一条极细线
struct PlainGroup<Content: View>: View {
    var title: String?
    var content: () -> Content
    init(_ title: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: G.gap) {
            if let title {
                Text(title)
                    .font(.xy(10, .semibold))
                    .foregroundColor(A.stone)
                    .padding(.leading, 2)
            }
            content()
        }
    }
}

/// 两列键值行（窄，不占满）
struct KVRow: View {
    var k: String
    var v: String
    var valueColor: Color = A.ink

    var body: some View {
        HStack(spacing: 8) {
            Text(k)
                .font(.xy(T.caption))
                .foregroundColor(A.stone)
            Spacer(minLength: 8)
            Text(v)
                .font(.xy(T.caption, .medium))
                .foregroundColor(valueColor)
                .lineLimit(1)
        }
        .frame(height: 30)
    }
}
