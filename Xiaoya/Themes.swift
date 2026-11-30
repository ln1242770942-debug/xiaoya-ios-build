import SwiftUI

// ============================================================
//  主题系统
//
//  做法：枚举 A 的每个颜色从 `static let` 改成 `static var`，
//  切换主题时批量赋值，再发一次通知让 SwiftUI 重绘。
//  好处：不用改 300 处引用点（A.paper 照写），改动最小。
// ============================================================

/// 一套完整配色
struct Palette {
    var id: String
    var name: String
    /// 预览用（主题选择器里画个小色块）
    var preview: [Color]

    // 底面三层
    var paper: Color
    var card: Color
    var cardAlt: Color
    var fill2: Color

    // 文字三层
    var ink: Color
    var graphite: Color
    var stone: Color

    // 结构
    var rule: Color
    var ruleStrong: Color
    var border: Color

    // 状态
    var green: Color
    var greenSoft: Color
    var orange: Color
    var orangeSoft: Color
    var red: Color
    var redSoft: Color

    // 主行动
    var blue: Color
    var blueSoft: Color
    var ghostBlue: Color

    // 科目色
    var subject: [Color]
    var isDark: Bool
}

enum Themes {

    // ---------- 1. 黑银硬核（原版，默认）----------
    static let monolith = Palette(
        id: "monolith", name: "黑银",
        preview: [Color(hex: 0x0C0E11), Color(hex: 0x15181D), Color(hex: 0x8CC4FF)],
        paper: Color(hex: 0x0C0E11),
        card: Color(hex: 0x15181D),
        cardAlt: Color(hex: 0x1C2027),
        fill2: Color(hex: 0x252A32),
        ink: Color(hex: 0xF2F6FA),
        graphite: Color(hex: 0xB6C0C9),
        stone: Color(hex: 0x8A96A0),
        rule: Color(hex: 0x2C333D),
        ruleStrong: Color(hex: 0x3A424C),
        border: Color(hex: 0x343C48),
        green: Color(hex: 0x8CC4FF),
        greenSoft: Color(hex: 0x10202F),
        orange: Color(hex: 0xE8B36A),
        orangeSoft: Color(hex: 0x2A2116),
        red: Color(hex: 0xFF6F63),
        redSoft: Color(hex: 0x30181A),
        blue: Color(hex: 0xE8EFF7),
        blueSoft: Color(hex: 0x1B2430),
        ghostBlue: Color(hex: 0x2A323D),
        subject: [
            Color(hex: 0x7FB2FF), Color(hex: 0x8CC4FF), Color(hex: 0xE8B36A),
            Color(hex: 0xB49CFF), Color(hex: 0x6FD6E8),
        ],
        isDark: true
    )

    // ---------- 2. 月白（浅色）----------
    static let moonlight = Palette(
        id: "moonlight", name: "月白",
        preview: [Color(hex: 0xF7F8FA), Color(hex: 0xFFFFFF), Color(hex: 0x2E6FD9)],
        paper: Color(hex: 0xF4F6F9),
        card: Color(hex: 0xFFFFFF),
        cardAlt: Color(hex: 0xEDF1F6),
        fill2: Color(hex: 0xE2E8F0),
        ink: Color(hex: 0x11151B),
        graphite: Color(hex: 0x46525F),
        stone: Color(hex: 0x6B7885),
        rule: Color(hex: 0xE3E8EF),
        ruleStrong: Color(hex: 0xCFD7E0),
        border: Color(hex: 0xD8DFE7),
        green: Color(hex: 0x2E6FD9),
        greenSoft: Color(hex: 0xE8F0FE),
        orange: Color(hex: 0xB26A16),
        orangeSoft: Color(hex: 0xFDF3E4),
        red: Color(hex: 0xC93B2E),
        redSoft: Color(hex: 0xFDECEA),
        blue: Color(hex: 0x1B2430),
        blueSoft: Color(hex: 0xE8F0FE),
        ghostBlue: Color(hex: 0xD8DFE7),
        subject: [
            Color(hex: 0x2E6FD9), Color(hex: 0x0E8FA8), Color(hex: 0xB26A16),
            Color(hex: 0x6B4FD8), Color(hex: 0x0E8A6B),
        ],
        isDark: false
    )

    // ---------- 3. 墨绿（夜间护眼）----------
    static let forest = Palette(
        id: "forest", name: "墨绿",
        preview: [Color(hex: 0x0D1411), Color(hex: 0x151E19), Color(hex: 0x5FD3A0)],
        paper: Color(hex: 0x0D1411),
        card: Color(hex: 0x151E19),
        cardAlt: Color(hex: 0x1B2620),
        fill2: Color(hex: 0x233028),
        ink: Color(hex: 0xEAF4EE),
        graphite: Color(hex: 0xAFC2B6),
        stone: Color(hex: 0x84988B),
        rule: Color(hex: 0x26332B),
        ruleStrong: Color(hex: 0x34443A),
        border: Color(hex: 0x2E3D34),
        green: Color(hex: 0x5FD3A0),
        greenSoft: Color(hex: 0x11241C),
        orange: Color(hex: 0xD9A961),
        orangeSoft: Color(hex: 0x2A2115),
        red: Color(hex: 0xF07564),
        redSoft: Color(hex: 0x2E1714),
        blue: Color(hex: 0xE6F2EA),
        blueSoft: Color(hex: 0x152A21),
        ghostBlue: Color(hex: 0x2A3A31),
        subject: [
            Color(hex: 0x5FD3A0), Color(hex: 0x7FD8D0), Color(hex: 0xD9A961),
            Color(hex: 0xA79BE8), Color(hex: 0x8FD0A8),
        ],
        isDark: true
    )

    // ---------- 4. 暖砂（米黄纸感）----------
    static let sand = Palette(
        id: "sand", name: "暖砂",
        preview: [Color(hex: 0xF6F1E8), Color(hex: 0xFFFCF6), Color(hex: 0xA86B2E)],
        paper: Color(hex: 0xF6F1E8),
        card: Color(hex: 0xFFFCF6),
        cardAlt: Color(hex: 0xF0E9DC),
        fill2: Color(hex: 0xE6DCCB),
        ink: Color(hex: 0x1E1A14),
        graphite: Color(hex: 0x5A4F41),
        stone: Color(hex: 0x8A7B68),
        rule: Color(hex: 0xE8DFD0),
        ruleStrong: Color(hex: 0xD5C8B4),
        border: Color(hex: 0xDDD2C0),
        green: Color(hex: 0xA86B2E),
        greenSoft: Color(hex: 0xF7EDE0),
        orange: Color(hex: 0x9A6A1E),
        orangeSoft: Color(hex: 0xFAF0DD),
        red: Color(hex: 0xB8432F),
        redSoft: Color(hex: 0xFAE9E5),
        blue: Color(hex: 0x221C15),
        blueSoft: Color(hex: 0xF7EDE0),
        ghostBlue: Color(hex: 0xDDD2C0),
        subject: [
            Color(hex: 0xA86B2E), Color(hex: 0x4E7A4A), Color(hex: 0x9A6A1E),
            Color(hex: 0x7A5AA8), Color(hex: 0x2E7A8A),
        ],
        isDark: false
    )

    static let all: [Palette] = [monolith, moonlight, forest, sand]

    static func byId(_ id: String) -> Palette {
        all.first { $0.id == id } ?? monolith
    }
}
