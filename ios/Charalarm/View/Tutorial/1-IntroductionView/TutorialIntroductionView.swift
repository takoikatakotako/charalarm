import SwiftUI

struct TutorialIntroductionView: View {
    var body: some View {
        TutorialPage(
            image: .zundamonNormal,
            title: String(localized: "tutorial-welcome-to-charalarm"),
            messages: [String(localized: "tutorial-this-is-an-app"), String(localized: "tutorial-let-us-try-it-now")]
        ) {
            NavigationLink {
                TutorialAcceptPrivacyPolicyView()
            } label: {
                TutorialButtonContent(text: String(localized: "common-next"))
            }
        }
    }
}

#Preview {
    NavigationStack {
        TutorialIntroductionView()
    }
}
