import SwiftUI

// ============================================================
//  基础控件 —— 以 Android APK 为基准
// ============================================================

/// 容器面板：20 圆角 + 1dp 描边
struct Panel<Content: View>: View {
    var content: () -> Content
    init(@ViewBuilder content: @escaping () -> Content) { self.content = content }

    var body: some View {
        VStack(spacing: 0) { content() }
            .frame(maxWidth: .infinity)
            .xyCard()
    }
}

/// 分段面板：APK 里"授权状态""检查间隔"那种带标题的区块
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
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: S.s) {
                // APK：标题左侧一根 3×14 的彩色竖条
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(accent)
                    .frame(width: 3, height: 14)
                Text(title)
                    .font(.xy(T.body, .semibold))
                    .foregroundColor(A.ink)
                Spacer()
                if let trailing { trailing }
            }
            .padding(.horizontal, S.card)
            .padding(.top, S.card)
            .padding(.bottom, S.m)

            content()
                .padding(.horizontal, S.card)
                .padding(.bottom, S.card)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .xyCard()
    }
}

struct Sep: View {
    var startInset: CGFloat = 0
    var body: some View {
        Rectangle()
            .fill(A.rule)
            .frame(height: 1)
            .padding(.leading, startInset)
    }
}

// ============================================================
//  主按钮 —— APK：56 高、22 圆角、亮银白底、深色字
// ============================================================
struct PrimaryButton: View {
    var text: String
    var loading: Bool = false
    var enabled: Bool = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: S.s) {
                if loading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: A.paper))
                        .scaleEffect(0.75)
                }
                Text(text)
                    .font(.xy(15, .semibold))
                    .foregroundColor(enabled && !loading ? A.paper : A.stone)
            }
            .frame(maxWidth: .infinity)
            .frame(height: G.btnH)
            .background(enabled && !loading ? A.blue : A.ruleStrong)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled || loading)
    }
}

struct GhostButton: View {
    var text: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.xy(13.5, .medium))
                .foregroundColor(A.graphite)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(A.cardAlt)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(A.border, lineWidth: 1)
                )
        }
        .buttonStyle(PressableStyle())
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1.0)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

struct IconButton: View {
    var systemName: String
    var tint: Color = A.graphite
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(tint)
                .hit44()
        }
        .buttonStyle(PressableStyle())
    }
}

// ============================================================
//  表单行 —— APK：标签 11.5 灰 + 值 16 白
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
                    .font(.xy(11.5, .semibold))
                    .foregroundColor(A.stone)
                Group {
                    if password {
                        SecureField(placeholder, text: $value)
                    } else {
                        TextField(placeholder, text: $value)
                    }
                }
                .font(mono ? .system(size: 15, weight: .medium, design: .monospaced)
                           : .system(size: 16))
                .foregroundColor(A.ink)
                .keyboardType(numeric ? .numberPad : .default)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(readOnly)
                .frame(minHeight: 24)
                .onChange(of: value) { _, _ in onEdited?() }
            }
            .padding(.horizontal, S.card)
            .padding(.vertical, S.m)
            .frame(minHeight: 44)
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
        HStack(spacing: 7) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text)
                .font(.xy(T.body, .semibold))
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
            .font(.xy(11, .medium))
            .foregroundColor(fg)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(bg)
            .clipShape(Capsule())
    }
}

// ============================================================
//  状态格 —— APK 核心组件：每格独立彩边 + 右上角圆点
//  （我上一版把它压成"扁"的纯文字，这里恢复）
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
            case .ok: return A.green.opacity(0.45)
            case .warn: return A.orange.opacity(0.45)
            case .danger: return A.red.opacity(0.45)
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
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label)
                    .font(.xy(11, .medium))
                    .foregroundColor(A.stone)
                Spacer(minLength: 0)
                Circle()
                    .fill(tone.color)
                    .frame(width: 7, height: 7)
            }
            Text(value)
                .font(.xy(16, .semibold))
                .foregroundColor(tone.color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, 4)
            Spacer(minLength: 0)
            Text(hint)
                .font(.xy(10))
                .foregroundColor(A.stone)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .topLeading)
        .background(tone.bg)
        .clipShape(RoundedRectangle(cornerRadius: S.radiusMd, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: S.radiusMd, style: .continuous)
                .stroke(tone.borderColor, lineWidth: 1)
        )
    }
}

/// 状态卡：真在跑时描边呼吸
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
                    .stroke(active ? A.green.opacity(pulse ? 0.55 : 0.22) : A.border,
                            lineWidth: 1)
            )
            .onAppear { startPulse() }
            .onChange(of: active) { _, _ in startPulse() }
    }

    private func startPulse() {
        guard active, !reduceMotion else { pulse = false; return }
        withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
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
            Text(text)
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundColor(A.ink)
            Spacer(minLength: 0)
            Button(action: onDelete) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(A.stone)
                    .frame(width: 28, height: 28)
                    .background(A.fill2)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, S.card)
        .padding(.trailing, S.m)
        .frame(height: 40)
    }
}

/// 页头：APK 只有大标题（24pt），没有 eyebrow
struct PageHeader: View {
    var eyebrow: String = ""      // 参数保留兼容，不渲染
    var title: String
    var badge: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.xy(T.h1, .bold))
                .foregroundColor(A.ink)
            Spacer()
            if let badge {
                Pill(text: badge, fg: A.graphite, bg: A.cardAlt)
            }
        }
        .padding(.top, S.m)
    }
}

// ============================================================
//  分段选择器 —— APK 设置页「3s 5s 10s 30s」那种
// ============================================================
struct SegmentedBar<T: Hashable>: View {
    var items: [(value: T, label: String)]
    @Binding var selection: T

    var body: some View {
        HStack(spacing: S.s) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                let on = item.value == selection
                Button {
                    Haptic.tap()
                    withAnimation(Motion.state) { selection = item.value }
                } label: {
                    Text(item.label)
                        .font(.xy(14, .medium))
                        .foregroundColor(on ? A.paper : A.graphite)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(on ? A.green : A.cardAlt)
                        .clipShape(RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous))
                }
                .buttonStyle(PressableStyle())
            }
        }
    }
}

// ============================================================
//  大数字展示 —— APK 设置页「27 天」
// ============================================================
struct BigMetric: View {
    var value: String
    var unit: String
    var color: Color = A.green
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value)
                .font(.system(size: 40, weight: .semibold, design: .rounded))
                .foregroundColor(color)
            Text(unit)
                .font(.xy(T.body, .medium))
                .foregroundColor(A.graphite)
        }
    }
}
