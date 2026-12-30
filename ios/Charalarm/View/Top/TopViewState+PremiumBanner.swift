import Foundation

/// 無料の人にホームで出す「プレミアムプランについて」のバナー
extension TopViewState {
    /// プレミアムの状態を読み直す。購入したかもしれないので、画面を出したときとシートを閉じたときに呼ぶ
    func reloadPremiumBanner() {
        showsPremiumBanner = !UserDefaultsRepository().getEnablePremiumPlan()
    }

    /// バナーのひとこと。声がプレミアムで変わらないキャラ（端末の VOICEVOX で話すなど）では、声のことは書かない
    var premiumBannerMessage: String {
        guard hasPremiumVoice, let charaName else { return String(localized: "premium-banner-message") }
        return String(format: String(localized: "premium-banner-voice-message"), charaName)
    }
}
