package tts

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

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

type fakeClient struct{ name string }

func (f fakeClient) Synthesize(context.Context, string, Voice) (Audio, error) {
	return Audio{WAV: []byte(f.name)}, nil
}

func TestRouter(t *testing.T) {
	r := Router{Gemini: fakeClient{"gemini"}, ElevenLabs: fakeClient{"elevenlabs"}}
	a, err := r.Synthesize(context.Background(), "x", Voice{})
	require.NoError(t, err)
	assert.Equal(t, "gemini", string(a.WAV))
	a, err = r.Synthesize(context.Background(), "x", Voice{Provider: ProviderElevenLabs})
	require.NoError(t, err)
	assert.Equal(t, "elevenlabs", string(a.WAV))

	_, err = Router{Gemini: fakeClient{"gemini"}}.Synthesize(context.Background(), "x", Voice{Provider: ProviderElevenLabs})
	assert.ErrorIs(t, err, ErrProviderNotConfigured)
}
