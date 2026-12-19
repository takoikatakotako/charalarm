package main

import (
	"context"
	"log"
	"log/slog"
	"net/http"
	"os"

	"github.com/labstack/echo/v4"
	"github.com/labstack/echo/v4/middleware"
	"github.com/takoikatakotako/charalarm/api/handler"
	"github.com/takoikatakotako/charalarm/api/service"
	"github.com/takoikatakotako/charalarm/api/service/appcheck"
	"github.com/takoikatakotako/charalarm/api/service/llm"
	"github.com/takoikatakotako/charalarm/api/service/tts"
	"github.com/takoikatakotako/charalarm/api/service/vertex"
	"github.com/takoikatakotako/charalarm/api/service/weather"
	"github.com/takoikatakotako/charalarm/environment"
	"github.com/takoikatakotako/charalarm/infrastructure"
	"github.com/takoikatakotako/charalarm/infrastructure/slack"
)

func main() {
	// アプリのログは CloudWatch Logs Insights で絞り込めるよう JSON で出す
	slog.SetDefault(slog.New(slog.NewJSONHandler(os.Stdout, nil)))

	// "ssm:///path" 形式の環境変数を Parameter Store の値に解決する
	// (OPENAI_API_KEY 等の秘密値を Lambda 環境変数/state に平文で残さないため)
	if err := environment.ResolveSSMEnv(context.Background()); err != nil {
		log.Fatalf("failed to resolve SSM environment variables: %v", err)
	}

	// environment
	env := environment.Environment{}
	env.SetCharalarmAWSProfile("local")
	env.SetResourceBaseURL("http://localhost:4566")
	env.SetLLMProvider("openai")
	env.SetLLMModel("gpt-4o-mini")
	env.SetLLMThinkingLevel("MINIMAL")
	env.SetOpenAIAPIKey("")

	// Vertex AI (Gemini の会話・TTS)。Workload Identity 連携で認証する
	gcpEnv := environment.LoadGCPEnvironment()
	var gcpHTTPClient *http.Client
	if gcpEnv.Project != "" {
		client, err := vertex.NewHTTPClient(context.Background(), gcpEnv.CredentialConfig)
		if err != nil {
			log.Fatalf("failed to create vertex client: %v", err)
		}
		gcpHTTPClient = client
	}

	// LLM
	var llmClient llm.Client
	switch env.LLMProvider {
	case "gemini":
		if gcpHTTPClient == nil {
			log.Fatalf("CHARALARM_GCP_PROJECT is required for the gemini provider")
		}
		llmClient = llm.NewGeminiClient(gcpEnv.Project, env.LLMModel, env.LLMThinkingLevel, gcpHTTPClient)
	default:
		llmClient = llm.NewClient(env.LLMProvider, env.OpenAIAPIKey, env.LLMModel)
	}

	// infrastructure
	awsRepository := infrastructure.AWS{
		Profile: env.Profile,
	}

	// service
	userService := service.User{
		AWS: awsRepository,
	}
	alarmService := service.Alarm{
		AWS: awsRepository,
	}
	charaService := service.Chara{
		AWS:             awsRepository,
		ResourceBaseURL: env.ResourceBaseURL,
	}
	pushTokenService := service.PushToken{
		AWS: awsRepository,
	}
	newsService := service.News{
		AWS: awsRepository,
	}
	usageLimitEnv := environment.LoadUsageLimitEnvironment()
	usageLimit := &service.UsageLimit{
		AWS:               awsRepository,
		DailyCalls:        usageLimitEnv.DailyCalls,
		PremiumDailyCalls: usageLimitEnv.PremiumDailyCalls,
		CallChat:          usageLimitEnv.CallChat,
		CallTTSChars:      usageLimitEnv.CallTTSChars,
		NewUserDays:       usageLimitEnv.NewUserDays,
		NewUserMultiplier: usageLimitEnv.NewUserMultiplier,
		AdRewardCalls:     usageLimitEnv.AdRewardCalls,
		MaxAdRewards:      usageLimitEnv.MaxAdRewards,
	}
	chatService := service.Chat{
		AWS:       awsRepository,
		LLMClient: llmClient,
		Usage:     usageLimit,
	}
	// 天気 (WeatherKit)。設定がそろっていなければ使わない
	weatherKitEnv := environment.LoadWeatherKitEnvironment()
	weatherConfig := weather.Config{
		TeamID:     weatherKitEnv.TeamID,
		ServiceID:  weatherKitEnv.ServiceID,
		KeyID:      weatherKitEnv.KeyID,
		PrivateKey: weatherKitEnv.PrivateKey,
	}
	if weatherConfig.Enabled() {
		weatherClient, err := weather.NewClient(weatherConfig, nil)
		if err != nil {
			log.Fatalf("failed to create weatherkit client: %v", err)
		}
		chatService.Weather = weatherClient
	}
	weatherService := service.Weather{
		AWS:        awsRepository,
		Forecaster: chatService.Weather,
	}
	ttsEnv := environment.LoadTTSEnvironment()
	textToSpeechService := service.TextToSpeech{
		AWS:   awsRepository,
		Voice: tts.Voice{Model: ttsEnv.Model, Name: ttsEnv.Voice},
		Usage: usageLimit,
		// 無料の人の声はアプリが iPhone の読み上げで作る
		PremiumOnly: ttsEnv.PremiumOnly,
	}
	contactService := service.Contact{AWS: awsRepository}
	if contactEnv := environment.LoadContactEnvironment(); contactEnv.SlackBotToken != "" && contactEnv.SlackChannelID != "" {
		contactService.Sender = slack.Client{Token: contactEnv.SlackBotToken, ChannelID: contactEnv.SlackChannelID}
		contactService.Label = contactEnv.Label
	}
	revenueCatEnv := environment.LoadRevenueCatEnvironment()
	revenueCatService := service.RevenueCat{
		AWS:           awsRepository,
		EntitlementID: revenueCatEnv.EntitlementID,
	}
	// 声は Gemini で作る。キャラに ElevenLabs の声 (elevenLabsVoice) があり、キーがあれば ElevenLabs で作る
	var ttsRouter tts.Router
	if gcpHTTPClient != nil {
		ttsRouter.Gemini = tts.NewGeminiClient(gcpEnv.Project, gcpHTTPClient)
	}
	if elevenLabsEnv := environment.LoadElevenLabsEnvironment(); elevenLabsEnv.APIKey != "" {
		ttsRouter.ElevenLabs = tts.NewElevenLabsClient(elevenLabsEnv.APIKey)
		textToSpeechService.ElevenLabsModel = elevenLabsEnv.Model
		textToSpeechService.VoiceTokenKey = service.NewVoiceTokenKey(elevenLabsEnv.APIKey)
	}
	if ttsRouter.Gemini != nil || ttsRouter.ElevenLabs != nil {
		textToSpeechService.Client = ttsRouter
	}
	// /chat は頼まれたら返事の最初の文の声も一緒に返す (/tts の往復を 1 回減らす)
	chatService.TTS = &textToSpeechService
	// 今日のおしゃべりの残りと、広告で増やす (#376)
	usageService := service.Usage{
		AWS:     awsRepository,
		Limit:   usageLimit,
		Keys:    &service.AdMobKeys{URL: service.AdMobKeysURL},
		FromApp: usageLimitEnv.AdRewardFromApp,
	}

	// handler
	healthcheckHandler := handler.Healthcheck{}
	maintenanceHandler := handler.Maintenance{}
	requireHandler := handler.Require{}
	userHandler := handler.User{
		Service: userService,
	}
	alarmHandler := handler.Alarm{
		Service: alarmService,
	}
	charaHandler := handler.Chara{
		Service: charaService,
	}
	pushTokenHandler := handler.PushToken{
		Service: pushTokenService,
	}
	newsHandler := handler.News{
		Service: newsService,
	}
	chatHandler := handler.Chat{
		Service: chatService,
	}
	textToSpeechHandler := handler.TextToSpeech{
		Service: textToSpeechService,
	}
	weatherHandler := handler.Weather{
		Service: weatherService,
	}
	contactHandler := handler.Contact{
		Service: contactService,
	}
	revenueCatHandler := handler.RevenueCat{
		Service:       revenueCatService,
		Authorization: revenueCatEnv.WebhookAuthorization,
	}

	// App Check (本物のアプリからのリクエストか)。プロジェクト番号が無ければ使わない
	appCheckEnv := environment.LoadAppCheckEnvironment()
	appCheck := handler.AppCheck{Mode: appCheckEnv.Mode}
	if appCheckEnv.ProjectNumber != "" {
		appCheck.Verifier = appcheck.NewVerifier(appCheckEnv.ProjectNumber)
	}

	e := echo.New()
	// アクセスログには IP アドレスや User-Agent を出さない (個人情報をサーバに残さないため)
	e.Use(middleware.LoggerWithConfig(middleware.LoggerConfig{
		Format: `{"time":"${time_rfc3339}","method":"${method}","path":"${path}","status":${status},"latency_human":"${latency_human}","error":"${error}"}` + "\n",
	}))

	// healthcheck
	e.GET("/healthcheck", healthcheckHandler.HealthcheckGet)

	// maintenance
	e.GET("/maintenance", maintenanceHandler.MaintenanceGet)

	// require
	e.GET("/require", requireHandler.RequireGet)

	// user
	e.GET("/user/info", userHandler.UserInfoGet)
	e.POST("/user/signup", userHandler.UserSignupPost, appCheck.Monitor)
	e.POST("/user/withdraw", userHandler.UserWithdrawPost)

	// alarm
	e.GET("/alarm/list", alarmHandler.AlarmListGet)
	e.POST("/alarm/add", alarmHandler.AlarmAddPost)
	e.POST("/alarm/edit", alarmHandler.AlarmEditPost)
	e.POST("/alarm/delete", alarmHandler.AlarmDeletePost)

	// chara
	e.GET("/chara/list", charaHandler.CharaListGet)
	e.GET("/chara/id/:charaID", charaHandler.CharaIDGet)
	e.GET("/chara/presets", charaHandler.CharaPresetsGet)
	e.GET("/chara/voices", charaHandler.CharaVoicesGet)

	// push-token
	e.POST("/push-token/ios/push/add", pushTokenHandler.PushTokenPushAdd)
	e.POST("/push-token/ios/voip-push/add", pushTokenHandler.PushTokenVoIPPushAdd)

	// news
	e.GET("/news/list", newsHandler.NewsListGet)

	// chat (ずんだもんとの会話)
	e.POST("/chat", chatHandler.ChatPost, appCheck.Require)

	// tts (キャラの発話を音声にする)
	e.POST("/tts", textToSpeechHandler.TextToSpeechPost, appCheck.Require)

	// weather (トップに出す今日の天気。地域は URL に入れずボディで受け取る)
	e.POST("/weather", weatherHandler.WeatherPost, appCheck.Require)

	// webhook (RevenueCat からの購入・更新・期限切れの知らせ)
	e.POST("/webhook/revenuecat", revenueCatHandler.WebhookPost)

	// 今日のおしゃべりの残り・広告で増やす (#376)。AdMob の知らせは署名を確かめる
	usageHandler := handler.Usage{Service: usageService}
	e.GET("/usage", usageHandler.UsageGet, appCheck.Monitor)
	e.POST("/usage/ad-reward", usageHandler.AdRewardPost, appCheck.Monitor)
	e.GET("/webhook/admob-reward", usageHandler.AdMobRewardGet)

	// 問い合わせ・返事の報告 (Slack に届ける。トークンはサーバだけが持つ)
	e.POST("/contact", contactHandler.ContactPost, appCheck.Monitor)

	e.Logger.Fatal(e.Start(":8080"))
}
