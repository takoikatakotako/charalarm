import SwiftUI

/// トップの左上の名札。いまのキャラの名前を出し、押すとキャラを変えられる
struct TopNamePlate: View {
    /// まだ分からなければ nil
    let name: String?

    var body: some View {
        HStack(spacing: 6) {
            Text(name ?? String(localized: "top-chara"))
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 12, weight: .bold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(.black.opacity(0.4), in: Capsule())
        .contentShape(Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "top-chara"))
        .accessibilityValue(name ?? "")
    }
}

#Preview {
    TopNamePlate(name: "井上結衣")
        .padding()
        .background(.gray)
}
