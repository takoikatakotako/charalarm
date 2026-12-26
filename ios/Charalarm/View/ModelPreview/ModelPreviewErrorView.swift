import SwiftUI

/// プレビューを出せないときに、キャラの代わりに置く人影。
struct ModelPreviewErrorView: View {
    /// 小さい枠では文を出さず、印だけにする
    var isCompact = false

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "person.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.secondary.opacity(0.35))
                .frame(maxHeight: isCompact ? 48 : 120)
            if !isCompact {
                Label(String(localized: "profile-preview-unavailable"), systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .overlay {
            if isCompact {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(5)
                    .background(.background, in: Circle())
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "profile-preview-unavailable"))
    }
}

#Preview {
    VStack {
        ModelPreviewErrorView().frame(width: 320, height: 320)
        ModelPreviewErrorView(isCompact: true).frame(width: 100, height: 76)
    }
}
