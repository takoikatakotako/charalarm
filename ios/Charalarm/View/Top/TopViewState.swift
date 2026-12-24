import SwiftUI
import AVFoundation
import AdSupport
import AppTrackingTransparency

enum TopViewAlert {
    case failedToGetCharacterInformation
    case failedToGetCharacterSelectionInformation
    case failedToGetCharactersResources
    case failedToSetCharacterImage
    case thisFeatureIsNotAvailableInYourRegion
    case thisCharacterCannotTalkYet
    case calendarNotAuthorized

    var message: String {
        switch self {
        case .failedToGetCharacterInformation:
            return String(localized: "error-failed-to-get-character-information")
        case .failedToGetCharacterSelectionInformation:
            return String(localized: "error-failed-to-get-character-selection-information")
        case .failedToGetCharactersResources:
            return String(localized: "error-failed-to-get-characters-resources")
        case .failedToSetCharacterImage:
            return String(localized: "error-failed-to-set-character-image")
        case .thisFeatureIsNotAvailableInYourRegion:
            return String(localized: "error-this-feature-is-not-available-in-your-region")
        case .thisCharacterCannotTalkYet:
            return String(localized: "error-this-character-cannot-talk-yet")
        case .calendarNotAuthorized:
            return String(localized: "error-calendar-not-authorized")
        }
    }
}

enum TopViewSheet: Identifiable {
    /// 話題のニュースとお知らせ（タブで切り替える）
    case news
    case characterList
    case alarmList
    case config
    /// プレミアムプラン（おしゃべりが尽きたときにすすめる）
    case subscription
    var id: Int {
        return hashValue
    }
}

/// トップに動くモデルで出すキャラ（見た目が 3D か Live2D のキャラ）。
struct TopModelChara: Equatable {
    let charaID: String
    let model: CharaModel
}

/// 電話ボタン・「今日の予定」ボタンで話すキャラ（fullScreenCover 用）。
struct TopConversationChara: Identifiable {
    let charaID: String
    var topic: ConversationTopic = .call
    var id: String { charaID }
}

@MainActor @Observable final class TopViewState {
    var charaImage = UIImage()
    /// キャラや見た目を読み直した回数。変わったら、読めなかったモデルももう一度試す
    var modelReloadCount = 0
    /// いまのキャラの名前（名札に出す）。まだ分からなければ nil
    var charaName: String?
    /// まだ読んでいないお知らせがある（ベルに点を付ける）
    var hasUnreadNews = false
    /// 3D・Live2D の見た目を選んでいれば、立ち絵の代わりにモデルで出す
    var modelChara: TopModelChara?
    var showingAlert = false
    var alert: TopViewAlert? {
        didSet {
            showingAlert = alert != nil
        }
    }
    /// 無料の人に「広告を見ると使えます」と聞いている機能
    var rewardedPrompt: RewardedFeature? {
        didSet {
            showingRewardedPrompt = rewardedPrompt != nil
        }
    }
    var showingRewardedPrompt = false
    /// 無料の1回を使い終えて、ホームに戻ったところで聞いている（見ても会話は始めず、今日を広告なしにするだけ）
    private(set) var isRewardedPromptAfterFreeUse = false
    let rewardedAd = RewardedAdPresenter()
    /// 広告を見たら始める会話
    private var pendingRewardedTopic: ConversationTopic?
    /// 無料の1回を使っている機能。会話の画面を閉じたら広告をすすめる
    private var freeUseFeature: RewardedFeature?
    var sheet: TopViewSheet?
    /// 電話ボタンで通話するキャラ。nil でなければ会話画面を出す。
    var conversationChara: TopConversationChara?
    var isPreparingCall = false
    /// 選んでいるキャラがアラーム専用（電話でお話しできない）。電話と「今日の予定」のボタンを出さない (#252)
    var isAlarmOnlyChara = false
    /// 今日のおしゃべりの残り (#376)。取れていなければ nil（そのときは止めない）
    var usage: UsageResponse?
    /// おしゃべりが尽きたときの案内を出している
    var showingUsageLimitPrompt = false
    /// 会話を始める前の残り。会話で使い切ったら、戻ったときに案内する
    var remainingCallsBeforeConversation: Int?
    /// 会話の前の年齢の確認を出している
    var showingAgeConfirmation = false
    private var ageConfirmationContinuation: CheckedContinuation<Bool, Never>?
    /// 会話とタップのセリフの言語（トップと設定のどちらでも変えられる）
    var conversationLanguage: ConversationLanguage = UserDefaultsRepository().getConversationLanguage() {
        didSet {
            userDefaultsRepository.setConversationLanguage(conversationLanguage)
        }
    }
    private let userDefaultsRepository: UserDefaultsRepository = UserDefaultsRepository()
    private let fileHandler: FileRepositoryProtocol = FileRepository()

