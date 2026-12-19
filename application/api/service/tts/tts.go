package tts

import "context"

// Voice は合成に使う声の設定。キャラごとにサーバ側で決める。
type Voice struct {
	// Model は合成モデル (例: gemini-3.8-flash-tts)。
	Model string
	// Name は声の名前 (例: ja-jp-advisor-5)。複製した声なら voice_... の ID。
	Name string
	// Style は話し方の指示 (省略可。Gemini だけ)。
	Style string
	// Provider は合成するサービス。空なら Gemini、ProviderElevenLabs なら ElevenLabs。
	Provider string
	// Stability・Similarity は ElevenLabs の声の安定度と似せ具合 (0〜1、省略可)。
	Stability  *float64
	Similarity *float64
	// Language は文の言語 (ISO 639-1。例: ja)。ElevenLabs だけ。空なら文から判断する。
	Language string
	// Fallback は、この声で作れなかったときに読み直す声 (ElevenLabs が使えないときの Gemini の声など)。
	Fallback *Voice
}

// Audio は合成した音声。
type Audio struct {
	// WAV は 16bit mono の WAV。
	WAV []byte
	// Seconds は音声の長さ (秒)。
	Seconds float64
}

// Client はプロバイダ非依存の音声合成クライアント。
type Client interface {
	Synthesize(ctx context.Context, text string, voice Voice) (Audio, error)
}
