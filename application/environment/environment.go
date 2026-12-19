package environment

import (
	"os"
	"strconv"
)

type Environment struct {
	Profile         string
	ResourceBaseURL string
	LLMProvider     string
	LLMModel        string
	// LLMThinkingLevel は Gemini の思考の深さ。OpenAI では使わない。
	LLMThinkingLevel string
	OpenAIAPIKey     string
}

func (e *Environment) SetCharalarmAWSProfile(defaultValue string) {
	e.Profile = defaultValue
	if val, exists := os.LookupEnv("CHARALARM_AWS_PROFILE"); exists {
		e.Profile = val
	}
}

func (e *Environment) SetResourceBaseURL(defaultValue string) {
	e.ResourceBaseURL = defaultValue
	if val, exists := os.LookupEnv("CHARALARM_RESOURCE_BASE_URL"); exists {
		e.ResourceBaseURL = val
	}
}

// SetLLMProvider は会話生成に使う LLM プロバイダ ("openai" など) を設定する。
func (e *Environment) SetLLMProvider(defaultValue string) {
	e.LLMProvider = defaultValue
	if val, exists := os.LookupEnv("CHARALARM_LLM_PROVIDER"); exists {
		e.LLMProvider = val
	}
}

// SetLLMModel は会話生成に使うモデル名を設定する。
func (e *Environment) SetLLMModel(defaultValue string) {
	e.LLMModel = defaultValue
	if val, exists := os.LookupEnv("CHARALARM_LLM_MODEL"); exists {
		e.LLMModel = val
	}
}

// SetOpenAIAPIKey は OpenAI の API キーを設定する。
func (e *Environment) SetOpenAIAPIKey(defaultValue string) {
	e.OpenAIAPIKey = defaultValue
	if val, exists := os.LookupEnv("OPENAI_API_KEY"); exists {
		e.OpenAIAPIKey = val
	}
}

// SetLLMThinkingLevel は Gemini の思考の深さ (例: MINIMAL) を設定する。空なら指定しない。
func (e *Environment) SetLLMThinkingLevel(defaultValue string) {
	e.LLMThinkingLevel = defaultValue
	if val, exists := os.LookupEnv("CHARALARM_LLM_THINKING_LEVEL"); exists {
		e.LLMThinkingLevel = val
	}
}

// GCPEnvironment は Vertex AI (Gemini の会話・TTS) を呼ぶための設定。
type GCPEnvironment struct {
	// Project が空なら Vertex AI は使わない。
	Project string
	// CredentialConfig は Workload Identity 連携の credential config (external_account の JSON)。秘密値は含まない。
	// 空ならアプリケーションのデフォルト認証情報を使う (ローカル用)。
	CredentialConfig string
}

// LoadGCPEnvironment は Vertex AI の設定を環境変数から読む。
func LoadGCPEnvironment() GCPEnvironment {
	return GCPEnvironment{
		Project:          os.Getenv("CHARALARM_GCP_PROJECT"),
		CredentialConfig: os.Getenv("CHARALARM_GCP_CREDENTIAL_CONFIG"),
	}
}

// TTSEnvironment は音声合成 (Gemini TTS) の設定。
type TTSEnvironment struct {
	Model string
	Voice string
	// PremiumOnly はキャラの声をプレミアムの人だけに作るか (無料の人はアプリが iPhone の読み上げで話す)
	PremiumOnly bool
}

// ElevenLabsEnvironment は ElevenLabs の設定。APIKey が空なら ElevenLabs は使わない (Gemini の声で話す)。
type ElevenLabsEnvironment struct {
	APIKey string
	Model  string
}

// LoadElevenLabsEnvironment は ElevenLabs の設定を環境変数から読む。
// API キーは "ssm://" で Parameter Store から読む (ResolveSSMEnv のあと呼ぶ)。
func LoadElevenLabsEnvironment() ElevenLabsEnvironment {
	e := ElevenLabsEnvironment{
		APIKey: os.Getenv("CHARALARM_ELEVENLABS_API_KEY"),
		Model:  "eleven_v4_turbo",
	}
	if val := os.Getenv("CHARALARM_ELEVENLABS_MODEL"); val != "" {
		e.Model = val
	}
	return e
}

