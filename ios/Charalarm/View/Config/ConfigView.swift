import SwiftUI

struct ConfigView: View {
    #if DEBUG
    private static let debugConversationCharaID = "jp.zunko.zundamon"
    #endif

    @State var viewState: ConfigViewState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        viewState.subscriptionButtonTapped()
                    } label: {
                        ConfigRow(
                            systemImageName: "crown.fill",
                            title: String(localized: "config-premium-plan"),
                            value: viewState.premiumStatus,
                            accessory: .disclosure
                        )
                    }
                    .accessibilityIdentifier("config-premium-plan")
                }

                appearanceSection

                Section(String(localized: "config-talk")) {
                    NavigationLink {
                        ConversationConfigView(viewState: viewState)
                    } label: {
                        ConfigRow(systemImageName: "phone.fill", title: String(localized: "config-conversation"))
                    }
                    .accessibilityIdentifier("config-conversation")
                    NavigationLink {
                        CalendarConfigView(viewState: viewState)
                    } label: {
                        ConfigRow(systemImageName: "calendar", title: String(localized: "config-calendar"))
                    }
                    .accessibilityIdentifier("config-calendar")
                }

                Section {
                    Toggle(isOn: $viewState.tapVoiceInSilentMode) {
                        ConfigRow(systemImageName: "speaker.wave.2.fill", title: String(localized: "config-tap-voice-in-silent-mode"))
                    }
                } footer: {
                    Text(String(localized: "config-tap-voice-in-silent-mode-footer"))
                }

                supportSection
                applicationSection

                #if DEBUG
                debugSection
                #endif

                Section {
                    Button(String(localized: "config-reset"), role: .destructive) {
                        viewState.resetButtonTapped()
                    }
                    .alert(String(localized: "config-reset"), isPresented: $viewState.showingResetAlert) {
                        Button(String(localized: "common-cancel"), role: .cancel) {}
                        Button(String(localized: "common-reset"), role: .destructive) {
                            viewState.withdraw()
                        }
                    } message: {
                        Text(String(localized: "config-are-you-sure-you-want-to-reset-the-app"))
                    }
                }
            }
            .bannerAd(isShowing: viewState.isShowingADs, adUnitID: Variables.admobConfigUnitID)
            .navigationTitle(String(localized: "config-config"))
            .navigationBarTitleDisplayMode(.inline)
            // カレンダーの選択画面などで同意して戻ってきたとき、カレンダーのスイッチを出し直す
            .onAppear {
                viewState.reloadCalendarSettings()
                viewState.reloadPremiumPlan()
                viewState.reloadCharaName()
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    CloseBarButton {
                        dismiss()
                    }
                }
            }
        }
        .sheet(isPresented: $viewState.showingCharacterList, onDismiss: {
            viewState.reloadCharaName()
        }) {
            CharaListView(viewState: CharacterListViewState())
        }
        .fullScreenCover(isPresented: $viewState.showingSubscriptionSheet, onDismiss: {
            // 購入・復元したら、すぐに広告を消す
            viewState.reloadPremiumPlan()
        }) {
            SubscriptionView(viewState: SubscriptionViewState())
        }
        .alert("", isPresented: $viewState.showingAlert) {
            Button(String(localized: "common-close")) {}
        } message: {
            Text(viewState.alertMessage)
        }
    }
}

extension ConfigView {
    /// キャラ・背景・アプリアイコン
    private var appearanceSection: some View {
        Section(String(localized: "config-appearance")) {
            Button {
                viewState.showingCharacterList = true
            } label: {
                ConfigRow(
                    systemImageName: "person.fill",
                    title: String(localized: "config-character"),
                    value: viewState.charaName,
                    accessory: .disclosure
                )
            }
            .accessibilityIdentifier("config-character")
            NavigationLink {
                BackgroundSelectionView()
            } label: {
                ConfigRow(systemImageName: "photo.fill", title: String(localized: "config-background"))
            }
            .accessibilityIdentifier("config-background")
            NavigationLink {
                AppIconSelectionView()
            } label: {
                ConfigRow(systemImageName: "app.fill", title: String(localized: "config-app-icon"))
            }
            .accessibilityIdentifier("config-app-icon")
        }
    }

    private var supportSection: some View {
        Section(String(localized: "config-support")) {
            NavigationLink {
                ContactView(viewState: ContactViewState())
            } label: {
                ConfigRow(systemImageName: "envelope.fill", title: String(localized: "config-contact"))
            }
            .accessibilityIdentifier("config-contact")
            if let url = URL(string: OfficialDiscordUrlString) {
                Link(destination: url) {
                    ConfigRow(systemImageName: "bubble.left.and.bubble.right.fill", title: String(localized: "config-official-discord"), accessory: .external)
                }
            }
            if let url = URL(string: OfficialTwitterUrlString) {
                Link(destination: url) {
                    ConfigRow(systemImageName: "at", title: String(localized: "config-official-twitter"), accessory: .external)
                }
            }
        }
    }

    private var applicationSection: some View {
        Section(String(localized: "config-application-info")) {
            Button {
                if let settingsUrl = URL(string: UIApplication.openSettingsURLString) {
                    openURL(settingsUrl)
                }
            } label: {
                ConfigRow(systemImageName: "bell.fill", title: String(localized: "config-other-app-setting"), accessory: .external)
            }
            NavigationLink {
                UserInfoView(viewState: UserInfoViewState())
            } label: {
                ConfigRow(systemImageName: "person.text.rectangle.fill", title: String(localized: "config-user-info"))
            }
            .accessibilityIdentifier("config-user-info")
            NavigationLink {
                LicenceView()
            } label: {
                ConfigRow(systemImageName: "doc.text.fill", title: String(localized: "config-license"))
            }
            Button {
                openURL(OpenURLRepository().terms)
            } label: {
                ConfigRow(systemImageName: "text.book.closed.fill", title: String(localized: "common-terms"), accessory: .external)
            }
            Button {
                openURL(OpenURLRepository().privacyPolicy)
            } label: {
                ConfigRow(systemImageName: "hand.raised.fill", title: String(localized: "common-privacy"), accessory: .external)
            }
            ConfigRow(systemImageName: "info.circle.fill", title: String(localized: "config-version-info"), value: viewState.versionString)
        }
    }

    #if DEBUG
    private var debugSection: some View {
        Section("DEBUG") {
            // ずんだもん会話の開発用動線（本番の動線はホーム画面の電話ボタン）
            // Stub: 返答はオウム返し（キャラの会話の設定はサーバから取得する）
            NavigationLink("[DEBUG] ずんだもんと通話 (Stub)") {
                ConversationView(charaID: Self.debugConversationCharaID, textGenerationRepository: StubTextGenerationRepository())
            }
            // 同梱した時守しおりの VRM の表示確認（サーバに登録していなくても見られる）
            if let shioriModelURL = URL(string: "\(Variables.resourceEndpoint)/com.charalarm.shiori/shiori.vrm") {
                NavigationLink("[DEBUG] VRM プレビュー（時守しおり）") {
                    CharaVRMView(charaID: "com.charalarm.shiori", modelFileURL: shioriModelURL, framing: .full)
                }
            }
        }
    }
    #endif
}

#Preview {
    ConfigView(viewState: ConfigViewState())
}
