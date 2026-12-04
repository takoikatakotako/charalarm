import SwiftUI

/// 会話の前の年齢の確認。チュートリアルを通っていない今のユーザーに、はじめて会話するときに一度だけ出す
struct AgeConfirmationView: View {
    let onAnswer: (Bool) -> Void
    @State private var isChecked = false

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "person.badge.shield.checkmark.fill")
                .font(.system(size: 44))
                .foregroundStyle(Color.brand)
                .padding(.top, 32)
            Text(String(localized: "age-confirmation-title"))
                .font(.title3.bold())
            Text(String(localized: "age-confirmation-message"))
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            AgeConfirmationCheckbox(isOn: $isChecked)
                .padding(16)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            Spacer()
            Button {
                onAnswer(true)
            } label: {
                TutorialButtonContent(text: String(localized: "age-confirmation-start"))
            }
            .disabled(!isChecked)
            .accessibilityIdentifier("age-confirmation-start")
            Button(String(localized: "common-cancel")) {
                onAnswer(false)
            }
            .font(.body.weight(.semibold))
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 24)
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    AgeConfirmationView { _ in }
}
