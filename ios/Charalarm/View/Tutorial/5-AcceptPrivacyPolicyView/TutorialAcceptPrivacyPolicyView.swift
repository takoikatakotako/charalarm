import SwiftUI

struct TutorialAcceptPrivacyPolicyView: View {
    @State var viewState = TutorialAcceptPrivacyPolicyViewState()

    var body: some View {
        TutorialPage(
            image: .yuiNormal,
            messages: [String(localized: "tutorial-please-accept-the-privacy-policy")]
        ) {
            if let url = URL(string: PrivacyPolicyUrlString) {
                Link(String(localized: "tutorial-open-the-privacy-policy"), destination: url)
                    .font(.body.weight(.semibold))
            }
        } footer: {
            VStack(spacing: 16) {
                // キャラとの会話（生成 AI）は 13 歳以上。チェックしないと進めない
                AgeConfirmationCheckbox(isOn: $viewState.isAgeConfirmed)
                Button {
                    viewState.signUp()
                } label: {
                    TutorialButtonContent(text: String(localized: "tutorial-agree-with-the-privacy-policy"))
                }
                .disabled(viewState.creatingAccount || !viewState.isAgeConfirmed)
            }
        }
        .overlay {
            if viewState.creatingAccount {
                ProgressView()
                    .controlSize(.large)
                    .padding(32)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .alert("", isPresented: $viewState.showingAlert) {
            Button(String(localized: "common-close")) {}
        } message: {
            Text(viewState.alertMessage)
        }
        // 電話の体験では声を文字にして扱うので、同意してから電話を受ける
        .navigationDestination(isPresented: $viewState.accountCreated) {
            TutorialCallView()
        }
    }
}

#Preview {
    NavigationStack {
        TutorialAcceptPrivacyPolicyView()
    }
}
