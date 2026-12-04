package service

import (
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"errors"
	"fmt"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"github.com/takoikatakotako/charalarm/infrastructure"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
)

func testUsageLimit() *UsageLimit {
	return &UsageLimit{
		DailyCalls: 3, PremiumDailyCalls: 10, CallChat: 6, CallTTSChars: 400,
		NewUserDays: 7, NewUserMultiplier: 2, AdRewardCalls: 1, MaxAdRewards: 3,
	}
}

func TestUsageStatus(t *testing.T) {
	l := testUsageLimit()
	now := time.Date(2026, 12, 5, 9, 0, 0, 0, usageLocation)
	old := database.User{CreatedAt: now.AddDate(0, -1, 0).Format(time.RFC3339)}

	t.Run("無料は 3 回、使ったぶん減る。途中まで使った電話は数えない", func(t *testing.T) {
		assert.Equal(t, &UsageStatus{RemainingCalls: 3, DailyCalls: 3, AdRewardsRemaining: 3, AdRewardCalls: 1}, l.status(old, database.Usage{}, now))
		assert.Equal(t, 2, l.status(old, database.Usage{Chat: 6, TTSChars: 300}, now).RemainingCalls)
		assert.Equal(t, 1, l.status(old, database.Usage{Chat: 7, TTSChars: 300}, now).RemainingCalls)
		// 読み上げが先に尽きたら、そちらで数える
		assert.Equal(t, 0, l.status(old, database.Usage{Chat: 1, TTSChars: 1200}, now).RemainingCalls)
	})

	t.Run("広告を見たぶん増え、増やせる残りが減る", func(t *testing.T) {
		status := l.status(old, database.Usage{Chat: 18, TTSChars: 1200, AdRewards: 2}, now)
		assert.Equal(t, 2, status.RemainingCalls)
		assert.Equal(t, 5, status.DailyCalls)
		assert.Equal(t, 1, status.AdRewardsRemaining)
	})

	t.Run("プレミアムは 10 回で、広告では増やさない", func(t *testing.T) {
		premium := old
		premium.PremiumPlan = true
		assert.Equal(t, &UsageStatus{RemainingCalls: 10, DailyCalls: 10, AdRewardsRemaining: 0, AdRewardCalls: 1}, l.status(premium, database.Usage{}, now))
	})

	t.Run("はじめての 7 日は 2 倍", func(t *testing.T) {
		newUser := database.User{CreatedAt: now.AddDate(0, 0, -3).Format(time.RFC3339)}
		assert.Equal(t, 6, l.status(newUser, database.Usage{}, now).DailyCalls)
		eightDays := database.User{CreatedAt: now.AddDate(0, 0, -8).Format(time.RFC3339)}
		assert.Equal(t, 3, l.status(eightDays, database.Usage{}, now).DailyCalls)
		// 登録日が分からなければ、ふつうの量
		assert.Equal(t, 3, l.status(database.User{}, database.Usage{}, now).DailyCalls)
	})
}

type testAdMobKeys struct {
	keys map[string]*ecdsa.PublicKey
}

func (k testAdMobKeys) Key(_ context.Context, keyID string) (*ecdsa.PublicKey, error) {
	key, ok := k.keys[keyID]
	if !ok {
		return nil, errors.New("unknown key")
	}
	return key, nil
}

// signAdMobQuery は AdMob と同じ形 (signature より前に署名して、signature と key_id を後ろに付ける) にする
func signAdMobQuery(t *testing.T, key *ecdsa.PrivateKey, message string) string {
	t.Helper()
	digest := sha256.Sum256([]byte(message))
	signature, err := ecdsa.SignASN1(rand.Reader, key, digest[:])
	require.NoError(t, err)
	return message + "&signature=" + base64.RawURLEncoding.EncodeToString(signature) + "&key_id=1234"
}

