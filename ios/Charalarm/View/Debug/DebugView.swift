import SwiftUI

/// 開発・確認用の項目をまとめた画面。設定画面の「デバッグ」から開く。
/// 開発者向けなので文言は翻訳しない（Text(verbatim:) で String Catalog に載せない）。
struct DebugView: View {
    #if DEBUG
    private static let debugConversationCharaID = "jp.zunko.zundamon"
    #endif

    @State var viewState: DebugViewState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                row("UserID", viewState.userID)
                row("AuthToken", viewState.authToken)
                row("PremiumPlan@Server", viewState.premiumPlanAtServer)
                row("PremiumPlan@UserDefaults", viewState.premiumPlanAtUserDefaults)
            } header: {
                Text(verbatim: "ユーザー")
            }

            Section {
                row("PushTokenEndpoint", viewState.pushTokenSNSEndpoint)
                row("VoIPPushTokenEndpoint", viewState.voIPPushTokenSNSEndpoint)
            } header: {
                Text(verbatim: "プッシュ通知")
            }

            Section {
                #if DEBUG
                // ずんだもん会話の開発用動線（本番の動線はホーム画面の電話ボタン）
                // Stub: 返答はオウム返し（キャラの会話の設定はサーバから取得する）
                NavigationLink {
                    ConversationView(charaID: Self.debugConversationCharaID, textGenerationRepository: StubTextGenerationRepository())
                } label: {
                    Text(verbatim: "ずんだもんと通話 (Stub)")
                }
                #endif

                // 同梱した時守しおりの VRM の表示確認（サーバに登録していなくても見られる）。
                // TestFlight で試すため Release ビルドでも出す。5.0.0 のリリース前に外す
                if let shioriModelURL = URL(string: "\(Variables.resourceEndpoint)/com.charalarm.shiori/shiori.vrm") {
                    NavigationLink {
                        CharaVRMView(charaID: "com.charalarm.shiori", modelFileURL: shioriModelURL, framing: .full)
                    } label: {
                        Text(verbatim: "[試作] VRM プレビュー（時守しおり）")
                    }
                }
            } header: {
                Text(verbatim: "画面の確認")
            }
        }
        .onAppear {
            viewState.fetchUserInfo()
        }
        .alert(
            Text(verbatim: "Error"),
            isPresented: $viewState.showingAlert,
            presenting: viewState.alertMessage
        ) { _ in
            Button(String(localized: "common-close")) {}
        } message: { message in
            Text(message)
        }
        .navigationTitle(String(localized: "config-debug"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                BackBarButton {
                    dismiss()
                }
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title)
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            Text(verbatim: value)
                .font(.callout)
                .textSelection(.enabled)
        }
    }
}

#Preview {
    NavigationStack {
        DebugView(viewState: DebugViewState())
    }
}
