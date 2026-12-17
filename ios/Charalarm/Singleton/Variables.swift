import Foundation

class Variables {
    static let shared = Variables()

    private init() {}

    // APIのエンドポイント
    static var apiEndpoint: String {
        return Bundle.main.infoDictionary?["API_ENDPOINT"] as? String ?? ""
    }
    private(set) var apiEndpoint: String = ""
    func setApiEndpoint(_ endpoint: String) {
        self.apiEndpoint = endpoint
    }

    // リソースのエンドポイント
    static var resourceEndpoint: String {
        return Bundle.main.infoDictionary?["RESOURCE_ENDPOINT"] as? String ?? ""
    }
    private(set) var resourceEndpoint: String = ""
    func setResourceEndpoint(_ endpoint: String) {
        self.resourceEndpoint = endpoint
    }

    // 話題のニュースを、作ってから何時間まで出すか。開発・ステージングは週に 1 回しか作らないので長くしている
    static var trendNewsMaxAgeHours: Double {
        return Double(Bundle.main.infoDictionary?["TREND_NEWS_MAX_AGE_HOURS"] as? String ?? "") ?? 24
    }

    // AdmobのユニットID: AlarmList
    static var admobAlarmListUnitID: String {
        return Bundle.main.infoDictionary?["ADMOB_ALARM_LIST"] as? String ?? ""
    }
    private(set) var admobAlarmListUnitID: String = ""
    func setAdmobAlarmListUnitID(_ unitID: String) {
        self.admobAlarmListUnitID = unitID
    }

    // AdmobのユニットID: Config
    static var admobConfigUnitID: String {
        return Bundle.main.infoDictionary?["ADMOB_CONFIG"] as? String ?? ""
    }
    private(set) var admobConfigUnitID: String = ""
    func setAdmobilConfigUnitID(_ unitID: String) {
        self.admobConfigUnitID = unitID
    }

    // AdmobのユニットID: リワード広告（空なら広告を出さずに使える）
    static var admobRewardedUnitID: String {
        return Bundle.main.infoDictionary?["ADMOB_REWARDED"] as? String ?? ""
    }

    // サブスクのIDを取得
    static var subscriptionProductID: String {
        return Bundle.main.infoDictionary?["SUBSCRIPTION_PRODUCT_ID"] as? String ?? ""
    }
    private(set) var subscriptionProductID: String = ""
    func setSubscriptionProductID(_ productID: String) {
        self.subscriptionProductID = productID
    }

    // RevenueCat の Public API キー（空なら課金は使えない）
    static var revenueCatAPIKey: String {
        return Bundle.main.infoDictionary?["REVENUECAT_API_KEY"] as? String ?? ""
    }

    // Push Token
    private(set) var pushToken: String = ""
    func setPushToken(_ pushToken: String) {
        self.pushToken = pushToken
    }

    // VoIP Push Token
    private(set) var voipPushToken: String = ""
    func setVoipPushToken(_ voipPushToken: String) {
        self.voipPushToken = voipPushToken
    }
}
