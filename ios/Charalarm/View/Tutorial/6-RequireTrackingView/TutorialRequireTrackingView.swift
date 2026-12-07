import AppTrackingTransparency
import SwiftUI

struct TutorialRequireTrackingView: View {
    let character: TutorialCharacter
    let onContinue: () -> Void

    @State private var isRequesting = false

    var body: some View {
        TutorialPage(step: 6) {
            TutorialInformation(
                character: character,
                icon: "slider.horizontal.3",
                title: String(localized: "tutorial-customize-your-ads"),
                message: String(localized: "tutorial-charalarm-development-is-supported-by-advertising-revenue")
            ) {
                EmptyView()
            }
        } footer: {
            Button(String(localized: "common-next")) {
                guard !isRequesting else { return }
                isRequesting = true
                Task {
                    _ = await ATTrackingManager.requestTrackingAuthorization()
                    onContinue()
                }
            }
            .buttonStyle(.primary)
            .disabled(isRequesting)
            .accessibilityIdentifier("tutorial-confirm-tracking")
        }
    }
}
