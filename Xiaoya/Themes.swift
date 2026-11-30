import SwiftUI

// ============================================================
//  四套精调主题：黑银 / 月白 / 墨绿 / 暖砂
// ============================================================

struct Palette {
    var id: String
    var name: String
    var preview: [Color]

    // 底面层次
    var paper: Color
    var card: Color
    var cardAlt: Color
    var fill2: Color

    // 文字层次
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

    // ---------- 1. 黑银（深色默认）----------
    static let monolith = Palette(
        id: "monolith", name: "黑银",
        preview: [Color(hex: 0x090B0E), Color(hex: 0x13161C), Color(hex: 0x6BB5FF)],
        paper: Color(hex: 0x090B0E),
        card: Color(hex: 0x13161C),
        cardAlt: Color(hex: 0x1B1F27),
        fill2: Color(hex: 0x252B36),
        ink: Color(hex: 0xF4F7FA),
        graphite: Color(hex: 0xAEB8C4),
        stone: Color(hex: 0x7E8A98),
        rule: Color(hex: 0x222832),
        ruleStrong: Color(hex: 0x323A46),
        border: Color(hex: 0x272E3A),
        green: Color(hex: 0x6BB5FF),
        greenSoft: Color(hex: 0x102033),
        orange: Color(hex: 0xEDB567),
        orangeSoft: Color(hex: 0x2A2014),
        red: Color(hex: 0xFF6B63),
        redSoft: Color(hex: 0x2E1618),
        blue: Color(hex: 0xF0F4F8),
        blueSoft: Color(hex: 0x192330),
        ghostBlue: Color(hex: 0x28303D),
        subject: [
            Color(hex: 0x6BB5FF), Color(hex: 0x5FD3A0), Color(hex: 0xEDB567),
            Color(hex: 0xB49CFF), Color(hex: 0x67D4E6),
        ],
        isDark: true
    )

    // ---------- 2. 月白（浅色原生）----------
    static let moonlight = Palette(
        id: "moonlight", name: "月白",
        preview: [Color(hex: 0xF2F3F7), Color(hex: 0xFFFFFF), Color(hex: 0x2563EB)],
        paper: Color(hex: 0xF2F3F7),
        card: Color(hex: 0xFFFFFF),
        cardAlt: Color(hex: 0xECEFF4),
        fill2: Color(hex: 0xDFE4ED),
        ink: Color(hex: 0x11151C),
        graphite: Color(hex: 0x4A5564),
        stone: Color(hex: 0x6E7A89),
        rule: Color(hex: 0xE6EAF0),
        ruleStrong: Color(hex: 0xD0D7E2),
        border: Color(hex: 0xDFE4EC),
        green: Color(hex: 0x2563EB),
        greenSoft: Color(hex: 0xEBF2FF),
        orange: Color(hex: 0xB86510),
        orangeSoft: Color(hex: 0xFEF3E2),
        red: Color(hex: 0xD1342B),
        redSoft: Color(hex: 0xFDECEB),
        blue: Color(hex: 0x141A24),
        blueSoft: Color(hex: 0xEBF2FF),
        ghostBlue: Color(hex: 0xD7DFE9),
        subject: [
            Color(hex: 0x2563EB), Color(hex: 0x0D8A6B), Color(hex: 0xC26B12),
            Color(hex: 0x6D4CD9), Color(hex: 0x0E87A3),
        ],
        isDark: false
    )

    // ---------- 3. 墨绿（夜间护眼）----------
    static let forest = Palette(
        id: "forest", name: "墨绿",
        preview: [Color(hex: 0x0B120F), Color(hex: 0x131D18), Color(hex: 0x52D19C)],
        paper: Color(hex: 0x0B120F),
        card: Color(hex: 0x131D18),
        cardAlt: Color(hex: 0x1A2721),
        fill2: Color(hex: 0x23332B),
        ink: Color(hex: 0xECF5F0),
        graphite: Color(hex: 0xA9BEB1),
        stone: Color(hex: 0x7D9386),
        rule: Color(hex: 0x223028),
        ruleStrong: Color(hex: 0x314339),
        border: Color(hex: 0x28382F),
        green: Color(hex: 0x52D19C),
        greenSoft: Color(hex: 0x10251C),
        orange: Color(hex: 0xE0AE60),
        orangeSoft: Color(hex: 0x2A2114),
        red: Color(hex: 0xF27366),
        redSoft: Color(hex: 0x2E1614),
        blue: Color(hex: 0xE8F3EC),
        blueSoft: Color(hex: 0x142A20),
        ghostBlue: Color(hex: 0x27382F),
        subject: [
            Color(hex: 0x52D19C), Color(hex: 0x6FD6D0), Color(hex: 0xE0AE60),
            Color(hex: 0xA79BE8), Color(hex: 0x7CC7F0),
        ],
        isDark: true
    )

    // ---------- 4. 暖砂（温润纸感）----------
    static let sand = Palette(
        id: "sand", name: "暖砂",
        preview: [Color(hex: 0xF5EFE5), Color(hex: 0xFFFCF7), Color(hex: 0xA66524)],
        paper: Color(hex: 0xF5EFE5),
        card: Color(hex: 0xFFFCF7),
        cardAlt: Color(hex: 0xEFE7DA),
        fill2: Color(hex: 0xE4D9C7),
        ink: Color(hex: 0x1E1913),
        graphite: Color(hex: 0x594D3F),
        stone: Color(hex: 0x827361),
        rule: Color(hex: 0xEAE0D1),
        ruleStrong: Color(hex: 0xD5C7B2),
        border: Color(hex: 0xE0D4C2),
        green: Color(hex: 0xA66524),
        greenSoft: Color(hex: 0xF6EBDC),
        orange: Color(hex: 0x9C6516),
        orangeSoft: Color(hex: 0xFAF0DC),
        red: Color(hex: 0xBD3E2B),
        redSoft: Color(hex: 0xFAE9E5),
        blue: Color(hex: 0x221B14),
        blueSoft: Color(hex: 0xF6EBDC),
        ghostBlue: Color(hex: 0xDDD1BF),
        subject: [
            Color(hex: 0xA66524), Color(hex: 0x457A4B), Color(hex: 0x9C6516),
            Color(hex: 0x7655A8), Color(hex: 0x2A768A),
        ],
        isDark: false
    )

    static let all: [Palette] = [monolith, moonlight, forest, sand]

    static func byId(_ id: String) -> Palette {
        all.first { $0.id == id } ?? monolith
    }
}
