import SwiftUI

@MainActor @Observable final class ConfigViewState {
    var character: Chara?
    var showingAlert = false
    var alertMessage = ""
    var showingResetAlert = false
    var showingSubscriptionSheet = false
    var showingCharacterList = false
    /// マナーモードでも、ホームでタップしたときの声を出す
    var tapVoiceInSilentMode = UserDefaultsRepository().getTapVoiceInSilentMode() {
        didSet {
            UserDefaultsRepository().setTapVoiceInSilentMode(tapVoiceInSilentMode)
        }
    }
    /// 会話で今日の予定を使う。オンにするときにカレンダーの許可を求める
    private(set) var useCalendarInConversation = UserDefaultsRepository().getUseCalendarInConversation()
        && CalendarRepository().isAuthorized

    func setUseCalendarInConversation(_ use: Bool) {
        guard use else {
            useCalendarInConversation = false
            UserDefaultsRepository().setUseCalendarInConversation(false)
            return
        }
        Task { @MainActor in
            let calendarRepository = CalendarRepository()
            let granted = await calendarRepository.requestAccess()
            UserDefaultsRepository().setUseCalendarInConversation(granted)
            // 同意して予定を読めるようになったら、もう片方のスイッチも保存した値に合わせて出し直す
            reloadCalendarSettings()
            if !granted, calendarRepository.hasConsent {
                alertMessage = String(localized: "config-calendar-access-denied")
                showingAlert = true
            }
        }
    }

    /// 電話の最初に、キャラのほうから今日の予定に触れる。オンにするときにカレンダーの許可を求める
    private(set) var mentionScheduleOnCall = UserDefaultsRepository().getMentionScheduleOnCall()
        && CalendarRepository().isAuthorized

    func setMentionScheduleOnCall(_ mention: Bool) {
        guard mention else {
            mentionScheduleOnCall = false
            UserDefaultsRepository().setMentionScheduleOnCall(false)
            return
        }
        Task { @MainActor in
            let calendarRepository = CalendarRepository()
            let granted = await calendarRepository.requestAccess()
            UserDefaultsRepository().setMentionScheduleOnCall(granted)
            // 同意して予定を読めるようになったら、もう片方のスイッチも保存した値に合わせて出し直す
            reloadCalendarSettings()
            if !granted, calendarRepository.hasConsent {
                alertMessage = String(localized: "config-calendar-access-denied")
                showingAlert = true
            }
        }
    }

    /// カレンダーを使う 2 つのスイッチの表示を、保存した値と「予定を読めるか」から出し直す。
    /// 同意する前は、保存した値がオンでも予定は送らないのでオフと出す。同意したら（どの画面で同意しても）、
    /// 保存した値どおりに出さないと、オフに見えるのに予定を送ることになる
    func reloadCalendarSettings() {
        let userDefaultsRepository = UserDefaultsRepository()
        let isAuthorized = CalendarRepository().isAuthorized
        useCalendarInConversation = userDefaultsRepository.getUseCalendarInConversation() && isAuthorized
        mentionScheduleOnCall = userDefaultsRepository.getMentionScheduleOnCall() && isAuthorized
    }

    /// キャラと会話する言語。キャラが話せなければ、そのキャラの言語で会話する
    var conversationLanguage: ConversationLanguage = UserDefaultsRepository().getConversationLanguage() {
        didSet {
            UserDefaultsRepository().setConversationLanguage(conversationLanguage)
        }
    }

    /// 電話の最初に、キャラのほうから話題のニュースに触れる
    var mentionNewsOnCall = UserDefaultsRepository().getMentionNewsOnCall() {
        didSet {
            UserDefaultsRepository().setMentionNewsOnCall(mentionNewsOnCall)
        }
    }

    /// 電話の最初に天気を伝える地域。nil なら天気は話さない
    var weatherRegion: WeatherRegion? = UserDefaultsRepository().getWeatherRegion() {
        didSet {
            UserDefaultsRepository().setWeatherRegion(weatherRegion)
        }
    }

    /// キャラとの電話を自動で終える時間
    var callTimeLimit: CallTimeLimit = UserDefaultsRepository().getCallTimeLimit() {
        didSet {
            UserDefaultsRepository().setCallTimeLimit(callTimeLimit)
        }
    }

    private let keychainRepository: KeychainRepository = KeychainRepository()
    private let userDefaultsRepository = UserDefaultsRepository()
    private let appUseCase = AppUseCase()
    private let apiRepository = APIRepository()
    private let authUseCase = AuthUseCase()

    /// 広告を出すか（プレミアムでない）。端末に置いたプレミアムの状態は変わっても画面が気づかないので、
    /// 画面を出したときと、購入の画面を閉じたときに読み直す (#376)
    private(set) var isShowingADs = !UserDefaultsRepository().getEnablePremiumPlan()

    func reloadPremiumPlan() {
        isShowingADs = !userDefaultsRepository.getEnablePremiumPlan()
    }

    /// プレミアムかどうかの表示
    var premiumStatus: String {
        String(localized: isShowingADs ? "config-premium-status-free" : "config-premium-status-active")
    }

    /// 今のキャラの名前。記録がなければ出さない
    private(set) var charaName: String?

    func reloadCharaName() {
        charaName = (try? LocalCharaResourceUseCase().loadCharaResource(charaID: charaDomain))?.name
    }

    var versionString: String {
        return getVersion()
    }

    var charaDomain: String {
        return userDefaultsRepository.getCharaID() ?? ""
    }

    func subscriptionButtonTapped() {
        showingSubscriptionSheet = true
    }

    func resetButtonTapped() {
        showingResetAlert = true
    }

    func withdraw() {
        guard let userID = keychainRepository.getUserID(),
              let authToken = keychainRepository.getAuthToken() else {
            self.alertMessage = String(localized: "error-failed-to-get-authentication-information")
            self.showingAlert = true
            return
        }

        Task { @MainActor in
            do {
                try await authUseCase.withdraw(userID: userID, authToken: authToken)
            } catch {
                authUseCase.reset()
            }
            NotificationCenter.default.post(name: NSNotification.didReset, object: self, userInfo: nil)
        }
    }

    private func getVersion() -> String {
        return "\(appUseCase.appVersion)(\(appUseCase.appBuild))"
    }
}
