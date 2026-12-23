import Foundation

@MainActor @Observable final class AlarmListViewState {
    var alarms: [Alarm] = []
    var sheet: AlarmListViewSheetItem?
    var showingAlert = false
    var alertMessage: String? {
        didSet {
            showingAlert = alertMessage != nil
        }
    }
    var showingIndicator: Bool = true
    /// 無料の人が2つ目のアラームを作ろうとしたときの、プレミアムプランの案内 (#376)
    var showingPremiumPrompt = false
    var showingSubscription = false

    private let apiRepository = APIRepository()
    private let keychainRepository: KeychainRepository = KeychainRepository()
    private let userDefaultsRepository: UserDefaultsRepository = UserDefaultsRepository()

    /// 広告を出すか（プレミアムでない）。画面を出したときに読み直す（購入したあとに古いまま出さない）(#376)
    private(set) var isShowingADs = !UserDefaultsRepository().getEnablePremiumPlan()

    /// 作れるアラームの数。無料は1つ、プレミアムは3つまで。変えるときはサーバの MaxUsersAlarm と文言もそろえる
    static let maxFreeAlarms = 1
    static let maxPremiumAlarms = 3

    func addAlarmButtonTapped() {
        let isPremium = userDefaultsRepository.getEnablePremiumPlan()
        if alarms.count < (isPremium ? Self.maxPremiumAlarms : Self.maxFreeAlarms) {
            sheet = .alarmDetailForCreate
        } else if isPremium {
            alertMessage = String(localized: "alarm-premium-limit-reached")
        } else {
            showingPremiumPrompt = true
        }
    }

    func premiumButtonTapped() {
        showingSubscription = true
    }

    /// 購入の画面を閉じたら、プレミアムの状態を読み直す（購入したらすぐに広告を消す）
    func subscriptionDismissed() {
        isShowingADs = !userDefaultsRepository.getEnablePremiumPlan()
    }

    func createNewAlarm() -> Alarm {
        let alarmID = UUID()
        let date = Date()
        let name = String(localized: "alarm-new-alarm")
        let calendar = Calendar(identifier: .gregorian)
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        let timeDifference = Decimal(TimeZone.current.secondsFromGMT(for: date) / 60 / 60)
        let enable = true

        return Alarm(
            alarmID: alarmID,
            type: .IOS_VOIP_PUSH_NOTIFICATION,
            enable: enable,
            name: name,
            hour: hour,
            minute: minute,
            timeDifference: timeDifference,
            charaName: "",
            charaID: "",
            voiceFileName: "",
            sunday: true,
            monday: true,
            tuesday: true,
            wednesday: true,
            thursday: true,
            friday: true,
            saturday: true,
            // 新しいアラームの電話の設定は、今のアプリ共通の設定から始める
            call: .appDefault
        )
    }

    func onAppear() {
        isShowingADs = !userDefaultsRepository.getEnablePremiumPlan()
        Task { @MainActor in
            showingIndicator = true
            guard let userID = keychainRepository.getUserID(),
                  let authToken = keychainRepository.getAuthToken() else {
                    alertMessage = String(localized: "error-failed-to-get-authentication-information")
                return
            }

            // Fetch Alarm
            do {
                let alarms = try await apiRepository.fetchAlarms(userID: userID, authToken: authToken)
                self.showingIndicator = false
                self.alarms = alarms.map { $0.toAlarm() }
            } catch {
                self.alertMessage = String(localized: "alarm-failed-to-get-the-alarm-list")
            }

            // Set VoIP Push
            do {
                let pushToken = PushTokenRequest(pushToken: Variables.shared.voipPushToken)
                try await apiRepository.postPushTokenAddVoIPPushToken(userID: userID, authToken: authToken, pushToken: pushToken)
            } catch {
                CharalarmLogger.error("failed to register VoIP push token, file: \(#file), line: \(#line)", error: error)
            }
        }
    }

    func fetchAlarms() {
        Task { @MainActor in
            showingIndicator = true
            guard let userID = keychainRepository.getUserID(),
                  let authToken = keychainRepository.getAuthToken() else {
                    alertMessage = String(localized: "error-failed-to-get-authentication-information")
                return
            }

            do {
                let alarms = try await apiRepository.fetchAlarms(userID: userID, authToken: authToken)
                self.showingIndicator = false
                self.alarms = alarms.map { $0.toAlarm() }
            } catch {
                self.alertMessage = String(localized: "alarm-failed-to-get-the-alarm-list")
            }
        }
    }

    func updateAlarmEnable(alarmId: UUID, isEnable: Bool) {
        guard let userID = keychainRepository.getUserID(),
              let authToken = keychainRepository.getAuthToken() else {
            alertMessage = String(localized: "error-failed-to-get-authentication-information")
            return
        }

        guard let index = alarms.firstIndex(where: { $0.alarmID == alarmId }) else {
            return
        }

        alarms[index].enable = isEnable
        let alarm = alarms[index]
        guard let userUUID = UUID(uuidString: userID) else {
            alertMessage = String(localized: "error-failed-to-get-authentication-information")
            return
        }
        Task { @MainActor in
            do {
                let requestBody = AlarmEditRequest(alarm: alarm.toAlarmRequest(userID: userUUID))
                try await apiRepository.editAlarm(userID: userID, authToken: authToken, requestBody: requestBody)
            } catch {
                alertMessage = String(localized: "alarm-failed-to-edit-the-alarm")
            }
        }
    }

    func editAlarm(alarm: Alarm) {
        sheet = .alarmDetailForEdit(alarm)
    }
}
