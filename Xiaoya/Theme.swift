import SwiftUI

// ============================================================
//  颜色令牌 —— 可切换主题
//
//  从 `static let` 改成 `static var`：调用点 A.paper 完全不变，
//  切换主题时批量赋值 + 发通知触发重绘。
// ============================================================

enum A {
    // 底面三层
    static var paper    = Color(hex: 0x0C0E11)
    static var card     = Color(hex: 0x15181D)
    static var cardAlt  = Color(hex: 0x1C2027)
    static var fill2    = Color(hex: 0x252A32)

    // 文字三层
    static var ink      = Color(hex: 0xF2F6FA)
    static var graphite = Color(hex: 0xB6C0C9)
    static var stone    = Color(hex: 0x8A96A0)

    // 结构
    static var rule       = Color(hex: 0x2C333D)
    static var ruleStrong = Color(hex: 0x3A424C)
    static var border     = Color(hex: 0x343C48)

    // 状态
    static var green      = Color(hex: 0x8CC4FF)
    static var greenSoft  = Color(hex: 0x10202F)
    static var orange     = Color(hex: 0xE8B36A)
    static var orangeSoft = Color(hex: 0x2A2116)
    static var red        = Color(hex: 0xFF6F63)
    static var redSoft    = Color(hex: 0x30181A)

    // 主行动
    static var blue      = Color(hex: 0xE8EFF7)
    static var blueSoft  = Color(hex: 0x1B2430)
    static var ghostBlue = Color(hex: 0x2A323D)

    // 科目色
    static var subject: [Color] = [
        Color(hex: 0x7FB2FF), Color(hex: 0x8CC4FF), Color(hex: 0xE8B36A),
        Color(hex: 0xB49CFF), Color(hex: 0x6FD6E8),
    ]

    /// 当前是否深色（影响状态栏样式）
    static var isDark = true

    // 兼容别名（指向同一组变量，切换时一起生效）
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

    /// 应用一套配色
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
//  字阶（与主题无关，保持不变）
// ============================================================
enum T {
    static let hero: CGFloat = 26
    static let h1: CGFloat = 24
    static let h2: CGFloat = 17
    static let body: CGFloat = 14.5
    static let label: CGFloat = 13
    static let caption: CGFloat = 11.5
    static let micro: CGFloat = 10

    static let display = hero
    static let largeTitle = hero
    static let title = h1
    static let headline = h2
    static let subhead = label

    static let displayLh: CGFloat = 34
    static let h1Lh: CGFloat = 32
    static let h2Lh: CGFloat = 24
    static let bodyLh: CGFloat = 21
    static let labelLh: CGFloat = 19
    static let captionLh: CGFloat = 17
    static let microLh: CGFloat = 15
}

// ============================================================
//  间距（与主题无关）
// ============================================================
enum S {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 32

    static let page: CGFloat = 20
    static let card: CGFloat = 16

    static let radius: CGFloat = 20
    static let radiusSm: CGFloat = 10
    static let radiusMd: CGFloat = 14
    static let radiusContainer: CGFloat = 20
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
//  背景：跟随主题
// ============================================================
struct HardBackdrop: ViewModifier {
    var intensity: Double = 0.75
    func body(content: Content) -> some View {
        content.background(
            ZStack {
                A.paper
                if A.isDark {
                    RadialGradient(
                        colors: [Color.white.opacity(0.055 * intensity), .clear],
                        center: UnitPoint(x: 0.42, y: -0.05),
                        startRadius: 20,
                        endRadius: 420
                    )
                    LinearGradient(
                        colors: [.clear, Color.white.opacity(0.028 * intensity), .clear],
                        startPoint: .topLeading, endPoint: .bottomTrailing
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

    func xyCard(_ radius: CGFloat = S.radius) -> some View {
        self
            .background(A.card)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(A.border, lineWidth: 1)
            )
    }
}

enum Motion {
    static let state = Animation.easeOut(duration: 0.2)
    static let press = Animation.easeOut(duration: 0.11)
    static let layout = Animation.spring(response: 0.32, dampingFraction: 0.80)
}

extension View {
    func hit44() -> some View {
        self.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
    }
}
