import SwiftUI

@MainActor @Observable final class DebugViewState {
    var userInfo: UserInfo?
    var showingAlert = false
    var alertMessage: String? {
        didSet {
            showingAlert = alertMessage != nil
        }
    }

    private let apiRepository = APIRepository()
    private let keychainRepository = KeychainRepository()
    private let userDefaultsRepository = UserDefaultsRepository()

    var userID: String {
        return keychainRepository.getUserID() ?? "Not Found..."
    }

    var authToken: String {
        if let authToken = keychainRepository.getAuthToken() {
            // セキュリティのために全て表示しない
            return String(authToken.prefix(3)) + "***-****-****-****-****************"
        } else {
            return "Not Found..."
        }
    }

    /// サーバに記録されているプレミアムプラン
    var premiumPlanAtServer: String {
        guard let premiumPlan = userInfo?.premiumPlan else {
            return "Loading"
        }
        return premiumPlan ? "有効" : "無効"
    }

    /// 端末に記録されているプレミアムプラン（広告や上限はこちらを見る）
    var premiumPlanAtUserDefaults: String {
        return userDefaultsRepository.getEnablePremiumPlan() ? "有効" : "無効"
    }

    var pushTokenSNSEndpoint: String {
        return userInfo?.iOSPlatformInfo.pushTokenSNSEndpoint ?? "Loading"
    }

    var voIPPushTokenSNSEndpoint: String {
        return userInfo?.iOSPlatformInfo.voIPPushTokenSNSEndpoint ?? "Loading"
    }

    func fetchUserInfo() {
        Task { @MainActor in
            guard let userID = keychainRepository.getUserID(),
                  let authToken = keychainRepository.getAuthToken() else {
                alertMessage = "認証情報の取得に失敗しました"
                return
            }

            do {
                userInfo = try await apiRepository.getUserInfo(userID: userID, authToken: authToken)
            } catch {
                alertMessage = "ユーザー情報の取得に失敗しました"
            }
        }
    }
}
