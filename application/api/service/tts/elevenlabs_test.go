package tts

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestElevenLabsClientSynthesize(t *testing.T) {
	var got elevenLabsRequest
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		assert.Equal(t, "/v1/text-to-speech/voice123", r.URL.Path)
		assert.Equal(t, "pcm_24000", r.URL.Query().Get("output_format"))
		assert.Equal(t, "key", r.Header.Get("xi-api-key"))
		require.NoError(t, json.NewDecoder(r.Body).Decode(&got))
		_, _ = w.Write(make([]byte, 48001)) // 1 秒と端の 1 バイト
	}))
	defer server.Close()

	client := &ElevenLabsClient{APIKey: "key", Endpoint: server.URL, HTTPClient: server.Client()}
	similarity := 1.0
	audio, err := client.Synthesize(context.Background(), "おはよう", Voice{Provider: ProviderElevenLabs, Model: "eleven_v4_turbo", Name: "voice123", Similarity: &similarity})
	require.NoError(t, err)

	assert.Equal(t, "eleven_v4_turbo", got.ModelID)
	assert.Equal(t, "ja", got.LanguageCode)
	require.NotNil(t, got.VoiceSettings)
	assert.Nil(t, got.VoiceSettings.Stability)
	assert.Equal(t, 1.0, *got.VoiceSettings.SimilarityBoost)
	assert.InDelta(t, 1.0, audio.Seconds, 0.001)
	assert.Equal(t, "RIFF", string(audio.WAV[:4]))
}

func TestElevenLabsClientSynthesizeError(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusUnauthorized)
		_, _ = w.Write([]byte(`{"detail":"invalid key"}`))
	}))
	defer server.Close()

	client := &ElevenLabsClient{APIKey: "x", Endpoint: server.URL, HTTPClient: server.Client()}
	_, err := client.Synthesize(context.Background(), "Good morning", Voice{Model: "m", Name: "v"})
	assert.ErrorContains(t, err, "status 401")
}

func TestLanguageCodeOf(t *testing.T) {
	assert.Equal(t, "ja", languageCodeOf("おはよう"))
	assert.Equal(t, "ja", languageCodeOf("今日はカレー"))
	assert.Equal(t, "", languageCodeOf("Good morning"))
	assert.Equal(t, "", languageCodeOf("明日"))
}

type fakeClient struct {
	name string
	err  error
}

func (f fakeClient) Synthesize(_ context.Context, _ string, voice Voice) (Audio, error) {
	if f.err != nil {
		return Audio{}, f.err
	}
	return Audio{WAV: []byte(f.name + ":" + voice.Name)}, nil
}

func TestRouter(t *testing.T) {
	r := Router{Gemini: fakeClient{name: "gemini"}, ElevenLabs: fakeClient{name: "elevenlabs"}}
	a, err := r.Synthesize(context.Background(), "x", Voice{})
	require.NoError(t, err)
	assert.Equal(t, "gemini:", string(a.WAV))
	a, err = r.Synthesize(context.Background(), "x", Voice{Provider: ProviderElevenLabs, Name: "yui"})
	require.NoError(t, err)
	assert.Equal(t, "elevenlabs:yui", string(a.WAV))

	_, err = Router{Gemini: fakeClient{name: "gemini"}}.Synthesize(context.Background(), "x", Voice{Provider: ProviderElevenLabs})
	assert.ErrorIs(t, err, ErrProviderNotConfigured)
}

func TestRouterFallback(t *testing.T) {
	fallback := Voice{Name: "concierge"}
	r := Router{Gemini: fakeClient{name: "gemini"}, ElevenLabs: fakeClient{name: "elevenlabs", err: errors.New("quota_exceeded")}}
	a, err := r.Synthesize(context.Background(), "x", Voice{Provider: ProviderElevenLabs, Name: "yui", Fallback: &fallback})
	require.NoError(t, err)
	assert.Equal(t, "gemini:concierge", string(a.WAV), "ElevenLabs で作れなければ Gemini の声で読み直す")

	_, err = r.Synthesize(context.Background(), "x", Voice{Provider: ProviderElevenLabs, Name: "yui"})
	assert.Error(t, err, "読み直す声がなければ失敗のまま")
}

type slowClient struct{}

func (slowClient) Synthesize(ctx context.Context, _ string, _ Voice) (Audio, error) {
	<-ctx.Done()
	return Audio{}, ctx.Err()
}

func TestRouterFallbackOnTimeout(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), elevenLabsAttemptTimeout+3*time.Second)
	defer cancel()
	fallback := Voice{Name: "concierge"}
	start := time.Now()
	a, err := Router{Gemini: fakeClient{name: "gemini"}, ElevenLabs: slowClient{}}.Synthesize(ctx, "x", Voice{Provider: ProviderElevenLabs, Fallback: &fallback})
	require.NoError(t, err, "ElevenLabs が止まっても、全体の期限の前に Gemini で読み直す")
	assert.Equal(t, "gemini:concierge", string(a.WAV))
	assert.Less(t, time.Since(start), elevenLabsAttemptTimeout+time.Second)
}

func TestElevenLabsClientLanguage(t *testing.T) {
	var got elevenLabsRequest
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		require.NoError(t, json.NewDecoder(r.Body).Decode(&got))
		_, _ = w.Write(make([]byte, 4))
	}))
	defer server.Close()
	client := &ElevenLabsClient{APIKey: "key", Endpoint: server.URL, HTTPClient: server.Client()}
	_, err := client.Synthesize(context.Background(), "明日", Voice{Model: "m", Name: "v", Language: "ja"})
	require.NoError(t, err)
	assert.Equal(t, "ja", got.LanguageCode, "会話の言語があれば、漢字だけの文も日本語で読む")
}
