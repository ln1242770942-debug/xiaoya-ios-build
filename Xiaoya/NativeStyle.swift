import SwiftUI
import UIKit

// ============================================================
//  原生质感：触觉反馈 + 下拉刷新 + 语境说明
//  对应提示词追问模板「要更接近系统原生质感」那一节
// ============================================================

enum Haptic {
    /// 轻点：切换、选择
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    /// 中等：主操作开始
    static func impact() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    /// 成功：签到成功、保存完成
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    /// 警告：需要本人签、漏签
    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
    /// 失败：请求出错
    static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

// ============================================================
//  空状态：统一形态，一句话说清"现在是什么情况 + 能做什么"
// ============================================================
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
                .foregroundColor(A.text3)
            Text(title)
                .font(.xy(T.headline, .semibold))
                .foregroundColor(A.text)
                .multilineTextAlignment(.center)
            Text(detail)
                .font(.xy(T.subhead))
                .foregroundColor(A.text2)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(action: {
                    Haptic.tap()
                    action()
                }) {
                    Text(actionTitle)
                        .font(.xy(T.subhead, .semibold))
                        .foregroundColor(A.primary)
                        .padding(.horizontal, S.l)
                        .frame(minHeight: 44)
                }
                .buttonStyle(PressableStyle())
            }
        }
        .padding(.horizontal, S.xl)
        .padding(.vertical, S.xxl)
        .frame(maxWidth: .infinity)
    }
}

// ============================================================
//  错误条：说清"发生了什么 + 怎么办"，不道歉不卖萌
// ============================================================
struct ErrorBar: View {
    var title: String
    var detail: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: S.m) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(A.danger)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.xy(T.subhead, .semibold))
                    .foregroundColor(A.danger)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.xy(T.caption))
                        .foregroundColor(A.text2)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(2)
                }
            }
            Spacer(minLength: 0)
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.xy(T.caption, .semibold))
                        .foregroundColor(A.danger)
                        .padding(.horizontal, S.m)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, S.m)
        .padding(.vertical, S.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(A.dangerDim)
        .clipShape(RoundedRectangle(cornerRadius: S.radiusControl, style: .continuous))
    }
}

// ============================================================
//  加载态：骨架 + 文案，不用无意义的转圈铺满屏
// ============================================================
struct LoadingRow: View {
    var text: String
    var body: some View {
        HStack(spacing: S.m) {
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: A.text3))
                .scaleEffect(0.8)
            Text(text)
                .font(.xy(T.subhead))
                .foregroundColor(A.text2)
            Spacer()
        }
        .padding(.horizontal, S.card)
        .frame(minHeight: 44)
    }
}
