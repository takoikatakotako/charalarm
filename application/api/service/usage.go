package service

import (
	"context"
	"crypto/ecdsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/takoikatakotako/charalarm/common"
	"github.com/takoikatakotako/charalarm/infrastructure"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
)

// AdRewardCustomData は、おしゃべりを増やすリワード広告にアプリが付ける印 (SSV の custom_data)。
// 「今日の予定」などほかのリワード広告では増やさない
const AdRewardCustomData = "conversation"

// AdMob の知らせ (SSV) を受け付ける古さの上限 (AdMob は失敗するとしばらくやり直す)
const adRewardMaxAge = 24 * time.Hour

// ErrAdRewardNotAllowed は、アプリからの「広告を見た」を受け付けない環境 (development 以外)。
var ErrAdRewardNotAllowed = errors.New("usage: ad reward from app is not allowed")

// ErrAdRewardInvalid は AdMob の知らせの署名や中身が正しくない。
var ErrAdRewardInvalid = errors.New("usage: invalid ad reward callback")

// AdMobKeySource は AdMob の知らせ (SSV) の署名を確かめる公開鍵を返す。
type AdMobKeySource interface {
	Key(ctx context.Context, keyID string) (*ecdsa.PublicKey, error)
}

// Usage は毎日のおしゃべりの残りと、広告を見て増やす処理 (#376)。
type Usage struct {
	AWS   infrastructure.AWS
	Limit *UsageLimit
	// Keys は AdMob の公開鍵。nil なら AdMob の知らせを受け付けない
	Keys AdMobKeySource
	// FromApp は、アプリの「広告を見た」をそのまま信じるか (development だけ)
	FromApp bool
	// Now はテストで時刻を決めるため。nil なら今
	Now func() time.Time
}

func (s *Usage) now() time.Time {
	if s.Now != nil {
		return s.Now()
	}
	return time.Now()
}

func (s *Usage) authenticate(userID string, authToken string) (database.User, error) {
	if !database.IsValidUUID(userID) || !database.IsValidUUID(authToken) {
		return database.User{}, errors.New(common.ErrorInvalidValue)
	}
	user, err := s.AWS.GetUser(userID)
	if err != nil {
		return database.User{}, err
	}
	if user.UserID != userID || user.AuthToken != authToken {
		return database.User{}, errors.New(common.ErrorAuthenticationFailure)
	}
	return user, nil
}

// Status は今日のおしゃべりの残り。数えていない環境なら nil。
func (s *Usage) Status(userID string, authToken string) (*UsageStatus, error) {
	user, err := s.authenticate(userID, authToken)
	if err != nil {
		return nil, err
	}
	return s.Limit.Status(user, s.now())
}

// RewardFromApp はアプリが「広告を見た」と言ったら増やす。development だけ (本物の広告の知らせが届かないので)。
func (s *Usage) RewardFromApp(userID string, authToken string) (*UsageStatus, error) {
	if !s.FromApp {
		return nil, ErrAdRewardNotAllowed
	}
	user, err := s.authenticate(userID, authToken)
	if err != nil {
		return nil, err
	}
	if _, err := s.Limit.Reward(user, s.now()); err != nil {
		return nil, err
	}
	return s.Limit.Status(user, s.now())
}

// RewardFromAdMob は AdMob の知らせ (SSV のコールバック) を確かめて、おしゃべりを増やす。
// rawQuery は URL の ? より後ろそのまま (署名は並びのまま確かめる)。
// 同じ知らせ (transaction_id) は一度だけ数える。増やせない (上限・プレミアム・別の広告) ときもエラーにしない (AdMob がやり直さないように)
func (s *Usage) RewardFromAdMob(ctx context.Context, rawQuery string) error {
	if s.Keys == nil {
		return ErrAdRewardInvalid
	}
	params, err := verifyAdMobCallback(ctx, s.Keys, rawQuery)
	if err != nil {
		return err
	}
	if params.Get("custom_data") != AdRewardCustomData {
		return nil
	}
	timestamp, err := strconv.ParseInt(params.Get("timestamp"), 10, 64)
	if err != nil || s.now().Sub(time.UnixMilli(timestamp)) > adRewardMaxAge {
		return fmt.Errorf("%w: old or missing timestamp", ErrAdRewardInvalid)
	}
	userID := params.Get("user_id")
	transactionID := params.Get("transaction_id")
	if !database.IsValidUUID(userID) || transactionID == "" || len(transactionID) > 200 {
		return fmt.Errorf("%w: missing user or transaction", ErrAdRewardInvalid)
	}
	user, err := s.AWS.GetUser(userID)
	if err != nil || user.UserID != userID {
		return fmt.Errorf("%w: unknown user", ErrAdRewardInvalid)
	}
	// 「受けた」記録と回数は 1 つのトランザクションで書く。失敗したら 500 を返し、AdMob のやり直しでもう一度数える
	rewarded, err := s.Limit.RewardOnce(user, transactionID, s.now())
	if err != nil {
		return err
	}
	slog.Info("ad reward", slog.Bool("rewarded", rewarded), slog.Bool("premium", user.PremiumPlan))
	return nil
}

