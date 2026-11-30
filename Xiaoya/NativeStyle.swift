import SwiftUI
import UIKit

enum Haptic {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    static func impact() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
    static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

struct EmptyState: View {
    var icon: String
    var title: String
    var detail: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: S.m) {
            Image(systemName: icon)
                .font(.system(size: 28, weight: .light))
                .foregroundColor(A.stone)
                .frame(width: 56, height: 56)
                .background(A.cardAlt)
                .clipShape(Circle())
            Text(title)
                .font(.xy(T.h2, .semibold))
                .foregroundColor(A.ink)
                .multilineTextAlignment(.center)
            if !detail.isEmpty {
                Text(detail)
                    .font(.xy(T.label))
                    .foregroundColor(A.stone)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let actionTitle, let action {
                ContentButton(title: actionTitle, style: .tinted, size: .compact, action: action)
                    .padding(.top, 4)
            }
        }
        .padding(.horizontal, S.xl)
        .padding(.vertical, S.xxl)
        .frame(maxWidth: .infinity)
    }
}

struct ErrorBar: View {
    var title: String
    var detail: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: S.s) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(A.red)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.xy(T.label, .semibold))
                    .foregroundColor(A.red)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.xy(T.caption))
                        .foregroundColor(A.graphite)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(2)
                }
            }
            Spacer(minLength: 0)
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.xy(T.caption, .semibold))
                        .foregroundColor(A.red)
                        .padding(.horizontal, S.s)
                        .frame(minHeight: 36)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, S.m)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(A.redSoft)
        .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
    }
}

struct LoadingRow: View {
    var text: String
    var body: some View {
        HStack(spacing: S.m) {
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: A.stone))
                .scaleEffect(0.8)
            Text(text)
                .font(.xy(T.label))
                .foregroundColor(A.graphite)
            Spacer()
        }
        .padding(.horizontal, S.card)
        .frame(minHeight: 44)
    }
}
