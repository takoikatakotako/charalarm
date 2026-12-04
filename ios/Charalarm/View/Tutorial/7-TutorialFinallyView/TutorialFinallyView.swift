import SwiftUI
import UserNotifications

/// チュートリアルの最後。お知らせの通知の許可を、理由を説明してから求める。
/// アラームの電話は VoIP（PushKit）で届くので、通知を許可しなくても鳴る
struct TutorialFinallyView: View {
    @State private var isRequesting = false

    var body: some View {
        TutorialPage(
            image: .yuiSmile,
            messages: [String(localized: "tutorial-finally-please-allow-push-notificaion")]
        ) {
            VStack(spacing: 12) {
                Button {
                    Task {
                        isRequesting = true
                        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
                        if granted {
                            UIApplication.shared.registerForRemoteNotifications()
                        }
                        isRequesting = false
                        finishTutorial()
                    }
                } label: {
                    TutorialButtonContent(text: String(localized: "tutorial-allow-notifications-and-start"))
                }
                .disabled(isRequesting)

                Button(String(localized: "tutorial-notifications-later")) {
                    finishTutorial()
                }
                .font(.body.weight(.semibold))
                .disabled(isRequesting)
            }
        }
    }

    private func finishTutorial() {
        NotificationCenter.default.post(name: NSNotification.doneTutorial, object: nil, userInfo: nil)
    }
}

#Preview {
    NavigationStack {
        TutorialFinallyView()
    }
}
