import SwiftUI

/// 起動の確認（メンテナンス・必要なバージョン・リソース）に失敗したときの画面。
/// ほとんどは通信できないときなので、もう一度試せるようにする。
/// ユーザー ID は消さない（消すと、今のアラームやプレミアムと結びつかなくなる）
struct ErrorView: View {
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
            Button(String(localized: "launch-error-retry")) {
                onRetry()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
    }
}

#Preview {
    ErrorView {}
}
