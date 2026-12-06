import SwiftUI

/// 起動の確認（メンテナンス・必要なバージョン・リソース）に失敗したときの画面。
/// ほとんどは通信できないときだが、同梱のリソースを保存できないときも来るので、文言は起動の失敗として伝える。もう一度試せるようにする。
/// ユーザー ID は消さない（消すと、今のアラームやプレミアムと結びつかなくなる）
struct ErrorView: View {
    /// もう一度確かめている最中か。最中はボタンを押せなくし、進み具合を出す
    let isRetrying: Bool
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(.zundamonSad)
                .resizable()
                .scaledToFit()
                .frame(width: 200)
            Text(String(localized: "launch-error-title"))
                .font(.headline)
            Text(String(localized: "launch-error-message"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                onRetry()
            } label: {
                if isRetrying {
                    ProgressView()
                } else {
                    Text(String(localized: "launch-error-retry"))
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(isRetrying)
        }
        .padding()
    }
}

#Preview {
    ErrorView(isRetrying: false) {}
}

#Preview("もう一度確かめている最中") {
    ErrorView(isRetrying: true) {}
}
