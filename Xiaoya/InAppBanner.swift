import SwiftUI

// ============================================================
//  应用内顶部提示条
//
//  为什么需要：iOS 系统横幅在 App 前台只停 3 秒，样式不可控，
//  且用户正在操作时容易被忽略。这条自己画的提示可以：
//   · 停 4 秒（可配）
//   · 带状态色（成功/警告/失败）
//   · 从顶部滑入，不遮挡主要内容
//   · 点击可跳转到日志页看详情
// ============================================================
@MainActor
final class BannerCenter: ObservableObject {
    struct Item: Identifiable {
        let id = UUID()
        var title: String
        var body: String
        var kind: Notifier.Kind
    }

    @Published var current: Item? = nil
    private var hideTask: Task<Void, Never>?

    init() {
        NotificationCenter.default.addObserver(
            forName: Notifier.bannerEvent, object: nil, queue: .main
        ) { [weak self] note in
            guard let info = note.userInfo,
                  let title = info["title"] as? String,
                  let body = info["body"] as? String,
                  let kind = info["kind"] as? Notifier.Kind else { return }
            Task { @MainActor in
                self?.show(title: title, body: body, kind: kind)
            }
        }
    }

    func show(title: String, body: String, kind: Notifier.Kind, duration: Double = 4.0) {
        hideTask?.cancel()
        withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
            current = Item(title: title, body: body, kind: kind)
        }
        hideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.easeOut(duration: 0.22)) {
                    self?.current = nil
                }
            }
        }
    }

    func dismiss() {
        hideTask?.cancel()
        withAnimation(.easeOut(duration: 0.2)) { current = nil }
    }
}

/// 覆盖在根视图上的提示条
struct InAppBannerHost: View {
    @ObservedObject var center: BannerCenter

    var body: some View {
        VStack {
            if let it = center.current {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: icon(it.kind))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(tint(it.kind))
                        .padding(.top, 1)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(it.title)
                            .font(.xy(14, .semibold))
                            .foregroundColor(A.ink)
                            .lineLimit(1)
                        Text(it.body)
                            .font(.xy(12))
                            .foregroundColor(A.graphite)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 0)

                    Button {
                        center.dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(A.stone)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(A.card)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(tint(it.kind).opacity(0.4), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
                .padding(.horizontal, G.page)
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
                .onTapGesture { center.dismiss() }
            }
            Spacer()
        }
    }

    private func icon(_ k: Notifier.Kind) -> String {
        switch k {
        case .success: return "checkmark.circle.fill"
        case .warn: return "exclamationmark.triangle.fill"
        case .fail: return "xmark.circle.fill"
        }
    }

    private func tint(_ k: Notifier.Kind) -> Color {
        switch k {
        case .success: return A.green
        case .warn: return A.orange
        case .fail: return A.red
        }
    }
}
