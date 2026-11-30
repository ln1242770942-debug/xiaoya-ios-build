import SwiftUI

// ============================================================
//  颜色令牌 —— 四套可切换主题（黑银 / 月白 / 墨绿 / 暖砂）
// ============================================================

enum A {
    // 底面层次
    static var paper    = Color(hex: 0x090B0E)
    static var card     = Color(hex: 0x13161C)
    static var cardAlt  = Color(hex: 0x1B1F27)
    static var fill2    = Color(hex: 0x252B36)

    // 文字层次
    static var ink      = Color(hex: 0xF4F7FA)
    static var graphite = Color(hex: 0xAEB8C4)
    static var stone    = Color(hex: 0x7E8A98)

    // 分隔与描边
    static var rule       = Color(hex: 0x222832)
    static var ruleStrong = Color(hex: 0x323A46)
    static var border     = Color(hex: 0x272E3A)

    // 语义状态
    static var green      = Color(hex: 0x6BB5FF)
    static var greenSoft  = Color(hex: 0x102033)
    static var orange     = Color(hex: 0xEDB567)
    static var orangeSoft = Color(hex: 0x2A2014)
    static var red        = Color(hex: 0xFF6B63)
    static var redSoft    = Color(hex: 0x2E1618)

    // 主行动
    static var blue      = Color(hex: 0xF0F4F8)
    static var blueSoft  = Color(hex: 0x192330)
    static var ghostBlue = Color(hex: 0x28303D)

    // 科目色
    static var subject: [Color] = [
        Color(hex: 0x6BB5FF), Color(hex: 0x5FD3A0), Color(hex: 0xEDB567),
        Color(hex: 0xB49CFF), Color(hex: 0x67D4E6),
    ]

    /// 当前是否深色（影响状态栏与细线对比度）
    static var isDark = true

    // 兼容别名
    static var bg: Color { paper }
    static var surface: Color { card }
    static var surface2: Color { cardAlt }
    static var sep: Color { rule }
    static var text: Color { ink }
    static var text2: Color { graphite }
    static var text3: Color { stone }
    static var primary: Color { green }
    static var primaryDim: Color { greenSoft }
    static var accent: Color { blue }
    static var ok: Color { green }
    static var okDim: Color { greenSoft }
    static var warn: Color { orange }
    static var warnDim: Color { orangeSoft }
    static var danger: Color { red }
    static var dangerDim: Color { redSoft }

    static func apply(_ p: Palette) {
        paper = p.paper
        card = p.card
        cardAlt = p.cardAlt
        fill2 = p.fill2
        ink = p.ink
        graphite = p.graphite
        stone = p.stone
        rule = p.rule
        ruleStrong = p.ruleStrong
        border = p.border
        green = p.green
        greenSoft = p.greenSoft
        orange = p.orange
        orangeSoft = p.orangeSoft
        red = p.red
        redSoft = p.redSoft
        blue = p.blue
        blueSoft = p.blueSoft
        ghostBlue = p.ghostBlue
        subject = p.subject
        isDark = p.isDark
    }
}

// ============================================================
//  字阶 —— iOS 原生比例（最低 11.5pt，杜绝蚂蚁字）
// ============================================================
enum T {
    static let hero: CGFloat = 30
    static let h1: CGFloat = 28
    static let h2: CGFloat = 17
    static let body: CGFloat = 15
    static let label: CGFloat = 13.5
    static let caption: CGFloat = 12
    static let micro: CGFloat = 11.5

    static let display = hero
    static let largeTitle = hero
    static let title = h1
    static let headline = h2
    static let subhead = label

    static let displayLh: CGFloat = 36
    static let h1Lh: CGFloat = 34
    static let h2Lh: CGFloat = 24
    static let bodyLh: CGFloat = 22
    static let labelLh: CGFloat = 19
    static let captionLh: CGFloat = 17
    static let microLh: CGFloat = 16
}

// ============================================================
//  间距与圆角 —— 4pt 基准 + 3 级圆角体系（16 / 12 / 10）
// ============================================================
enum S {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32

    static let page: CGFloat = 16
    static let card: CGFloat = 16

    static let radius: CGFloat = 16
    static let radiusSm: CGFloat = 10
    static let radiusMd: CGFloat = 12
    static let radiusContainer: CGFloat = 16
    static let radiusControl: CGFloat = 10
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

extension Font {
    static func xy(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
    static func xyMono(_ size: CGFloat = T.caption, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
    static func xyRounded(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

// ============================================================
//  背景与卡片质感
// ============================================================
struct HardBackdrop: ViewModifier {
    var intensity: Double = 0.75
    func body(content: Content) -> some View {
        content.background(
            ZStack {
                A.paper
                if A.isDark {
                    RadialGradient(
                        colors: [A.green.opacity(0.05 * intensity), .clear],
                        center: UnitPoint(x: 0.5, y: -0.08),
                        startRadius: 10,
                        endRadius: 360
                    )
                }
            }
            .ignoresSafeArea()
        )
    }
}

extension View {
    func hardBackdrop(_ intensity: Double = 0.75) -> some View {
        modifier(HardBackdrop(intensity: intensity))
    }

    /// 统一原生分组卡片：深色用 0.5pt 极细描边，浅色用柔影 + 轻描边
    func xyCard(_ radius: CGFloat = S.radius) -> some View {
        self
            .background(A.card)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(A.isDark ? A.border : A.border.opacity(0.65), lineWidth: 0.6)
            )
            .shadow(color: A.isDark ? .clear : Color.black.opacity(0.035),
                    radius: 8, x: 0, y: 2)
    }
}

enum Motion {
    static let state = Animation.easeOut(duration: 0.2)
    static let press = Animation.easeOut(duration: 0.11)
    static let layout = Animation.spring(response: 0.30, dampingFraction: 0.84)
}

extension View {
    func hit44() -> some View {
        self.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
    }
}
