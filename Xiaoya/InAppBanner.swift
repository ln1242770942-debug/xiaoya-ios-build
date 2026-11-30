import SwiftUI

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
        withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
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

struct InAppBannerHost: View {
    @ObservedObject var center: BannerCenter

    var body: some View {
        VStack {
            if let it = center.current {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: icon(it.kind))
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(tint(it.kind))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(it.title)
                            .font(.xy(T.label, .semibold))
                            .foregroundColor(A.ink)
                            .lineLimit(1)
                        if !it.body.isEmpty {
                            Text(it.body)
                                .font(.xy(T.caption))
                                .foregroundColor(A.graphite)
                                .lineLimit(2)
                        }
                    }

                    Spacer(minLength: 0)

                    Button {
                        center.dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(A.stone)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(A.card)
                .clipShape(RoundedRectangle(cornerRadius: S.radius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: S.radius, style: .continuous)
                        .stroke(tint(it.kind).opacity(0.35), lineWidth: 0.8)
                )
                .shadow(color: .black.opacity(A.isDark ? 0.45 : 0.12), radius: 16, y: 6)
                .padding(.horizontal, S.page)
                .padding(.top, 8)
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
