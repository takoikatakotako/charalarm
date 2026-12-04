package service

import (
	"errors"
	"log/slog"
	"time"

	"github.com/takoikatakotako/charalarm/common"
	"github.com/takoikatakotako/charalarm/infrastructure"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
)

// 1日の区切り (日本時間)
var usageLocation = time.FixedZone("Asia/Tokyo", 9*60*60)

// 古い日の使用量を消すまでの時間
const usageRetention = 48 * time.Hour

// UsageLimit は毎日もらえる「おしゃべり」の量 (#376)。費用が膨らみすぎないようにする。
// ユーザーには「電話○回ぶん」で見せ、中では /chat の回数と読み上げの文字数で数える (電話 1 回 = CallChat 回・CallTTSChars 文字)。
// 繰り越さない。毎日 (日本時間の 0 時に) 戻る。
//   - 無料: DailyCalls 回ぶん。プレミアム: PremiumDailyCalls 回ぶん
//   - はじめての人 (登録から NewUserDays 日): NewUserMultiplier 倍
//   - 広告を見ると AdRewardCalls 回ぶん増える (1 日 MaxAdRewards 回まで)
type UsageLimit struct {
	AWS infrastructure.AWS
	// DailyCalls は無料の人が 1 日に話せる電話の回数。0 なら数えない
	DailyCalls int
	// PremiumDailyCalls はプレミアムの人が 1 日に話せる電話の回数
	PremiumDailyCalls int
	// CallChat・CallTTSChars は電話 1 回ぶんの /chat の回数と読み上げの文字数
	CallChat     int
	CallTTSChars int
	// NewUserDays・NewUserMultiplier ははじめての人の量を増やす日数と倍率
	NewUserDays       int
	NewUserMultiplier int
	// AdRewardCalls・MaxAdRewards は広告 1 回で増える電話の回数と、1 日に広告で増やせる回数
	AdRewardCalls int
	MaxAdRewards  int
}

// UsageStatus は今日のおしゃべりの残り。
type UsageStatus struct {
	// RemainingCalls は今日あと何回くらい電話できるか
	RemainingCalls int
	// DailyCalls は今日もらった回数 (広告で増やした分を含む)
	DailyCalls int
	// AdRewardsRemaining は今日あと何回、広告で増やせるか (プレミアムは 0)
	AdRewardsRemaining int
	// AdRewardCalls は広告 1 回で増える回数
	AdRewardCalls int
}

// ErrUsageLimitExceeded は今日の上限を超えた。
var ErrUsageLimitExceeded = errors.New(common.ErrorUsageLimitExceeded)

func (l *UsageLimit) enabled() bool {
	return l != nil && l.DailyCalls > 0 && l.CallChat > 0 && l.CallTTSChars > 0
}

func usageKey(userID string, now time.Time) string {
	return userID + "#" + now.In(usageLocation).Format("2006-01-02")
}

// dailyCalls は今日もらえる電話の回数 (広告で増やした分を含む)。
func (l *UsageLimit) dailyCalls(user database.User, usage database.Usage, now time.Time) int {
	calls := l.DailyCalls
	if user.PremiumPlan && l.PremiumDailyCalls > 0 {
		calls = l.PremiumDailyCalls
	}
	if l.isNewUser(user, now) && l.NewUserMultiplier > 1 {
		calls *= l.NewUserMultiplier
	}
	return calls + usage.AdRewards*l.AdRewardCalls
}

// isNewUser は登録から NewUserDays 日たっていないか。登録日が分からなければ、はじめての人として扱わない
func (l *UsageLimit) isNewUser(user database.User, now time.Time) bool {
	if l.NewUserDays <= 0 {
		return false
	}
	createdAt, err := time.Parse(time.RFC3339, user.CreatedAt)
	if err != nil {
		return false
	}
	return now.Sub(createdAt) < time.Duration(l.NewUserDays)*24*time.Hour
}

// Use は今日の使用量を足し、上限を超えたら ErrUsageLimitExceeded を返す。
// 数えられなかったとき (テーブルがないなど) は、電話が止まらないよう通す。
func (l *UsageLimit) Use(user database.User, chat int, ttsChars int, now time.Time) error {
	if !l.enabled() {
		return nil
	}
	usage, err := l.AWS.AddUsage(usageKey(user.UserID, now), chat, ttsChars, now.Add(usageRetention).Unix())
	if err != nil {
		slog.Error("usage count failed", slog.String("error", err.Error()))
		return nil
	}

	calls := l.dailyCalls(user, usage, now)
	// このリクエストで増やした方の上限だけを見る (読み上げが上限でも会話は続けられる)
	if (chat > 0 && exceeded(usage.Chat, calls*l.CallChat)) || (ttsChars > 0 && exceeded(usage.TTSChars, calls*l.CallTTSChars)) {
		slog.Warn("usage limit exceeded",
			slog.Int("chat", usage.Chat), slog.Int("tts_chars", usage.TTSChars), slog.Bool("premium", user.PremiumPlan))
		return ErrUsageLimitExceeded
	}
	return nil
}

// Status は今日のおしゃべりの残りを返す。数えていなければ nil。
func (l *UsageLimit) Status(user database.User, now time.Time) (*UsageStatus, error) {
	if !l.enabled() {
		return nil, nil
	}
	usage, err := l.AWS.GetUsage(usageKey(user.UserID, now))
	if err != nil {
		return nil, err
	}
	return l.status(user, usage, now), nil
}

func (l *UsageLimit) status(user database.User, usage database.Usage, now time.Time) *UsageStatus {
	calls := l.dailyCalls(user, usage, now)
	// 会話と読み上げのうち、先に尽きる方で数える。途中まで使った電話は数えない (切り捨て)
	remaining := min((calls*l.CallChat-usage.Chat)/l.CallChat, (calls*l.CallTTSChars-usage.TTSChars)/l.CallTTSChars)
	adRewardsRemaining := 0
	if !user.PremiumPlan {
		adRewardsRemaining = max(0, l.MaxAdRewards-usage.AdRewards)
	}
	return &UsageStatus{
		RemainingCalls:     max(0, remaining),
		DailyCalls:         calls,
		AdRewardsRemaining: adRewardsRemaining,
		AdRewardCalls:      l.AdRewardCalls,
	}
}

// RewardOnce は広告の知らせ (transactionID) をはじめて受けたときだけ、今日のおしゃべりを増やす。
// 同じ知らせ・今日もう MaxAdRewards 回増やした・プレミアムのときは false。
func (l *UsageLimit) RewardOnce(user database.User, transactionID string, now time.Time) (bool, error) {
	if !l.enabled() || l.AdRewardCalls <= 0 || user.PremiumPlan {
		return false, nil
	}
	return l.AWS.AddAdRewardOnce("admob#"+transactionID, usageKey(user.UserID, now), l.MaxAdRewards, now.Add(usageRetention).Unix())
}

// Reward は広告を見た人の今日のおしゃべりを増やす。今日もう MaxAdRewards 回増やしていたら false。
func (l *UsageLimit) Reward(user database.User, now time.Time) (bool, error) {
	if !l.enabled() || l.AdRewardCalls <= 0 || user.PremiumPlan {
		return false, nil
	}
	return l.AWS.AddAdReward(usageKey(user.UserID, now), l.MaxAdRewards, now.Add(usageRetention).Unix())
}

func exceeded(used int, limit int) bool {
	return limit > 0 && used > limit
}