// LoadTTSEnvironment は音声合成の設定を環境変数から読む。
func LoadTTSEnvironment() TTSEnvironment {
	e := TTSEnvironment{
		Model: "gemini-3.8-flash-tts",
		Voice: "ja-jp-advisor-5",
	}
	if val, exists := os.LookupEnv("CHARALARM_TTS_MODEL"); exists && val != "" {
		e.Model = val
	}
	if val, exists := os.LookupEnv("CHARALARM_TTS_VOICE"); exists && val != "" {
		e.Voice = val
	}
	e.PremiumOnly = os.Getenv("CHARALARM_TTS_PREMIUM_ONLY") == "true"
	return e
}

// RevenueCatEnvironment は RevenueCat (課金) の Webhook を受けるための設定。
type RevenueCatEnvironment struct {
	// WebhookAuthorization は RevenueCat の Webhook に設定した Authorization ヘッダの値。空なら Webhook を受けない。
	WebhookAuthorization string
	// EntitlementID はプレミアムプランの Entitlement の ID。
	EntitlementID string
}

// LoadRevenueCatEnvironment は RevenueCat の設定を環境変数から読む。
func LoadRevenueCatEnvironment() RevenueCatEnvironment {
	e := RevenueCatEnvironment{
		WebhookAuthorization: os.Getenv("CHARALARM_REVENUECAT_WEBHOOK_AUTHORIZATION"),
		EntitlementID:        "premium",
	}
	if val, exists := os.LookupEnv("CHARALARM_REVENUECAT_ENTITLEMENT_ID"); exists && val != "" {
		e.EntitlementID = val
	}
	return e
}

// ContactEnvironment は問い合わせを届ける Slack の設定。
type ContactEnvironment struct {
	// SlackBotToken は Bot トークン (起動時に ssm:// を解決済み)。秘密の値なのでログに出さない
	SlackBotToken string
	// SlackChannelID は送り先のチャンネルの ID (C から始まる)
	SlackChannelID string
	// Label はメッセージの頭に付ける環境の名前 (例: dev, stg)。チャンネルを共有する環境を見分ける。本番は空
	Label string
}

// LoadContactEnvironment は問い合わせの設定を読む。どちらかが空なら問い合わせは受けない。
func LoadContactEnvironment() ContactEnvironment {
	return ContactEnvironment{
		SlackBotToken:  os.Getenv("CHARALARM_SLACK_BOT_TOKEN"),
		SlackChannelID: os.Getenv("CHARALARM_SLACK_CONTACT_CHANNEL_ID"),
		Label:          os.Getenv("CHARALARM_SLACK_CONTACT_LABEL"),
	}
}

// UsageLimitEnvironment は毎日もらえる「おしゃべり」の量 (#376)。費用が膨らみすぎないようにする。
type UsageLimitEnvironment struct {
	DailyCalls        int
	PremiumDailyCalls int
	CallChat          int
	CallTTSChars      int
	NewUserDays       int
	NewUserMultiplier int
	AdRewardCalls     int
	MaxAdRewards      int
	// AdRewardFromApp はアプリの「広告を見た」をそのまま信じるか (development だけ。本物の広告の知らせ (SSV) が届かないので)
	AdRewardFromApp bool
}

