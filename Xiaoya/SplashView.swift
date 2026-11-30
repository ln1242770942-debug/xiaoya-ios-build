import SwiftUI

// ============================================================
//  启动页 —— 克制扫描光带（1.5s 干脆收束）
// ============================================================
struct SplashOverlay: View {
    @State private var reveal = false
    @State private var sweep: CGFloat = -0.35
    @State private var lineGrow: CGFloat = 0

    var body: some View {
        ZStack {
            A.paper.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                ZStack {
                    Text("雅")
                        .font(.system(size: 96, weight: .ultraLight))
                        .foregroundColor(A.ink.opacity(reveal ? 0.94 : 0))
                        .tracking(4)
                        .blur(radius: reveal ? 0 : 5)

                    GeometryReader { geo in
                        let y = geo.size.height * sweep
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: A.green.opacity(0.08), location: 0.35),
                                .init(color: A.green.opacity(0.60), location: 0.5),
                                .init(color: A.green.opacity(0.08), location: 0.65),
                                .init(color: .clear, location: 1.0),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 44)
                        .offset(y: y - 22)
                        .blendMode(.plusLighter)
                    }
                    .mask(
                        Text("雅")
                            .font(.system(size: 96, weight: .ultraLight))
                            .tracking(4)
                    )
                }
                .frame(height: 124)

                Rectangle()
                    .fill(A.border)
                    .frame(width: 48 * lineGrow, height: 0.5)
                    .padding(.top, 16)

                Text("小雅助手")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(A.ink)
                    .tracking(3)
                    .opacity(reveal ? 1 : 0)
                    .offset(y: reveal ? 0 : 6)
                    .padding(.top, 18)

                Spacer()
                Spacer()
            }
        }
        .onAppear { play() }
    }

    private func play() {
        withAnimation(.easeOut(duration: 0.42)) {
            reveal = true
        }
        withAnimation(.easeInOut(duration: 0.78).delay(0.10)) {
            sweep = 1.35
        }
        withAnimation(.easeOut(duration: 0.36).delay(0.38)) {
            lineGrow = 1
        }
    }
}
