package tts

import (
	"context"
	"errors"
	"log/slog"
)

// ErrProviderNotConfigured は、声のプロバイダのクライアントが用意されていないとき。
var ErrProviderNotConfigured = errors.New("tts provider is not configured")

// Router は Voice.Provider で合成するクライアントを選ぶ。Provider が空なら Gemini。
type Router struct {
	Gemini     Client
	ElevenLabs Client
}

// Synthesize は voice のプロバイダで text を合成する。
// 作れなかったときは (クレジットの使い切り・障害など)、voice.Fallback の声で読み直す。黙るよりは声が変わるほうがよい
func (r Router) Synthesize(ctx context.Context, text string, voice Voice) (Audio, error) {
	audio, err := r.synthesize(ctx, text, voice)
	if err == nil || voice.Fallback == nil || ctx.Err() != nil {
		return audio, err
	}
	slog.Warn("tts fallback", slog.String("provider", voice.Provider), slog.String("voice", voice.Name), slog.String("error", err.Error()))
	return r.synthesize(ctx, text, *voice.Fallback)
}

func (r Router) synthesize(ctx context.Context, text string, voice Voice) (Audio, error) {
	client := r.Gemini
	if voice.Provider == ProviderElevenLabs {
		client = r.ElevenLabs
	}
	if client == nil {
		return Audio{}, ErrProviderNotConfigured
	}
	return client.Synthesize(ctx, text, voice)
}
