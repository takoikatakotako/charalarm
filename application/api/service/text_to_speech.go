package service

import (
	"context"
	"errors"
	"log/slog"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/takoikatakotako/charalarm/api/service/tts"
	"github.com/takoikatakotako/charalarm/common"
	"github.com/takoikatakotako/charalarm/infrastructure"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
)

// 1回に合成する文字数の上限。端末は文ごとに区切って呼ぶ前提。
const ttsMaxTextLength = 200

// ErrTTSNotConfigured は音声合成が設定されていない環境で返す。
var ErrTTSNotConfigured = errors.New("tts is not configured")

// ErrTTSPremiumRequired は、キャラの声をプレミアムの人だけに作る環境で、無料の人が頼んだときに返す。
var ErrTTSPremiumRequired = errors.New("tts requires premium plan")

// TextToSpeech はキャラの発話を音声にするサービス。
type TextToSpeech struct {
	AWS    infrastructure.AWS
	Client tts.Client
	// Voice は既定の声。キャラ情報 (geminiVoice / geminiVoiceStyle) で上書きする。
	Voice tts.Voice
	// PremiumOnly ならプレミアムの人にだけ作る (無料の人はアプリが iPhone の読み上げで話す)
	PremiumOnly bool
	// ElevenLabsModel は ElevenLabs の声 (elevenLabsVoice) のキャラに使うモデル。
	ElevenLabsModel string
	// VoiceTokenKey は声の署名の鍵 (NewVoiceTokenKey)。空なら複製した声は使わない
	VoiceTokenKey []byte
	// Usage は1日の上限。nil なら数えない。
	Usage *UsageLimit
}

// TTSRequest は /tts の中身。
type TTSRequest struct {
	CharaID string
	Text    string
	// VoiceID はプリセットのキャラで選んだ公開一覧の声
	VoiceID string
	// Language は会話の言語 (例: ja)。相づちなど、署名のない文で使う
	Language string
	// Reply と VoiceToken は /chat が返した返事の全文と署名。Text がその一部なら、キャラの複製した声で読む
	Reply      string
	VoiceToken string
}

// ttsOptions は合成のしかた。
type ttsOptions struct {
	// language は会話の言語 (例: ja)
	language string
	// cloned は、キャラの複製した声 (elevenLabsVoice) で読んでよいか (サーバが作った返事か、決まった相づち)
	cloned bool
}

// Synthesize はユーザーを認証したうえで text を合成する。
// 発話テキストはログに出さない。
func (s *TextToSpeech) Synthesize(ctx context.Context, userID string, authToken string, req TTSRequest) (tts.Audio, error) {
	charaID, text, voiceID := req.CharaID, req.Text, req.VoiceID
	if s.Client == nil {
		return tts.Audio{}, ErrTTSNotConfigured
	}

	// バリデーション
	if !database.IsValidUUID(userID) || !database.IsValidUUID(authToken) {
		return tts.Audio{}, errors.New(common.ErrorInvalidValue)
	}
	if charaID == "" || text == "" {
		return tts.Audio{}, invalidValue("tts: chara or text is empty", slog.String("chara", charaID))
	}
	if length := utf8.RuneCountInString(text); length > ttsMaxTextLength {
		return tts.Audio{}, invalidValue("tts: text is too long",
			slog.String("chara", charaID), slog.Int("chars", length), slog.Int("max", ttsMaxTextLength))
	}

	// ユーザー認証 (合成の踏み台化を防ぐため、実在ユーザーのみ許可)
	user, err := s.AWS.GetUser(userID)
	if err != nil {
		return tts.Audio{}, err
	}
	if user.UserID != userID || user.AuthToken != authToken {
		return tts.Audio{}, errors.New(common.ErrorAuthenticationFailure)
	}
	// Gemini TTS で話すキャラだけ合成する (VOICEVOX のキャラは端末内で合成する)
	chara, err := s.AWS.GetChara(charaID)
	if err != nil {
		return tts.Audio{}, invalidValue("tts: chara not found", slog.String("chara", charaID), slog.String("error", err.Error()))
	}
	return s.synthesizeForChara(ctx, user, chara, text, voiceID, s.ttsOptionsOf(userID, req))
}

// ttsOptionsOf は、署名のある返事の一部か、決まった相づちなら、複製した声で読む。
func (s *TextToSpeech) ttsOptionsOf(userID string, req TTSRequest) ttsOptions {
	opts := ttsOptions{language: req.Language}
	if req.VoiceToken != "" {
		if language, ok := verifyVoiceToken(s.VoiceTokenKey, req.VoiceToken, userID, req.CharaID, req.Reply, time.Now()); ok && isPartOfReply(req.Text, req.Reply) {
			opts.cloned = true
			opts.language = language
		}
	}
	if backchannelPhrases[strings.TrimSpace(req.Text)] {
		opts.cloned = true
	}
	return opts
}

