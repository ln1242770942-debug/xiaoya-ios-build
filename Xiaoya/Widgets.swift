import SwiftUI

// ============================================================
//  基础控件 —— 原生 iOS 分组风格
// ============================================================

/// 分组容器卡片
struct Panel<Content: View>: View {
    var content: () -> Content
    init(@ViewBuilder content: @escaping () -> Content) { self.content = content }

    var body: some View {
        VStack(spacing: 0) { content() }
            .frame(maxWidth: .infinity)
            .xyCard()
    }
}

/// iOS 原生外置标题分组：标题居于卡片上方，去掉装饰性竖条
struct SectionPanel<Content: View>: View {
    var title: String
    var accent: Color = A.green
    var trailing: AnyView? = nil
    var content: () -> Content

    init(_ title: String, accent: Color = A.green,
         trailing: AnyView? = nil,
         @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.accent = accent
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: S.s) {
            HStack(alignment: .center, spacing: S.s) {
                Text(title)
                    .font(.xy(T.label, .medium))
                    .foregroundColor(A.stone)
                Spacer()
                if let trailing { trailing }
            }
            .padding(.horizontal, 4)

            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .padding(S.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .xyCard()
        }
    }
}

/// 极细分隔线
struct Sep: View {
    var startInset: CGFloat = 0
    var body: some View {
        Rectangle()
            .fill(A.rule)
            .frame(height: 0.5)
            .padding(.leading, startInset)
    }
}

// ============================================================
//  主按钮
// ============================================================
struct PrimaryButton: View {
    var text: String
    var loading: Bool = false
    var enabled: Bool = true
    var action: () -> Void

    var body: some View {
        Button {
            Haptic.impact()
            action()
        } label: {
            HStack(spacing: S.s) {
                if loading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: A.paper))
                        .scaleEffect(0.8)
                }
                Text(text)
                    .font(.xy(T.body, .semibold))
                    .foregroundColor(enabled && !loading ? A.paper : A.stone)
            }
            .frame(maxWidth: .infinity)
            .frame(height: G.btnH)
            .background(enabled && !loading ? A.blue : A.cardAlt)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled || loading)
    }
}

struct GhostButton: View {
    var text: String
    var action: () -> Void
    var body: some View {
        Button {
            Haptic.tap()
            action()
        } label: {
            Text(text)
                .font(.xy(T.label, .medium))
                .foregroundColor(A.graphite)
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(A.cardAlt)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(A.border, lineWidth: 0.6)
                )
        }
        .buttonStyle(PressableStyle())
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

struct IconButton: View {
    var systemName: String
    var tint: Color = A.graphite
    var action: () -> Void
    var body: some View {
        Button {
            Haptic.tap()
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(tint)
                .hit44()
        }
        .buttonStyle(PressableStyle())
    }
}

// ============================================================
//  表单行
// ============================================================
struct FieldRow: View {
    var label: String
    @Binding var value: String
    var placeholder: String = ""
    var password: Bool = false
    var numeric: Bool = false
    var mono: Bool = false
    var showSep: Bool = false
    var readOnly: Bool = false
    var onEdited: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Text(label)
                    .font(.xy(T.caption, .medium))
                    .foregroundColor(A.stone)
                Group {
                    if password {
                        SecureField(placeholder, text: $value)
                    } else {
                        TextField(placeholder, text: $value)
                    }
                }
                .font(mono ? .system(size: 15, weight: .medium, design: .monospaced)
                           : .system(size: 15.5))
                .foregroundColor(A.ink)
                .keyboardType(numeric ? .numberPad : .default)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(readOnly)
                .frame(minHeight: 26)
                .onChange(of: value) { _, _ in onEdited?() }
            }
            .padding(.horizontal, S.card)
            .padding(.vertical, 11)
            .frame(minHeight: 48)
            if showSep { Sep(startInset: S.card) }
        }
    }
}

struct ASwitch: View {
    @Binding var checked: Bool
    var onChange: (Bool) -> Void = { _ in }
    var body: some View {
        Toggle("", isOn: Binding(
            get: { checked },
            set: { v in checked = v; onChange(v) }
        ))
        .labelsHidden()
        .tint(A.green)
        .frame(minWidth: 44, minHeight: 44)
    }
}

struct StatusDot: View {
    var color: Color
    var text: String
    var textColor: Color = A.ink
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text)
                .font(.xy(T.h2, .semibold))
                .foregroundColor(textColor)
        }
    }
}

struct Pill: View {
    var text: String
    var fg: Color
    var bg: Color
    var body: some View {
        Text(text)
            .font(.xy(T.caption, .semibold))
            .foregroundColor(fg)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(bg)
            .clipShape(Capsule())
    }
}