    private let localCharaResourceUseCase = LocalCharaResourceUseCase()
    private let apiRepository = APIRepository()

    /// タップしたときのセリフ（吹き出しは tapLinePlayer.text）
    let tapLinePlayer = TapLinePlayer()

    /// 天気の地域（設定の「天気の地域」と同じ値。トップからも変えられる）
    var weatherRegion: WeatherRegion? = UserDefaultsRepository().getWeatherRegion()
    /// トップに出す今日の天気。地域を選んでいないか、取れなければ nil
    var todayWeather: TodayWeather?
    /// 天気を取った時刻（何度も取り直さないため）
    var weatherFetchedAt: Date?

    func onAppear() {
        // 通知の許可はチュートリアルの最後で、理由を説明してから求める（ここでは聞かない）。
        // 許可されていれば、プッシュの登録だけする
        Task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            if settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional {
                UIApplication.shared.registerForRemoteNotifications()
            }
        }

        // 設定の画面で変えたかもしれないので読み直す
        conversationLanguage = userDefaultsRepository.getConversationLanguage()
        Task { await refreshUsage() }
        checkUnreadNews()
        refreshWeather()

        guard let charaID = userDefaultsRepository.getCharaID() else {
            self.alert = .failedToGetCharacterSelectionInformation
            return
        }