// verifyAdMobCallback は SSV の署名を確かめ、署名した部分の項目を返す。署名するのは signature より前のクエリそのまま。
// https://developers.google.com/admob/android/ssv
func verifyAdMobCallback(ctx context.Context, keys AdMobKeySource, rawQuery string) (url.Values, error) {
	index := strings.Index(rawQuery, "&signature=")
	if index < 0 {
		return nil, fmt.Errorf("%w: no signature", ErrAdRewardInvalid)
	}
	message := rawQuery[:index]
	// 署名と鍵の ID は、署名した部分の後ろにある。報酬を決める項目は、署名した部分 (message) からだけ読む
	// (後ろに custom_data や user_id を足されても、それは使わない)
	trailer, err := url.ParseQuery(rawQuery[index+1:])
	if err != nil {
		return nil, fmt.Errorf("%w: bad query", ErrAdRewardInvalid)
	}
	params, err := url.ParseQuery(message)
	if err != nil {
		return nil, fmt.Errorf("%w: bad query", ErrAdRewardInvalid)
	}
	signature, err := base64.RawURLEncoding.DecodeString(strings.TrimRight(trailer.Get("signature"), "="))
	if err != nil {
		return nil, fmt.Errorf("%w: bad signature encoding", ErrAdRewardInvalid)
	}
	key, err := keys.Key(ctx, trailer.Get("key_id"))
	if err != nil {
		return nil, fmt.Errorf("%w: %v", ErrAdRewardInvalid, err)
	}
	digest := sha256.Sum256([]byte(message))
	if !ecdsa.VerifyASN1(key, digest[:], signature) {
		return nil, fmt.Errorf("%w: signature mismatch", ErrAdRewardInvalid)
	}
	return params, nil
}

// AdMobKeys は AdMob の公開鍵を Google から取って、しばらく覚えておく。
type AdMobKeys struct {
	URL    string
	Client *http.Client

	mu        sync.Mutex
	keys      map[string]*ecdsa.PublicKey
	fetchedAt time.Time
}

// AdMobKeysURL は AdMob の SSV の公開鍵の置き場所。
const AdMobKeysURL = "https://www.gstatic.com/admob/reward/verifier-keys.json"

// Key は keyID の公開鍵。知らない鍵なら取り直す (鍵は入れ替わることがある)。
func (k *AdMobKeys) Key(ctx context.Context, keyID string) (*ecdsa.PublicKey, error) {
	k.mu.Lock()
	defer k.mu.Unlock()
	if key, ok := k.keys[keyID]; ok && time.Since(k.fetchedAt) < 24*time.Hour {
		return key, nil
	}
	if err := k.fetch(ctx); err != nil {
		return nil, err
	}
	key, ok := k.keys[keyID]
	if !ok {
		return nil, fmt.Errorf("unknown key id %q", keyID)
	}
	return key, nil
}

func (k *AdMobKeys) fetch(ctx context.Context) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, k.URL, nil)
	if err != nil {
		return err
	}
	client := k.Client
	if client == nil {
		client = &http.Client{Timeout: 10 * time.Second}
	}
	resp, err := client.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("admob keys: status %d", resp.StatusCode)
	}
	var body struct {
		Keys []struct {
			KeyID json.Number `json:"keyId"`
			PEM   string      `json:"pem"`
		} `json:"keys"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&body); err != nil {
		return err
	}
	keys := map[string]*ecdsa.PublicKey{}
	for _, entry := range body.Keys {
		block, _ := pem.Decode([]byte(entry.PEM))
		if block == nil {
			continue
		}
		parsed, err := x509.ParsePKIXPublicKey(block.Bytes)
		if err != nil {
			continue
		}
		if key, ok := parsed.(*ecdsa.PublicKey); ok {
			keys[entry.KeyID.String()] = key
		}
	}
	k.keys = keys
	k.fetchedAt = time.Now()
	return nil
}
