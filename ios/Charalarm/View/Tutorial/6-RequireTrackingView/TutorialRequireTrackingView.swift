import AppTrackingTransparency
import SwiftUI

struct TutorialRequireTrackingView: View {
    let character: TutorialCharacter
    let onBack: () -> Void
    let onContinue: () -> Void

    @State private var isRequesting = false

    var body: some View {
        TutorialPage(step: 6, onBack: {
            if !isRequesting { onBack() }
        }) {
            TutorialInformation(
                character: character,
                icon: "slider.horizontal.3",
                title: String(localized: "tutorial-customize-your-ads"),
                message: String(localized: "tutorial-charalarm-development-is-supported-by-advertising-revenue")
            ) {
                EmptyView()
            }
        } footer: {
            VStack(spacing: 8) {
                Button(String(localized: "tutorial-check-ios-settings")) {
                    isRequesting = true
                    Task {
                        _ = await ATTrackingManager.requestTrackingAuthorization()
                        onContinue()
                    }
                }
                .buttonStyle(.primary)
                Button(String(localized: "tutorial-notifications-later"), action: onContinue)
                    .font(.body.weight(.semibold))
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("tutorial-skip-tracking")
            }
            .disabled(isRequesting)
        }
    }
}
