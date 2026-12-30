import SwiftUI
import GoogleMobileAds

extension EnvironmentValues {
    /// ホームが 3D・Live2D を読み込めず、代わりに立ち絵を出しているか。ホームから開いた画面に伝える
    @Entry var isHomeModelFailed = false
}

struct TopView: View {
    /// キャラが出るまでロゴで隠すか。起動してはじめて出すときだけ隠し、電話のあとなどはすぐ使えるようにする
    var hidesUntilCharaShown = false
    /// 開いてからはじめてキャラを出せたとき
    var onCharaShown: () -> Void = {}
    @State var viewState = TopViewState()
    /// 読み込めなかった 3D・Live2D。そのあいだは立ち絵を出す
    @State private var failedModel: CharaModel?
    /// 画面に出せた 3D・Live2D
    @State private var loadedModel: CharaModel?
    /// 起動してからはじめてキャラを出せたか。出せるまではロゴで隠し、キャラのいないホームを見せない
    @State private var hasShownChara = false
    /// 購入の状態は RevenueCat からあとで届くことがあるので、保存した値の変化を見張る
    @AppStorage(UserDefaultsRepository.enablePremiumPlanKey) private var isPremium = false
    @AppStorage(TopBackground.defaultsKey) private var selectedBackground = TopBackground.washitsu.rawValue

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Image(TopBackground.from(selectedBackground).image)
                    .resizable()
                    .scaledToFill()
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)

                chara

                Button(action: {
                    viewState.tapped()
                }) {
                    Text("")
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                        // 何も描いていないところもタップできるようにする
                        .contentShape(Rectangle())
                }

                VStack(spacing: 0) {
                    topBar(topInset: proxy.safeAreaInsets.top)
                    Spacer(minLength: 0)
                    dialogue
                    premiumBanner
                    mainButtons
                }
            }
            .ignoresSafeArea(.container, edges: [.top, .bottom])
        }
        .overlay {
            if !hasShownChara, hidesUntilCharaShown {
                // 起動のロゴ（RootView）と同じ位置に出し、続いて見えるようにする
                Image(.charalarmLogo)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemBackground).ignoresSafeArea())
                    .accessibilityElement()
                    .accessibilityLabel(String(localized: "top-preparing"))
                    .accessibilityIdentifier("home-preparing")
                    // 後ろのホームを、読み上げの対象にしない
                    .accessibilityAddTraits(.isModal)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.35), value: hasShownChara)
        .onChange(of: isCharaReady, initial: true) { _, isReady in
            if isReady { hasShownChara = true }
        }
        .onChange(of: hasShownChara) { onCharaShown() }
        .task {
            // モデルの読み込みが終わらなくても、アラームなどを使えるようにする
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled { hasShownChara = true }
        }
        .animation(.easeInOut(duration: 0.2), value: viewState.tapLinePlayer.text)
        .task {
            for await notification in NotificationCenter.default.notifications(named: NSNotification.setChara) {
                let charaID: String? = notification.userInfo?[NSNotification.setCharaUserInfoKeyCharaID] as? String
                viewState.updateChara(charaID: charaID)
            }
        }
        .onAppear {
            viewState.onAppear()
            viewState.preloadRewardedAd()
            #if DEBUG
            // 年齢の確認の UI テスト: 話題のニュースから会話を始める入口を、ニュースが無くても試せるように
            if ProcessInfo.processInfo.arguments.contains("--ui-test-trend-news") {
                Task {
                    await viewState.readTrendNews([TrendNews(id: "ui-test", title: "UI テスト", summary: "UI テストのニュース")])
                }
            }
            #endif
        }
        .alert(
            viewState.alert?.message ?? "",
            isPresented: $viewState.showingAlert,
            presenting: viewState.alert
        ) { _ in
            Button(String(localized: "common-close")) {}
        } message: { item in
            Text(item.message)
        }
        .alert(
            String(localized: "rewarded-title"),
            isPresented: $viewState.showingRewardedPrompt,
            presenting: viewState.rewardedPrompt
        ) { _ in
            Button(String(localized: "rewarded-watch")) {
                viewState.watchRewardedAd()
            }
            Button(String(localized: "common-cancel"), role: .cancel) {
                viewState.cancelRewardedAd()
            }
        } message: { feature in
            Text(viewState.isRewardedPromptAfterFreeUse ? feature.afterFreeUseMessage : feature.promptMessage)
        }
        // 今日のおしゃべりが尽きた (#376)
        .alert(String(localized: "usage-limit-title"), isPresented: $viewState.showingUsageLimitPrompt) {
            if viewState.canWatchAdForCalls {
                Button(String(localized: "rewarded-watch")) {
                    viewState.watchAdForCalls()
                }
            }
            Button(String(localized: "usage-limit-premium")) {
                viewState.showSubscription()
            }
            Button(String(localized: "common-close"), role: .cancel) {}
        } message: {
            Text(viewState.usageLimitMessage)
        }
        .sheet(isPresented: $viewState.showingAgeConfirmation, onDismiss: {
            viewState.ageConfirmationAnswered(false)
        }) {
            AgeConfirmationView { agreed in
                viewState.ageConfirmationAnswered(agreed)
            }
        }
        .fullScreenCover(item: $viewState.conversationChara) {
            viewState.conversationDismissed()
        } content: { chara in
            ConversationView(charaID: chara.charaID, topic: chara.topic)
        }
        .sheet(item: $viewState.sheet) {
            viewState.checkUnreadNews()
            // プレミアムに入ったかもしれないので、おしゃべりの残りを読み直す
            Task { await viewState.refreshUsage() }
        } content: { item in
            switch item {
            case .news:
                NewsHubView(
                    trendNewsRepository: ResourceTrendNewsRepository.forDisplay,
                    initialTab: viewState.hasUnreadNews ? .news : .trend
                ) { news in
                    Task {
                        await viewState.readTrendNews(news)
                    }
                }
            case .characterList:
                CharaListView()
            case .alarmList:
                AlarmListView()
            case .config:
                ConfigView(viewState: ConfigViewState())
            case .subscription:
                SubscriptionView(viewState: SubscriptionViewState())
            }
        }
        // シートの中にも届くよう、sheet より外側に付ける
        .environment(\.isHomeModelFailed, failedModel != nil && failedModel == viewState.modelChara?.model)
    }

    /// キャラを画面に出せたか。イラストか、モデルを読み込めずに立ち絵を出すときは、待つものがない
    private var isCharaReady: Bool {
        guard viewState.hasLoadedChara else { return false }
        guard let model = viewState.modelChara?.model else { return true }
        return loadedModel == model || failedModel == model
    }

    /// キャラ（3D か立ち絵）。キャラや見た目を読み直したら、読めなかったモデルももう一度試す
    private var chara: some View {
        charaContent
            .onChange(of: viewState.modelReloadCount) { failedModel = nil }
    }

    /// 3D・Live2D を、画面の下にはみ出させる高さ
    private static let modelHiddenBottom: CGFloat = 418

    /// ひざから上が見えるくらいまで大きく出す
    @ViewBuilder private var charaContent: some View {
        if let modelChara = viewState.modelChara, modelChara.model != failedModel {
            // 待たずにホームを出したときは、モデルを読み込むあいだ立ち絵を出しておく
            if loadedModel != modelChara.model, viewState.hasCharaImage {
                illustration
            }
            CharaModelView(charaID: modelChara.charaID, model: modelChara.model, framing: .full, hiddenBottom: Self.modelHiddenBottom,
                           mouthTrack: viewState.tapLinePlayer.mouthTrack,
                           onLoaded: { loadedModel = modelChara.model },
                           onFailed: { failedModel = modelChara.model })
                // モデルが変わったらビューアを作り直す
                .id(modelChara.model)
                .padding(.top, 42)
                .padding(.bottom, -Self.modelHiddenBottom)
        } else {
            illustration
        }
    }

    private var illustration: some View {
        Image(uiImage: viewState.charaImage)
            .resizable()
            .scaledToFit()
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
            .padding(.top, 146)
            .padding(.bottom, -138)
    }

    /// 上: キャラの名札と、天気・予定・ニュース・設定
    private func topBar(topInset: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Button {
                viewState.characterListButtonTapped()
            } label: {
                TopNamePlate(name: viewState.charaName)
            }

            Spacer(minLength: 6)

            // 今日の天気。押すと地域を選べる
            TopWeatherMenu(weather: viewState.todayWeather, region: viewState.weatherRegion) { region in
                viewState.selectWeatherRegion(region)
            }

            // キャラが今日の予定を読み上げる（アラーム専用のキャラでは出さない）
            if !viewState.isAlarmOnlyChara {
                Button {
                    Task {
                        await viewState.todayScheduleButtonTapped()
                    }
                } label: {
                    TopIconLabel(systemImageName: "calendar", title: String(localized: "top-schedule-short"))
                }
                .disabled(viewState.isPreparingCall)
                .accessibilityLabel(String(localized: "top-today-schedule"))
            }

            Button {
                viewState.newsButtonTapped()
            } label: {
                TopIconLabel(systemImageName: "newspaper.fill", title: String(localized: "news-news"))
                    // まだ読んでいないお知らせがあれば点を付ける
                    .overlay(alignment: .topTrailing) {
                        if viewState.hasUnreadNews {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 12, height: 12)
                                .offset(x: -5, y: 2)
                        }
                    }
            }
            .accessibilityLabel(String(localized: "news-news"))

            Button {
                viewState.configButtonTapped()
            } label: {
                TopIconLabel(systemImageName: "gearshape.fill", title: String(localized: "top-config"))
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.top, topInset + 4)
        .padding(.bottom, 24)
        .background {
            LinearGradient(colors: [.black.opacity(0.4), .clear], startPoint: .top, endPoint: .bottom)
                // キャラをタップするじゃまをしない
                .allowsHitTesting(false)
        }
    }

    /// タップで流したセリフ
    @ViewBuilder private var dialogue: some View {
        if let tapLineText = viewState.tapLinePlayer.text {
            TopDialogueBox(text: tapLineText)
                .padding(.horizontal, 14)
                .padding(.bottom, 18)
                // キャラをタップするじゃまをしない
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    /// 無料の人に、いつも出しておく「プレミアムプランについて」
    @ViewBuilder private var premiumBanner: some View {
        if !isPremium {
            PremiumBanner(message: viewState.premiumBannerMessage, onTap: viewState.showSubscription)
                .padding(.horizontal, 14)
                // 電話のボタンの「あと○回」と重ならないように離す
                .padding(.bottom, 20)
        }
    }

    /// 下: アラームと電話
    private var mainButtons: some View {
        HStack(spacing: 12) {
            Button {
                viewState.alarmButtonTapped()
            } label: {
                TopMainButtonLabel(systemImageName: "alarm.fill", title: String(localized: "top-alarm"))
            }

            // アラーム専用のキャラでは電話のボタンを出さない
            if !viewState.isAlarmOnlyChara {
                Button {
                    Task {
                        await viewState.callButtonTapped()
                    }
                } label: {
                    TopMainButtonLabel(
                        systemImageName: "phone.fill",
                        title: String(localized: "top-call"),
                        badge: remainingCallsText,
                        isProminent: true
                    )
                }
                .disabled(viewState.isPreparingCall)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 36)
    }

    /// 今日のおしゃべりの残り（電話のボタンに出す）。尽きていれば、電話を押したときに案内を出す
    private var remainingCallsText: String? {
        guard let usage = viewState.usage, usage.limited else { return nil }
        return String(format: String(localized: "top-calls-remaining"), usage.remainingCalls)
    }
}

#Preview {
    TopView()
}
