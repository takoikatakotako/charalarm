package tts

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"time"
)

// ElevenLabs で合成するときの Voice.Provider。
const ProviderElevenLabs = "elevenlabs"

const (
	elevenLabsEndpoint = "https://api.elevenlabs.io"
	// 16bit mono の PCM で受け取り、Gemini と同じ WAV にする
	elevenLabsOutputFormat = "pcm_24000"
	elevenLabsSampleRate   = 24000
)

// ElevenLabsClient は ElevenLabs の Text to Speech を呼ぶ Client 実装。
// Voice.Name は声の ID、Voice.Model はモデル (例: eleven_v4_turbo)。
type ElevenLabsClient struct {
	APIKey     string
	Endpoint   string
	HTTPClient *http.Client
}

// NewElevenLabsClient は ElevenLabsClient を生成する。
func NewElevenLabsClient(apiKey string) *ElevenLabsClient {
	return &ElevenLabsClient{
		APIKey:     apiKey,
		Endpoint:   elevenLabsEndpoint,
		HTTPClient: &http.Client{Timeout: 30 * time.Second},
	}
}

type elevenLabsVoiceSettings struct {
	Stability       *float64 `json:"stability,omitempty"`
	SimilarityBoost *float64 `json:"similarity_boost,omitempty"`
}

type elevenLabsRequest struct {
	Text          string                   `json:"text"`
	ModelID       string                   `json:"model_id"`
	LanguageCode  string                   `json:"language_code,omitempty"`
	VoiceSettings *elevenLabsVoiceSettings `json:"voice_settings,omitempty"`
}

// Synthesize は text を voice で合成し、WAV を返す。
func (c *ElevenLabsClient) Synthesize(ctx context.Context, text string, voice Voice) (Audio, error) {
	reqBody := elevenLabsRequest{
		Text:         text,
		ModelID:      voice.Model,
		LanguageCode: voice.Language,
	}
	if reqBody.LanguageCode == "" {
		reqBody.LanguageCode = languageCodeOf(text)
	}
	if voice.Stability != nil || voice.Similarity != nil {
		reqBody.VoiceSettings = &elevenLabsVoiceSettings{Stability: voice.Stability, SimilarityBoost: voice.Similarity}
	}
	b, err := json.Marshal(reqBody)
	if err != nil {
		return Audio{}, err
	}

	endpoint := fmt.Sprintf("%s/v1/text-to-speech/%s?output_format=%s", c.Endpoint, url.PathEscape(voice.Name), elevenLabsOutputFormat)
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(b))
	if err != nil {
		return Audio{}, err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("xi-api-key", c.APIKey)

	resp, err := c.HTTPClient.Do(req)
	if err != nil {
		return Audio{}, err
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return Audio{}, err
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		// 本文は送った文を含まない (エラーの理由だけ)。長すぎるときは切る
		if len(body) > 300 {
			body = body[:300]
		}
		return Audio{}, fmt.Errorf("elevenlabs request failed: status %d: %s", resp.StatusCode, body)
	}
	if len(body) == 0 {
		return Audio{}, fmt.Errorf("elevenlabs returned no audio")
	}
	// PCM は 2 バイトずつ。端が欠けていたら落とす
	pcm := body[:len(body)/2*2]
	return Audio{
		WAV:     encodeWAV(pcm, elevenLabsSampleRate),
		Seconds: float64(len(pcm)) / float64(elevenLabsSampleRate*2),
	}, nil
}

// languageCodeOf は、ひらがな・カタカナがあれば日本語と伝える。
// 伝えないと、漢字だけの短い文を中国語として読むことがある。それ以外は ElevenLabs に任せる。
func languageCodeOf(text string) string {
	for _, r := range text {
		if (r >= 0x3040 && r <= 0x30FF) || (r >= 0x31F0 && r <= 0x31FF) {
			return "ja"
		}
	}
	return ""
}
