import SwiftUI
import UIKit

/// カレンダーの予定を送ることの説明と同意（#254）。
/// 予定のタイトルと時刻は、キャラの会話のためにサーバ経由で Google の Gemini に送るので、
/// iOS の許可のダイアログより前に、何をどこへ送るかを説明して同意をもらう。
enum CalendarConsent {
    /// 説明の版。送るものや送り先を変えて説明を書き直したら上げる（同意をもう一度もらう）
    static let currentVersion = 1

    /// 同意の画面を出して、答えを待つ。同意したら true。
    /// 設定画面などのシートの上からでも出せるよう、いちばん手前の画面の上に出す
    @MainActor
    static func present() async -> Bool {
        guard let presenter = topViewController() else { return false }
        return await withCheckedContinuation { continuation in
            var resumed = false
            let finish: (Bool) -> Void = { agreed in
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: agreed)
            }
            let hosting = UIHostingController(rootView: CalendarConsentView { agreed in
                presenter.presentedViewController?.dismiss(animated: true)
                finish(agreed)
            })
            hosting.modalPresentationStyle = .pageSheet
            // 下にスワイプして閉じたら「使わない」
            hosting.presentationController?.delegate = DismissObserver.shared
            DismissObserver.shared.onDismiss = { finish(false) }
            presenter.present(hosting, animated: true)
        }
    }

    @MainActor
    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }

    /// シートを下にスワイプして閉じたことを知る
    @MainActor
    private final class DismissObserver: NSObject, UIAdaptivePresentationControllerDelegate {
        static let shared = DismissObserver()
        var onDismiss: (() -> Void)?

        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
            onDismiss?()
            onDismiss = nil
        }
    }
}

/// カレンダーの予定を送ることの説明と同意の画面
struct CalendarConsentView: View {
    let onDecide: (Bool) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "calendar")
                    .font(.system(size: 44))
                    .foregroundStyle(Color.accentColor)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)

                Text(String(localized: "calendar-consent-title"))
                    .font(.title2.bold())
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: 16) {
                    item(icon: "text.badge.checkmark", title: "calendar-consent-what-title", body: "calendar-consent-what-body")
                    item(icon: "paperplane", title: "calendar-consent-where-title", body: "calendar-consent-where-body")
                    item(icon: "externaldrive.badge.xmark", title: "calendar-consent-store-title", body: "calendar-consent-store-body")
                    item(icon: "switch.2", title: "calendar-consent-change-title", body: "calendar-consent-change-body")
                }

                if let url = URL(string: PrivacyPolicyUrlString) {
                    Link(String(localized: "tutorial-open-the-privacy-policy"), destination: url)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 24)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                Button {
                    onDecide(true)
                } label: {
                    Text(String(localized: "calendar-consent-agree"))
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("calendar-consent-agree")

                Button(String(localized: "calendar-consent-decline")) {
                    onDecide(false)
                }
                .accessibilityIdentifier("calendar-consent-decline")
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(.bar)
        }
    }

    private func item(icon: String, title: String.LocalizationValue, body: String.LocalizationValue) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: title))
                    .font(.headline)
                Text(String(localized: body))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

#Preview {
    CalendarConsentView { _ in }
}
