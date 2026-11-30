import SwiftUI

// ============================================================
//  启动页 —— 光带扫过（Linear / Raycast 那一类）
//
//  设计取舍：
//   · 不要 logo 方块，字符本身当主视觉
//   · 一条细光从上往下扫，像"扫描"—— 与签到监控语义直接对应
//   · 只扫一次（不无限循环），扫完停住，不喧宾夺主
//   · 全程 <1.6s，和 3.2s 的停留窗口配合
// ============================================================
struct SplashOverlay: View {
    @State private var reveal = false      // 文字逐层出现
    @State private var sweep: CGFloat = -0.35   // 光带位置
    @State private var lineGrow: CGFloat = 0    // 分隔线生长
    @State private var breathe = false     // 扫完后的极轻呼吸

    private let scanH: CGFloat = 132       // 光带扫描高度

    var body: some View {
        ZStack {
            A.paper.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                // ── 主视觉：一个「雅」字 + 扫过它的光带 ──
                ZStack {
                    Text("雅")
                        .font(.system(size: 104, weight: .ultraLight))
                        .foregroundColor(A.ink.opacity(reveal ? 0.92 : 0))
                        .tracking(6)
                        .blur(radius: reveal ? 0 : 6)

                    // 光带：一条窄而亮的水平带 + 上下渐隐
                    GeometryReader { geo in
                        let y = geo.size.height * sweep
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: A.green.opacity(0.05), location: 0.35),
                                .init(color: A.green.opacity(0.55), location: 0.5),
                                .init(color: A.green.opacity(0.05), location: 0.65),
                                .init(color: .clear, location: 1.0),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 46)
                        .offset(y: y - 23)
                        .blendMode(.plusLighter)
                    }
                    .mask(
                        Text("雅")
                            .font(.system(size: 104, weight: .ultraLight))
                            .tracking(6)
                    )
                }
                .frame(height: 132)

                // ── 分隔线：从中间向两侧展开 ──
                Rectangle()
                    .fill(A.border)
                    .frame(width: 56 * lineGrow, height: 0.5)
                    .padding(.top, 18)

                // ── 标题 ──
                VStack(spacing: 7) {
                    Text("小雅助手")
                        .font(.system(size: 21, weight: .medium))
                        .foregroundColor(A.ink)
                        .tracking(3.5)

                    Text("宁夏理工学院 · 星火慕课")
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundColor(A.stone)
                        .tracking(2.2)
                }
                .opacity(reveal ? 1 : 0)
                .offset(y: reveal ? 0 : 6)
                .padding(.top, 22)

                Spacer()
                Spacer()
            }
        }
        .onAppear { play() }
    }

    private func play() {
        // 1) 字先浮现（模糊散开）
        withAnimation(.easeOut(duration: 0.55)) {
            reveal = true
        }
        // 2) 光带从上扫到下，只扫一次
        withAnimation(.easeInOut(duration: 0.95).delay(0.12)) {
            sweep = 1.35
        }
        // 3) 分隔线展开
        withAnimation(.easeOut(duration: 0.45).delay(0.55)) {
            lineGrow = 1
        }
        // 4) 扫完后极轻的呼吸（只一次，不循环）
        withAnimation(.easeInOut(duration: 1.1).delay(1.05)) {
            breathe = true
        }
    }
}
