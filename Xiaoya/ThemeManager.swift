import SwiftUI
import Combine

// ============================================================
//  主题管理器
//
//  A 的字段是 static var，改值不会自动让 SwiftUI 重绘。
//  所以这里维护一个 @Published 的 token 计数器：
//  切换时 apply 配色 → 计数 +1 → 依赖它的视图重建。
// ============================================================
@MainActor
final class ThemeManager: ObservableObject {

    static let shared = ThemeManager()

    /// 每切换一次 +1，用于强制重建
    @Published private(set) var revision: Int = 0
    @Published private(set) var currentId: String = "monolith"

    private let key = "theme_id"

    var current: Palette { Themes.byId(currentId) }

    init() {
        let saved = UserDefaults.standard.string(forKey: key) ?? "monolith"
        currentId = Themes.byId(saved).id
        A.apply(Themes.byId(saved))
    }

    func select(_ id: String) {
        let p = Themes.byId(id)
        guard p.id != currentId else { return }
        currentId = p.id
        A.apply(p)
        UserDefaults.standard.set(p.id, forKey: key)
        revision &+= 1
    }

    /// 跟随系统深浅色（可选）
    func followSystemIfNeeded(_ scheme: ColorScheme) {
        // 预留：若以后加「跟随系统」选项，在这里映射
    }
}

/// 包一层，主题变化时重建子树
struct ThemedRoot<Content: View>: View {
    @StateObject private var themes = ThemeManager.shared
    var content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) { self.content = content }

    var body: some View {
        content()
            .id(themes.revision)          // ← 换主题 = 换 id = 整棵子树重建
            .preferredColorScheme(themes.current.isDark ? .dark : .light)
    }
}