// LoadUsageLimitEnvironment は毎日の量を環境変数から読む。CHARALARM_DAILY_CALLS を 0 にすると数えない。
func LoadUsageLimitEnvironment() UsageLimitEnvironment {
	return UsageLimitEnvironment{
		DailyCalls:        intEnv("CHARALARM_DAILY_CALLS", 3),
		PremiumDailyCalls: intEnv("CHARALARM_PREMIUM_DAILY_CALLS", 10),
		// 電話 1 回 (3 往復 + あいさつ・お別れ) は /chat がおよそ 5 回、読み上げがおよそ 300 文字。少し余らせる
		CallChat:          intEnv("CHARALARM_CALL_CHAT", 6),
		CallTTSChars:      intEnv("CHARALARM_CALL_TTS_CHARS", 400),
		NewUserDays:       intEnv("CHARALARM_NEW_USER_DAYS", 7),
		NewUserMultiplier: intEnv("CHARALARM_NEW_USER_MULTIPLIER", 2),
		AdRewardCalls:     intEnv("CHARALARM_AD_REWARD_CALLS", 1),
		MaxAdRewards:      intEnv("CHARALARM_MAX_AD_REWARDS", 3),
		AdRewardFromApp:   os.Getenv("CHARALARM_AD_REWARD_FROM_APP") == "true",
	}
}

func intEnv(key string, defaultValue int) int {
	val, exists := os.LookupEnv(key)
	if !exists || val == "" {
		return defaultValue
	}
	n, err := strconv.Atoi(val)
	if err != nil {
		return defaultValue
	}
	return n
}

// AppCheckEnvironment は Firebase App Check の設定。
type AppCheckEnvironment struct {
	// ProjectNumber は Firebase のプロジェクト番号。空なら App Check を使わない。
	ProjectNumber string
	// Mode は off / monitor (記録だけ) / enforce (/chat などで弾く)。
	Mode string
}

// LoadAppCheckEnvironment は App Check の設定を環境変数から読む。
func LoadAppCheckEnvironment() AppCheckEnvironment {
	return AppCheckEnvironment{
		ProjectNumber: os.Getenv("CHARALARM_APP_CHECK_PROJECT_NUMBER"),
		Mode:          os.Getenv("CHARALARM_APP_CHECK_MODE"),
	}
}

// WeatherKitEnvironment は天気 (WeatherKit REST API) を取るための設定。どれかが空なら天気を使わない。
type WeatherKitEnvironment struct {
	TeamID    string
	ServiceID string
	KeyID     string
	// PrivateKey は WeatherKit を有効にした鍵 (.p8 の PEM)。Lambda では "ssm://" で Parameter Store から読む。
	PrivateKey string
}

// LoadWeatherKitEnvironment は WeatherKit の設定を環境変数から読む。
func LoadWeatherKitEnvironment() WeatherKitEnvironment {
	return WeatherKitEnvironment{
		TeamID:     os.Getenv("CHARALARM_WEATHERKIT_TEAM_ID"),
		ServiceID:  os.Getenv("CHARALARM_WEATHERKIT_SERVICE_ID"),
		KeyID:      os.Getenv("CHARALARM_WEATHERKIT_KEY_ID"),
		PrivateKey: os.Getenv("CHARALARM_WEATHERKIT_PRIVATE_KEY"),
	}
}

// TrendNewsEnvironment は batch で話題のニュースを作るための設定。
type TrendNewsEnvironment struct {
	// XBearerToken は X API の Bearer Token。Lambda では "ssm://" で Parameter Store から読む。
	XBearerToken string
	// ResourceBucketName はニュースの JSON を置く resource のバケット。
	ResourceBucketName  string
	GCPProject          string
	GCPCredentialConfig string
	// LLMModel はニュースを選ぶ Gemini のモデル。
	LLMModel string
}

// LoadTrendNewsEnvironment は話題のニュースの設定を環境変数から読む。
func LoadTrendNewsEnvironment() TrendNewsEnvironment {
	e := TrendNewsEnvironment{
		XBearerToken:        os.Getenv("CHARALARM_X_BEARER_TOKEN"),
		ResourceBucketName:  os.Getenv("CHARALARM_RESOURCE_BUCKET_NAME"),
		GCPProject:          os.Getenv("CHARALARM_GCP_PROJECT"),
		GCPCredentialConfig: os.Getenv("CHARALARM_GCP_CREDENTIAL_CONFIG"),
		LLMModel:            "gemini-3.1-flash-lite",
	}
	if val, exists := os.LookupEnv("CHARALARM_LLM_MODEL"); exists && val != "" {
		e.LLMModel = val
	}
	return e
}
