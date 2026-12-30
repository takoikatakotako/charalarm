import SwiftUI

/// 無料の人にホームで出す「プレミアムプランについて」のバナー
struct PremiumBanner: View {
    /// 下に小さく出すひとこと
    let message: String
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Color.brand, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(String(localized: "premium-banner-title"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.black.opacity(0.88))
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.black.opacity(0.65))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.black.opacity(0.65))
            }
            .padding(.vertical, 10)
            .padding(.leading, 12)
            .padding(.trailing, 16)
            // 背景の絵の上に出すので、ダークモードでも白のまま
            .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .shadow(color: .black.opacity(0.22), radius: 7, y: 4)
        .accessibilityIdentifier("premium-banner")
    }
}

#Preview {
    PremiumBanner(message: "井上結衣の本当の声で、毎日10回お話し", onTap: {})
        .padding()
        .background(.gray)
}