// ============================================================
//  紧凑指标格（保留类型名以兼容外部调用）
// ============================================================
struct StatusCell: View {
    var label: String
    var value: String
    var hint: String
    var tone: Tone

    enum Tone {
        case ok, warn, danger, idle
        var color: Color {
            switch self {
            case .ok: return A.green
            case .warn: return A.orange
            case .danger: return A.red
            case .idle: return A.stone
            }
        }
        var borderColor: Color {
            switch self {
            case .ok: return A.green.opacity(0.35)
            case .warn: return A.orange.opacity(0.35)
            case .danger: return A.red.opacity(0.35)
            case .idle: return A.border
            }
        }
        var bg: Color {
            switch self {
            case .ok: return A.greenSoft
            case .warn: return A.orangeSoft
            case .danger: return A.redSoft
            case .idle: return A.cardAlt
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Circle()
                    .fill(tone.color)
                    .frame(width: 6, height: 6)
                Text(label)
                    .font(.xy(T.caption, .medium))
                    .foregroundColor(A.stone)
                Spacer(minLength: 0)
            }
            Text(value)
                .font(.xy(15, .semibold))
                .monospacedDigit()
                .foregroundColor(tone == .idle ? A.ink : tone.color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(A.cardAlt)
        .clipShape(RoundedRectangle(cornerRadius: S.radiusMd, style: .continuous))
    }
}

/// 焦点面板：监控运行中时带克制的呼吸描边
struct HighlightPanel<Content: View>: View {
    var active: Bool
    var content: () -> Content
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(active: Bool, @ViewBuilder content: @escaping () -> Content) {
        self.active = active
        self.content = content
    }

    var body: some View {
        VStack(spacing: 0) { content() }
            .frame(maxWidth: .infinity)
            .background(A.card)
            .clipShape(RoundedRectangle(cornerRadius: S.radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: S.radius, style: .continuous)
                    .stroke(active ? A.green.opacity(pulse ? 0.55 : 0.25)
                                   : (A.isDark ? A.border : A.border.opacity(0.65)),
                            lineWidth: active ? 1 : 0.6)
            )
            .shadow(color: A.isDark ? .clear : Color.black.opacity(0.04),
                    radius: 10, x: 0, y: 3)
            .onAppear { startPulse() }
            .onChange(of: active) { _, _ in startPulse() }
    }

    private func startPulse() {
        guard active, !reduceMotion else { pulse = false; return }
        withAnimation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true)) {
            pulse = true
        }
    }
}

/// 时段行
struct WatchRow: View {
    var text: String
    var onDelete: () -> Void
    var body: some View {
        HStack(spacing: S.m) {
            Image(systemName: "clock")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(A.green)
            Text(text)
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .foregroundColor(A.ink)
            Spacer(minLength: 0)
            Button {
                Haptic.tap()
                onDelete()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(A.stone)
                    .frame(width: 32, height: 32)
                    .background(A.fill2)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .frame(height: 44)
    }
}

/// 顶部大标题栏（原生 iOS 大标题，无眉标）
struct PageHeader: View {
    var eyebrow: String = ""
    var title: String
    var badge: String? = nil
    var body: some View {
        HStack(alignment: .center) {
            Text(title)
                .font(.xy(T.h1, .bold))
                .foregroundColor(A.ink)
                .tracking(-0.4)
            Spacer()
            if let badge {
                Pill(text: badge, fg: A.graphite, bg: A.cardAlt)
            }
        }
        .padding(.top, S.s)
    }
}

// ============================================================
//  原生风格分段条
// ============================================================
struct SegmentedBar<T: Hashable>: View {
    var items: [(value: T, label: String)]
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(items.enumerated()), id: \.offset) { entry in
                segment(entry.element)
            }
        }
        .padding(3)
        .background(A.cardAlt)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    /// 单独拆出来，避免 SwiftUI 在 Release(-O) 下对整段 body 做类型检查超时。
    private func segment(_ item: (value: T, label: String)) -> some View {
        let on = item.value == selection
        let bg: Color = on ? (A.isDark ? A.fill2 : A.card) : Color.clear
        let shadow: Color = (on && !A.isDark) ? Color.black.opacity(0.08) : Color.clear
        return Button {
            Haptic.tap()
            withAnimation(Motion.layout) { selection = item.value }
        } label: {
            Text(item.label)
                .font(.xy(T.label, on ? .semibold : .medium))
                .monospacedDigit()
                .foregroundColor(on ? A.ink : A.stone)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background(bg)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .shadow(color: shadow, radius: 3, x: 0, y: 1)
        }
        .buttonStyle(.plain)
    }
}

struct BigMetric: View {
    var value: String
    var unit: String
    var color: Color = A.green
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value)
                .font(.system(size: 36, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(color)
            Text(unit)
                .font(.xy(T.body, .medium))
                .foregroundColor(A.graphite)
        }
    }
}