func TestVerifyAdMobCallback(t *testing.T) {
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	require.NoError(t, err)
	keys := testAdMobKeys{keys: map[string]*ecdsa.PublicKey{"1234": &key.PublicKey}}
	message := "ad_network=5450213213286189855&ad_unit=1234567890&custom_data=conversation&reward_amount=1&reward_item=Reward&timestamp=1765000000000&transaction_id=tx1&user_id=u1"

	params, err := verifyAdMobCallback(context.Background(), keys, signAdMobQuery(t, key, message))
	require.NoError(t, err)
	assert.Equal(t, "conversation", params.Get("custom_data"))

	// 中身を書き換えたら通らない
	tampered := signAdMobQuery(t, key, message)
	tampered = "ad_network=1" + tampered[len("ad_network=5450213213286189855"):]
	_, err = verifyAdMobCallback(context.Background(), keys, tampered)
	assert.ErrorIs(t, err, ErrAdRewardInvalid)

	// 署名した部分に無い項目を後ろに足しても、使わない (ふつうの広告の知らせを、おしゃべりの報酬にさせない)
	unsignedMessage := "ad_network=1&ad_unit=2&reward_amount=1&reward_item=Reward&timestamp=1765000000000&transaction_id=tx2"
	appended := signAdMobQuery(t, key, unsignedMessage) + "&custom_data=conversation&user_id=" + "u2"
	params, err = verifyAdMobCallback(context.Background(), keys, appended)
	require.NoError(t, err)
	assert.Empty(t, params.Get("custom_data"))
	assert.Empty(t, params.Get("user_id"))
	assert.Empty(t, params.Get("signature"), "署名と鍵の ID は返さない")

	// 署名がない・知らない鍵
	_, err = verifyAdMobCallback(context.Background(), keys, message)
	assert.ErrorIs(t, err, ErrAdRewardInvalid)
	other, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	require.NoError(t, err)
	_, err = verifyAdMobCallback(context.Background(), testAdMobKeys{keys: map[string]*ecdsa.PublicKey{"1234": &other.PublicKey}}, signAdMobQuery(t, key, message))
	assert.ErrorIs(t, err, ErrAdRewardInvalid)
}

// Moto が要る
func TestRewardFromAdMob(t *testing.T) {
	awsRepository := infrastructure.AWS{Profile: "local"}
	userID, authToken := uuid.New().String(), uuid.New().String()
	require.NoError(t, (&User{AWS: awsRepository}).Signup(userID, authToken, "iOS"))

	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	require.NoError(t, err)
	now := time.Now()
	limit := testUsageLimit()
	limit.AWS = awsRepository
	s := Usage{AWS: awsRepository, Limit: limit, Keys: testAdMobKeys{keys: map[string]*ecdsa.PublicKey{"1234": &key.PublicKey}}, Now: func() time.Time { return now }}
	callback := func(transactionID string, customData string) string {
		return signAdMobQuery(t, key, fmt.Sprintf("ad_network=1&ad_unit=2&custom_data=%s&reward_amount=1&reward_item=Reward&timestamp=%d&transaction_id=%s&user_id=%s",
			customData, now.UnixMilli(), transactionID, userID))
	}

	before, err := s.Status(userID, authToken)
	require.NoError(t, err)

	// 同じ知らせは一度だけ数える
	require.NoError(t, s.RewardFromAdMob(context.Background(), callback("tx-"+userID, AdRewardCustomData)))
	require.NoError(t, s.RewardFromAdMob(context.Background(), callback("tx-"+userID, AdRewardCustomData)))
	after, err := s.Status(userID, authToken)
	require.NoError(t, err)
	assert.Equal(t, before.DailyCalls+1, after.DailyCalls)
	assert.Equal(t, before.AdRewardsRemaining-1, after.AdRewardsRemaining)

	// 「今日の予定」などほかの広告では増やさない
	require.NoError(t, s.RewardFromAdMob(context.Background(), callback("tx2-"+userID, "todaySchedule")))
	// 1 日 3 回まで
	for i := range 4 {
		require.NoError(t, s.RewardFromAdMob(context.Background(), callback(fmt.Sprintf("tx%d-%s", i+3, userID), AdRewardCustomData)))
	}
	final, err := s.Status(userID, authToken)
	require.NoError(t, err)
	assert.Equal(t, before.DailyCalls+3, final.DailyCalls)
	assert.Equal(t, 0, final.AdRewardsRemaining)

	// アプリの「見た」は development でだけ受ける
	_, err = s.RewardFromApp(userID, authToken)
	assert.ErrorIs(t, err, ErrAdRewardNotAllowed)
}
