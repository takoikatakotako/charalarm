import SwiftUI
import AdSupport
import AppTrackingTransparency

@MainActor @Observable final class TutorialAcceptPrivacyPolicyViewState {
    var accountCreated = false
    var creatingAccount = false
    var showingAlert = false
    var alertMessage = ""
    /// 「13歳以上です」にチェックした
    var isAgeConfirmed = false

    private let userID = UUID()
    private let authToken = UUID()
    private let keychainRepository: KeychainRepository = KeychainRepository()
    private let apiRepository = APIRepository()

    func signUp() {
        guard !creatingAccount, isAgeConfirmed else {
            return
        }

        creatingAccount = true

        let optionalPushToken: String? = Variables.shared.pushToken.isEmpty ? nil : Variables.shared.pushToken
        let optionalVoIPPushToken: String? = Variables.shared.voipPushToken.isEmpty ? nil : Variables.shared.voipPushToken

        Task { @MainActor in
            // ここでユーザー登録してトークンを設定する
            do {
                // SignUp
                try await apiRepository.postUserSignup(request: UserSignUpRequest(userID: userID.uuidString, authToken: authToken.uuidString, platform: "iOS"))

                // Set KeyChain
                try keychainRepository.setUserID(userID: userID)
                try keychainRepository.setAuthToken(authToken: authToken)

                // 課金（RevenueCat）もこのユーザー ID にそろえる
                await SubscriptionRepository().logIn(userID: userID.uuidString)

                // Set Push Token
                if let token = optionalPushToken {
                    let pushToken = PushTokenRequest(pushToken: token)
                    try await apiRepository.postPushTokenAddPushToken(userID: userID.uuidString, authToken: authToken.uuidString, pushToken: pushToken)
                }

                // Set VoIP Push Token
                if let token = optionalVoIPPushToken {
                    let voipPushToken = PushTokenRequest(pushToken: token)
                    try await apiRepository.postPushTokenAddVoIPPushToken(userID: userID.uuidString, authToken: authToken.uuidString, pushToken: voipPushToken)
                }

                AgeConfirmation.confirm()
                accountCreated = true
            } catch {
                alertMessage = String(localized: "tutorial-failed-to-save-user-information")
                showingAlert = true
            }
            creatingAccount = false
        }
    }

    private func trackingAuthorizationNotDetermined() -> Bool {
        switch ATTrackingManager.trackingAuthorizationStatus {
        case .authorized:
            return false
        case .denied:
            return false
        case .restricted:
            return false
        case .notDetermined:
            return true
        @unknown default:
            return false
        }
    }
}
