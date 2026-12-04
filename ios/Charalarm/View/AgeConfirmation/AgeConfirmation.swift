import Foundation

/// 年齢の確認。キャラとの会話（生成 AI）は 13 歳以上、18 歳未満は保護者の同意を得て使う。
/// 自己申告のチェックで確かめる。新しく使う人はチュートリアルの同意画面で、
/// 今のユーザーは、はじめて会話するときに一度だけ答える（アラームは確認なしで使える）。
enum AgeConfirmation {
    /// 確認の版。対象の年齢や文を変えたら上げる（もう一度答えてもらう）
    static let currentVersion = 1

    static var isConfirmed: Bool {
        UserDefaultsRepository().getAgeConfirmationVersion() >= currentVersion
    }

    static func confirm() {
        UserDefaultsRepository().setAgeConfirmationVersion(currentVersion)
    }
}
