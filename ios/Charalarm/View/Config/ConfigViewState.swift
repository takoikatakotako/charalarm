import SwiftUI

@MainActor @Observable final class ConfigViewState {
    var character: Chara?
    var showingAlert = false
    var alertMessage = ""
    var showingResetAlert = false
    var showingSubscriptionSheet = false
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
            let granted = await CalendarRepository().requestAccess()
            useCalendarInConversation = granted
            UserDefaultsRepository().setUseCalendarInConversation(granted)
            if !granted {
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
            let granted = await CalendarRepository().requestAccess()
            mentionScheduleOnCall = granted
            UserDefaultsRepository().setMentionScheduleOnCall(granted)
            if !granted {
                alertMessage = String(localized: "config-calendar-access-denied")
                showingAlert = true
            }
        }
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

    var isShowingADs: Bool {
        if userDefaultsRepository.getEnablePremiumPlan() {
            return false
        } else {
            return true
        }
    }

    var versionString: String {
        return getVersion()
    }

    /// プレミアムプランの加入状況（端末に記録しているもの。広告の有無もこれで決まる）
    var premiumPlanStatus: String {
        return userDefaultsRepository.getEnablePremiumPlan()
            ? String(localized: "config-premium-plan-subscribed")
            : String(localized: "config-premium-plan-not-subscribed")
    }

    /// デバッグの項目を出すか。Debug ビルドでは常に出し、Release ビルドではバージョンを 5 回タップすると出す
    #if DEBUG
    private(set) var isShowingDebug = true
    #else
    private(set) var isShowingDebug = false
    #endif
    private var versionTapCount = 0

    func versionTapped() {
        versionTapCount += 1
        if versionTapCount >= 5 {
            isShowingDebug = true
        }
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