// voiceToken は、キャラが複製した声で話すなら、返事の署名を返す。そうでなければ空
func (s *TextToSpeech) voiceToken(userID string, chara *database.Chara, language string, reply string) string {
	if s == nil || chara == nil || len(s.VoiceTokenKey) == 0 || s.ElevenLabsModel == "" ||
		chara.ElevenLabsVoice == nil || chara.ElevenLabsVoice.VoiceID == "" || reply == "" {
		return ""
	}
	return signVoiceToken(s.VoiceTokenKey, userID, chara.CharaID, language, reply, time.Now())
}

// usesGeminiTTS は、サーバ (Gemini TTS) で声を作るキャラか (VOICEVOX のキャラは端末内で合成する)
func usesGeminiTTS(chara database.Chara, voiceID string) bool {
	return isConversationChara(chara) && (chara.ConversationTypeOf() == database.ConversationTypeGemini || voiceID != "")
}

// synthesizeForChara は認証済みのユーザーとキャラで text を合成する。/chat が最初の声を一緒に返すときにも使う
func (s *TextToSpeech) synthesizeForChara(ctx context.Context, user database.User, chara database.Chara, text string, voiceID string, opts ttsOptions) (tts.Audio, error) {
	if s.Client == nil {
		return tts.Audio{}, ErrTTSNotConfigured
	}
	if s.PremiumOnly && !user.PremiumPlan {
		return tts.Audio{}, ErrTTSPremiumRequired
	}
	charaID := chara.CharaID
	if !usesGeminiTTS(chara, voiceID) {
		return tts.Audio{}, invalidValue("tts: chara does not use gemini tts", slog.String("chara", charaID))
	}
	voice, err := myCharaVoice(chara, voiceID, s.Voice)
	if err != nil {
		return tts.Audio{}, err
	}
	if voiceID == "" && opts.cloned {
		voice = elevenLabsVoiceOf(chara, voice, s.ElevenLabsModel)
		voice.Language = elevenLabsLanguage(opts.language)
	}

	// 一覧外の声など、合成できない設定で利用枠を減らさない。
	if err := s.Usage.Use(user, 0, utf8.RuneCountInString(text), time.Now()); err != nil {
		return tts.Audio{}, err
	}

	start := time.Now()
	audio, err := s.Client.Synthesize(ctx, text, voice)
	if err != nil {
		return tts.Audio{}, err
	}
	slog.Info("tts",
		slog.String("chara", charaID), slog.String("provider", voice.Provider), slog.String("voice", voice.Name), slog.String("model", voice.Model),
		slog.Int("chars", utf8.RuneCountInString(text)), slog.Float64("audio_seconds", audio.Seconds),
		slog.Int64("elapsed_ms", time.Since(start).Milliseconds()))
	return audio, nil
}

// elevenLabsVoiceOf は、キャラに ElevenLabs の声があり、モデルが決まっていれば、ElevenLabs の声にする。
// どちらかがなければ voice (Gemini の声) のまま。ElevenLabs で作れなかったときは voice で読み直す。
func elevenLabsVoiceOf(chara database.Chara, voice tts.Voice, model string) tts.Voice {
	v := chara.ElevenLabsVoice
	if v == nil || v.VoiceID == "" || model == "" {
		return voice
	}
	fallback := voice
	return tts.Voice{Provider: tts.ProviderElevenLabs, Model: model, Name: v.VoiceID, Stability: v.Stability, Similarity: v.Similarity, Fallback: &fallback}
}

// elevenLabsLanguage は会話の言語を ElevenLabs の言語コード (ISO 639-1) にする。
func elevenLabsLanguage(language string) string {
	switch language {
	case database.LanguageChineseSimplified, database.LanguageChineseTraditional:
		return "zh"
	case "":
		return ""
	}
	if database.IsSupportedLanguage(language) {
		return language
	}
	return ""
}

// voiceOf はキャラの声を返す。キャラに設定がなければ既定の声を使う。
func voiceOf(chara database.Chara, defaultVoice tts.Voice) tts.Voice {
	voice := defaultVoice
	if chara.GeminiVoice != "" {
		voice.Name = chara.GeminiVoice
	}
	if chara.GeminiVoiceStyle != "" {
		voice.Style = chara.GeminiVoiceStyle
	}
	return voice
}
