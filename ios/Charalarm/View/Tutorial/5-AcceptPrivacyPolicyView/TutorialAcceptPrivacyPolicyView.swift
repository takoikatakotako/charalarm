import SwiftUI

struct TutorialAcceptPrivacyPolicyView: View {
    let character: TutorialCharacter
    @Binding var isAgeConfirmed: Bool
    let onBack: () -> Void
    let onContinue: () -> Void

    var body: some View {
        TutorialPage(step: 3, onBack: onBack) {
            TutorialInformation(
                character: character,
                icon: "checkmark.shield",
                title: String(localized: "tutorial-before-start"),
                message: String(localized: "tutorial-please-accept-the-privacy-policy")
            ) {
                VStack(spacing: 0) {
                    if let url = URL(string: PrivacyPolicyUrlString) {
                        Link(destination: url) {
                            Label(String(localized: "tutorial-open-the-privacy-policy"), systemImage: "doc.text")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                        }
                        Divider()
                    }
                    AgeConfirmationCheckbox(isOn: $isAgeConfirmed)
                        .padding(12)
                }
                .background(TutorialPalette.surface, in: RoundedRectangle(cornerRadius: 16))
            }
        } footer: {
            Button(String(localized: "tutorial-agree-and-try-call"), action: onContinue)
                .buttonStyle(.primary)
                .disabled(!isAgeConfirmed)
                .accessibilityIdentifier("tutorial-accept")
        }
    }
}
