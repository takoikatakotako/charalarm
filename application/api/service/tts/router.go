package tts

import (
	"context"
	"errors"
)

// ErrProviderNotConfigured は、声のプロバイダのクライアントが用意されていないとき。
var ErrProviderNotConfigured = errors.New("tts provider is not configured")

// Router は Voice.Provider で合成するクライアントを選ぶ。Provider が空なら Gemini。
type Router struct {
	Gemini     Client
	ElevenLabs Client
}

// Synthesize は voice のプロバイダで text を合成する。
func (r Router) Synthesize(ctx context.Context, text string, voice Voice) (Audio, error) {
	client := r.Gemini
	if voice.Provider == ProviderElevenLabs {
		client = r.ElevenLabs
	}
	if client == nil {
		return Audio{}, ErrProviderNotConfigured
	}
	return client.Synthesize(ctx, text, voice)
}
