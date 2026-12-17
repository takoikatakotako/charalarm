import SwiftUI

@MainActor @Observable final class UserInfoViewState {
    private var tapCount: Int = 0
    var userInfo: UserInfo?
    /// ユーザー ID をコピーしたか（ボタンの表示を変える）
    private(set) var didCopyUserID = false
    var showingAlert = false
    var alertMessage: String? {
        didSet {
            showingAlert = alertMessage != nil
        }
    }

    private let apiRepository = APIRepository()
    private let keychainRepository = KeychainRepository()
    private let userDefaultsRepository = UserDefaultsRepository()

    var showHidenInfos: Bool {
        return tapCount > 4
    }

    var userID: String {
        return keychainRepository.getUserID() ?? "Not Found..."
    }

    var premiumPlan: String {
        guard let premiumPlan = userInfo?.premiumPlan else {
            return "–"
        }
        return Self.premiumStatus(premiumPlan)
    }

    /// 調べるときに使う詳しい情報（認証の値は、セキュリティのために頭だけ出す）
    var hiddenInfos: [(title: String, value: String)] {
        let platformInfo = userInfo?.iOSPlatformInfo
        return [
            ("AuthToken", keychainRepository.getAuthToken().map { $0.prefix(3) + "***-****-****-****-****************" } ?? "Not Found..."),
            ("PushToken", Self.text(platformInfo?.pushToken)),
            ("PushTokenEndpoint", Self.text(platformInfo?.pushTokenSNSEndpoint)),
            ("VoIPPushToken", Self.text(platformInfo?.voIPPushToken)),
            ("VoIPPushTokenEndpoint", Self.text(platformInfo?.voIPPushTokenSNSEndpoint)),
            ("PremiumPlan@UserDefaults", Self.premiumStatus(userDefaultsRepository.getEnablePremiumPlan()))
        ]
    }

    private static func premiumStatus(_ isPremium: Bool) -> String {
        String(localized: isPremium ? "config-premium-status-active" : "config-premium-status-free")
    }

    private static func text(_ value: String?) -> String {
        guard let value else { return "Loading" }
        return value.isEmpty ? "empty" : value
    }

    func copyUserID() {
        UIPasteboard.general.string = userID
        didCopyUserID = true
    }

    func fetchUserInfo() {
        Task { @MainActor in
            guard let userID = keychainRepository.getUserID(),
                  let authToken = keychainRepository.getAuthToken() else {
                alertMessage = String(localized: "error-failed-to-get-authentication-information")
                return
            }

            do {
                userInfo = try await apiRepository.getUserInfo(userID: userID, authToken: authToken)
            } catch {
                alertMessage = String(localized: "user-info-failed")
            }
        }
    }

    func tapHidenButton() {
        tapCount += 1
    }
}
