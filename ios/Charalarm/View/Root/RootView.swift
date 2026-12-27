import SwiftUI

struct RootView: View {
    @State var viewState: RootViewState

    var body: some View {
        ZStack {
            if viewState.type == .loading {
                Image(.charalarmLogo)
            } else if viewState.type == .maintenance {
                MaintenanceView()
            } else if viewState.type == .updateRequire {
                UpdateRequiredView()
            } else if viewState.type == .top {
                TopView(hidesUntilCharaShown: !viewState.isHomeReady && viewState.launchDownload == nil) {
                    viewState.homeCharaShown()
                }
            } else if viewState.type == .tutorial {
                TutorialHolderView()
            } else if viewState.type == .calling {
                CallingView(viewState: CallingViewState(charaID: viewState.charaID, charaName: viewState.charaName, callUUID: viewState.callUUID))
            } else if viewState.type == .conversation {
                ConversationView(
                    charaID: viewState.charaID ?? "",
                    mode: .callKit(callUUID: viewState.callUUID),
                    callSettings: viewState.callSettings ?? .appDefault,
                    fallbackVoiceFileURL: viewState.fallbackVoiceFileURL
                )
            } else if viewState.type == .error {
                ErrorView(isRetrying: viewState.isLaunching) {
                    viewState.retryLaunching()
                }
            }

            // ダウンロードが終わっても、「次へ」を押すまで出しておく。「次へ」は、後ろのホームにキャラが出てから押せる
            if [.download, .tutorial, .top].contains(viewState.type), let launchDownload = viewState.launchDownload {
                ResourceDownloadView(
                    viewState: launchDownload,
                    isNextReady: viewState.isHomeReady,
                    onNext: viewState.closeLaunchDownload,
                    onLater: viewState.skipLaunchDownload,
                    onFinish: viewState.launchDownloadDone
                )
                .accessibilityAddTraits(.isModal)
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .onAppear {
            viewState.onAppear()
        }
        .task {
            for await notification in NotificationCenter.default.notifications(named: NSNotification.doneTutorial) {
                viewState.doneTutorial(download: notification.object as? ResourceDownloadViewState)
            }
        }
        .task {
            for await _ in NotificationCenter.default.notifications(named: NSNotification.didReset) {
                viewState.didReset()
            }
        }
        .task {
            let answeredCalls = NotificationCenter.default.notifications(named: NSNotification.answerCall)
            // 受け取る準備をする前に電話に出ていたら、ここで合わせる
            viewState.syncWithAnsweredCall()
            for await _ in answeredCalls {
                viewState.syncWithAnsweredCall()
            }
        }
        .task {
            let endedCalls = NotificationCenter.default.notifications(named: NSNotification.endCall)
            // 受け取る準備をする前に電話が終わっていたら、ここで合わせる
            viewState.syncWithAnsweredCall()
            for await _ in endedCalls {
                viewState.syncWithAnsweredCall()
            }
        }
    }
}

#Preview {
    RootView(viewState: RootViewState())
}
