package response

// Usage は /usage のレスポンス。今日のおしゃべりの残り (#376)。
type Usage struct {
	// Limited は数えている環境か。false なら残りは気にしなくてよい
	Limited bool `json:"limited"`
	// RemainingCalls は今日あと何回くらい電話できるか
	RemainingCalls int `json:"remainingCalls"`
	// DailyCalls は今日もらった回数 (広告で増やした分を含む)
	DailyCalls int `json:"dailyCalls"`
	// AdRewardsRemaining は今日あと何回、広告で増やせるか (プレミアムは 0)
	AdRewardsRemaining int `json:"adRewardsRemaining"`
	// AdRewardCalls は広告 1 回で増える回数
	AdRewardCalls int `json:"adRewardCalls"`
}
