import SwiftUI

/// 「13歳以上です」のチェック。チュートリアルの同意画面と、会話の前の確認で使う
struct AgeConfirmationCheckbox: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(isOn ? Color.brand : Color.secondary)
                Text(String(localized: "age-confirmation-check"))
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("age-confirmation-check")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

#Preview {
    @Previewable @State var isOn = false
    AgeConfirmationCheckbox(isOn: $isOn)
        .padding()
}
