import Foundation

/// backend `/usage` のレスポンス。今日のおしゃべりの残り (#376)
struct UsageResponse: Response, Equatable {
    /// 数えている環境か。false なら残りは気にしなくてよい
    let limited: Bool
    /// 今日あと何回くらい電話できるか
    let remainingCalls: Int
    /// 今日もらった回数（広告で増やした分を含む）
    let dailyCalls: Int
    /// 今日あと何回、広告で増やせるか（プレミアムは 0）
    let adRewardsRemaining: Int
    /// 広告 1 回で増える回数
    let adRewardCalls: Int

    /// おしゃべりが残っていない
    var isEmpty: Bool {
        limited && remainingCalls <= 0
    }
}
