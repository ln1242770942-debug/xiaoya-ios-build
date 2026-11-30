import SwiftUI

// ============================================================
//  GRID —— 布局栅格与统一度量
// ============================================================

enum G {
    static let maxContent: CGFloat = 680
    static let maxProse: CGFloat = 600

    static let gap: CGFloat = 10
    static let page: CGFloat = 16
    static let cardPad: CGFloat = 16
    static let sectionGap: CGFloat = 20

    static let rCard: CGFloat = 16
    static let rControl: CGFloat = 10
    static let rChip: CGFloat = 8

    static let btnH: CGFloat = 48
    static let rowH: CGFloat = 46
    static let rowCompact: CGFloat = 40
}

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

/// 统一内容按钮（默认 44pt+ 舒适触控）
struct ContentButton: View {
    var title: String
    var style: Style = .filled
    var size: Size = .regular
    var action: () -> Void

    enum Style { case filled, tinted, ghost }
    enum Size {
        case regular, compact
        var h: CGFloat { self == .regular ? 46 : 36 }
        var fontSize: CGFloat { self == .regular ? T.body : T.label }
        var hPad: CGFloat { self == .regular ? 20 : 14 }
        var radius: CGFloat { self == .regular ? 12 : 10 }
    }

    var body: some View {
        Button {
            Haptic.tap()
            action()
        } label: {
            Text(title)
                .font(.xy(size.fontSize, .semibold))
                .foregroundColor(fg)
                .padding(.horizontal, size.hPad)
                .frame(height: size.h)
                .background(bg)
                .clipShape(RoundedRectangle(cornerRadius: size.radius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: size.radius, style: .continuous)
                        .stroke(borderColor, lineWidth: style == .ghost ? 0.8 : 0)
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
        case .ghost: return A.cardAlt
        }
    }
    private var borderColor: Color {
        style == .ghost ? A.border : .clear
    }
}

struct Chip: View {
    var text: String
    var fg: Color = A.graphite
    var bg: Color = A.cardAlt
    var border: Color = A.border

    var body: some View {
        Text(text)
            .font(.xy(T.micro, .medium))
            .foregroundColor(fg)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: G.rChip, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: G.rChip, style: .continuous)
                    .stroke(border, lineWidth: 0.5)
            )
            .fixedSize()
    }
}

struct InlineField: View {
    var label: String
    @Binding var value: String
    var placeholder: String = ""
    var width: CGFloat = 120
    var mono: Bool = true
    var numeric: Bool = false
    var onEdited: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.xy(T.micro, .medium))
                .foregroundColor(A.stone)
            TextField(placeholder, text: $value)
                .font(mono ? .system(size: 14, weight: .medium, design: .monospaced)
                           : .system(size: 14))
                .foregroundColor(A.ink)
                .keyboardType(numeric ? .numberPad : .default)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 10)
                .frame(width: width, height: 38)
                .background(A.cardAlt)
                .clipShape(RoundedRectangle(cornerRadius: G.rControl, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: G.rControl, style: .continuous)
                        .stroke(A.border, lineWidth: 0.6)
                )
                .onChange(of: value) { _, _ in onEdited?() }
        }
    }
}

struct CompactCard<Content: View>: View {
    var content: () -> Content
    init(@ViewBuilder content: @escaping () -> Content) { self.content = content }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(G.cardPad)
            .frame(maxWidth: .infinity, alignment: .leading)
            .xyCard()
    }
}

struct PlainGroup<Content: View>: View {
    var title: String?
    var content: () -> Content
    init(_ title: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: S.s) {
            if let title {
                Text(title)
                    .font(.xy(T.label, .medium))
                    .foregroundColor(A.stone)
                    .padding(.horizontal, 4)
            }
            content()
        }
    }
}

struct KVRow: View {
    var k: String
    var v: String
    var valueColor: Color = A.ink

    var body: some View {
        HStack(spacing: 8) {
            Text(k)
                .font(.xy(T.label))
                .foregroundColor(A.stone)
            Spacer(minLength: 8)
            Text(v)
                .font(.xy(T.label, .medium))
                .foregroundColor(valueColor)
                .lineLimit(1)
        }
        .frame(minHeight: 36)
    }
}