        guard let resource = try? localCharaResourceUseCase.loadCharaResource(charaID: charaID) else {
            self.alert = .failedToGetCharactersResources
            return
        }
        // 古いリソース（会話できるかの記録がない）は出しておき、押したときのサーバの答えで判断する
        isAlarmOnlyChara = resource.supportsConversation == false
        loadCharaName(charaID: charaID, resource: resource)
        setModelChara(charaID: charaID, resource: resource)
        tapLinePlayer.load(charaID: charaID, language: conversationLanguage)
        setFirstCharaImage(charaID: charaID, resource: resource)
    }

    func newsButtonTapped() {
        sheet = .news
    }

    /// まだ読んでいないお知らせがあるか確かめる（ベルの点）
    func checkUnreadNews() {
        Task {
            guard let latest = try? await NewsRepository().fetchNews().map(\.registeredAt).max() else { return }
            let lastSeen = userDefaultsRepository.getLastSeenNewsAt() ?? .distantPast
            hasUnreadNews = latest > lastSeen
        }
    }

    /// 話題のニュースを、キャラに読んでもらう
    @MainActor
    func readTrendNews(_ news: [TrendNews]) async {
        // 読み上げのあとそのまま会話になるので、電話と同じく年齢の確認と残りを先に確かめる
        guard await confirmAgeIfNeeded(), await hasCallsLeft() else { return }
        if needsRewardedAd(for: .trendNews) {
            // 話題の画面（シート）が閉じきってから聞く
            try? await Task.sleep(for: .milliseconds(600))
        }
        await startWithRewardedAdIfNeeded(.trendNews, topic: .trendNews(news))
    }

    func characterListButtonTapped() {
        sheet = .characterList
    }

    func alarmButtonTapped() {
        guard Locale.current.region?.identifier != "CN" else {
            alert = .thisFeatureIsNotAvailableInYourRegion
            return
        }
        sheet = .alarmList
    }

    func configButtonTapped() {
        sheet = .config
    }

    /// 電話ボタン。選んでいるキャラが会話に対応していれば、そのキャラと通話する。
    @MainActor
    func callButtonTapped() async {
        guard await confirmAgeIfNeeded(), await hasCallsLeft() else { return }
        await startConversation(topic: .call)
    }

    /// 年齢の確認に答えた（閉じたら false）
    func ageConfirmationAnswered(_ agreed: Bool) {
        guard let continuation = ageConfirmationContinuation else { return }
        ageConfirmationContinuation = nil
        if agreed {
            AgeConfirmation.confirm()
        }
        showingAgeConfirmation = false
        continuation.resume(returning: agreed)
    }

    /// 会話の前に、まだなら年齢の確認を出して答えを待つ。チュートリアルで答えた人はそのまま
    private func confirmAgeIfNeeded() async -> Bool {
        guard !AgeConfirmation.isConfirmed else { return true }
        return await withCheckedContinuation { continuation in
            ageConfirmationContinuation = continuation
            showingAgeConfirmation = true
        }
    }

    /// 「今日の予定」ボタン。キャラが今日の予定を読み上げる（カレンダーの許可がなければ求める）。
    @MainActor
    func todayScheduleButtonTapped() async {
        guard await confirmAgeIfNeeded(), await hasCallsLeft() else { return }
        let calendarRepository = CalendarRepository()
        guard calendarRepository.isAuthorized else {
            if await calendarRepository.requestAccess() {
                await startWithRewardedAdIfNeeded(.todaySchedule, topic: .todaySchedule)
            } else if calendarRepository.hasConsent {
                // 同意したが iOS の許可がない。同意しなかったときは何も出さない
                alert = .calendarNotAuthorized
            }
            return
        }
        await startWithRewardedAdIfNeeded(.todaySchedule, topic: .todaySchedule)
    }

    // MARK: - リワード広告

    /// トップを開いたとき、無料の人のために広告を先に読んでおく
    func preloadRewardedAd() {
        guard !userDefaultsRepository.getEnablePremiumPlan() else { return }
        Task { await rewardedAd.load() }
    }

    /// 無料の人は、その日はじめて使うときに広告を見るか聞く。プレミアムの人と、今日もう見た人はそのまま始める。
    /// 無料の1回がある機能は、その日はじめては広告なしで始めて、ホームに戻ったら広告をすすめる
    private func startWithRewardedAdIfNeeded(_ feature: RewardedFeature, topic: ConversationTopic) async {
        guard needsRewardedAd(for: feature) else {
            await startConversation(topic: topic)
            return
        }
        if feature.allowsFreeFirstUse && userDefaultsRepository.getRewardedFreeUseDay(feature: feature.rawValue) != Self.today() {
            await startConversation(topic: topic)
            // 会話の画面を出せたときだけ、無料の1回を使ったことにする
            if conversationChara != nil {
                userDefaultsRepository.setRewardedFreeUseDay(feature: feature.rawValue, day: Self.today())
                freeUseFeature = feature
            }
            return
        }
        pendingRewardedTopic = topic
        isRewardedPromptAfterFreeUse = false
        rewardedPrompt = feature
    }

    /// 会話の画面を閉じてホームに戻った。無料の1回を使い終えたところなら、今日を広告なしにする広告をすすめる
    func conversationDismissed() {
        Task { await refreshUsageAfterConversation() }
        guard let feature = freeUseFeature else { return }
        freeUseFeature = nil
        guard needsRewardedAd(for: feature) else { return }
        isRewardedPromptAfterFreeUse = true
        rewardedPrompt = feature
    }

    /// 「広告を見る」を押した。最後まで見たら、その日は広告なしで使えるようにして始める。
    /// 無料の1回を使い終えたあとなら、始めずに今日を広告なしにするだけ
    func watchRewardedAd() {
        guard let feature = rewardedPrompt else { return }
        let topic = pendingRewardedTopic
        rewardedPrompt = nil
        pendingRewardedTopic = nil
        Task {
            guard await rewardedAd.present() else { return }
            userDefaultsRepository.setRewardedUnlockedDay(feature: feature.rawValue, day: Self.today())
            if let topic {
                await startConversation(topic: topic)
            }
        }
    }

    func cancelRewardedAd() {
        rewardedPrompt = nil
        pendingRewardedTopic = nil
    }

    private func needsRewardedAd(for feature: RewardedFeature) -> Bool {
        !userDefaultsRepository.getEnablePremiumPlan()
            && rewardedAd.isAvailable
            && userDefaultsRepository.getRewardedUnlockedDay(feature: feature.rawValue) != Self.today()
    }

    private static func today() -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    @MainActor
    private func startConversation(topic: ConversationTopic) async {
        guard !isPreparingCall else { return }
        guard let charaID = userDefaultsRepository.getCharaID() else {
            alert = .failedToGetCharacterSelectionInformation
            return
        }

        // どの入口から来ても、年齢の確認に答えていなければ会話を始めない（入口で聞いているので、ふつうはそのまま通る）
        guard await confirmAgeIfNeeded() else { return }
        isPreparingCall = true
        defer { isPreparingCall = false }
        do {
            let chara = try await apiRepository.fetchCharacter(charaID: charaID)
            guard chara.conversation != nil else {
                alert = .thisCharacterCannotTalkYet
                return
            }
            remainingCallsBeforeConversation = usage?.remainingCalls
            conversationChara = TopConversationChara(charaID: charaID, topic: topic)
        } catch {
            CharalarmLogger.error("キャラ情報の取得に失敗", error: error)
            alert = .failedToGetCharacterInformation
        }
    }

    /// キャラをタップした。タップのセリフがあれば今の日時に合うものを、なければ表情のボイスを流す
    func tapped() {
        guard let charaDomain = userDefaultsRepository.getCharaID() else {
            self.alert = .failedToGetCharacterSelectionInformation
            return
        }

        guard let resource = try? localCharaResourceUseCase.loadCharaResource(charaID: charaDomain) else {
            self.alert = .failedToGetCharactersResources
            return
        }

        if tapLinePlayer.hasLines(charaID: charaDomain) {
            tapLinePlayer.play(charaID: charaDomain, language: conversationLanguage)
            return
        }
        // 古いデータ: キャラを選んだときにボイスをダウンロードしてあるセリフ
        if let tapLines = resource.tapLines, !tapLines.isEmpty {
            tapLinePlayer.playDownloaded(charaID: charaDomain, lines: tapLines, language: conversationLanguage)
            return
        }

        guard let key = resource.expressions.keys.randomElement() else {
            return
        }

        setCharaImage(charaDomain: charaDomain, resource: resource, key: key)
        playCharaVoice(charaDomain: charaDomain, resource: resource, key: key)
    }

    func updateChara(charaID: String?) {
        guard let charaID = charaID else {
            alert = .failedToGetCharacterSelectionInformation
            return
        }

        guard let resource = try? localCharaResourceUseCase.loadCharaResource(charaID: charaID) else {
            alert = .failedToGetCharactersResources
            return
        }
        // 古いリソース（会話できるかの記録がない）は出しておき、押したときのサーバの答えで判断する
        isAlarmOnlyChara = resource.supportsConversation == false
        loadCharaName(charaID: charaID, resource: resource)
        setModelChara(charaID: charaID, resource: resource)
        tapLinePlayer.load(charaID: charaID, language: conversationLanguage)
        setFirstCharaImage(charaID: charaID, resource: resource)
    }

    /// ユーザーが選んだ見た目（なければ既定）が 3D・Live2D ならモデルで出す。
    /// イラストを選んでも画像がなければモデルにする。選んだモデルがなければ、ある方のモデルにする（Live2D を先に）
    private func setModelChara(charaID: String, resource: LocalCharaResource) {
        modelReloadCount += 1
        let models: [CharaAppearanceKind: CharaModel] = [
            .live2D: resource.live2DModelFileURL.map(CharaModel.live2D),
            .vrm: resource.modelFileURL.map(CharaModel.vrm)
        ].compactMapValues { $0 }
        guard !models.isEmpty else {
            modelChara = nil
            return
        }
        let preferred = userDefaultsRepository.getPreferredAppearance(charaID: charaID)
            ?? resource.defaultAppearance.flatMap(CharaAppearanceKind.init(rawValue:))
        let hasImage = resource.expressions.values.contains { !$0.imageFileNames.isEmpty }
        if preferred == .illustration && hasImage {
            modelChara = nil
        } else if let model = preferred.flatMap({ models[$0] }) ?? models[.live2D] ?? models[.vrm] {
            modelChara = TopModelChara(charaID: charaID, model: model)
        }
    }

    /// キャラを読み込んだときの立ち絵。3D・Live2D を読めなかったときにも出すので、画像のある表情から選ぶ。
    /// 画像が無ければ、前のキャラの絵を残さないようにプレースホルダーにする
    private func setFirstCharaImage(charaID: String, resource: LocalCharaResource) {
        charaImage = UIImage(resource: .characterPlaceholder)
        guard let key = resource.expressions.filter({ !$0.value.imageFileNames.isEmpty }).keys.randomElement() else {
            return
        }
        setCharaImage(charaDomain: charaID, resource: resource, key: key)
    }

    private func setCharaImage(charaDomain: String, resource: LocalCharaResource, key: String) {
        guard let imageName = resource.expressions[key]?.imageFileNames.randomElement() else {
            return
        }

        do {
            let data = try fileHandler.loadData(directoryName: charaDomain, fileName: imageName)
            guard let image = UIImage(data: data) else {
                alert = .failedToSetCharacterImage
                return
            }
            charaImage = image
        } catch {
            alert = .failedToSetCharacterImage
        }
    }

    private func playCharaVoice(charaDomain: String, resource: LocalCharaResource, key: String) {
        guard let voiceName = resource.expressions[key]?.voiceFileNames.randomElement() else {
            return
        }

        do {
            tapLinePlayer.playVoice(try fileHandler.loadData(directoryName: charaDomain, fileName: voiceName))
        } catch {
            CharalarmLogger.error("表情のボイスを読めませんでした", error: error)
        }
    }
}
