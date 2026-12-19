package service

import (
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
)

func TestVoiceToken(t *testing.T) {
	key := NewVoiceTokenKey("sk_test")
	now := time.Date(2026, 12, 19, 9, 0, 0, 0, time.UTC)
	reply := "[smile]おはよう！今日は十時から打ち合わせだよ。"
	token := signVoiceToken(key, "user", "com.charalarm.yui", "ja", reply, now)

	language, ok := verifyVoiceToken(key, token, "user", "com.charalarm.yui", reply, now.Add(10*time.Minute))
	assert.True(t, ok)
	assert.Equal(t, "ja", language)

	_, ok = verifyVoiceToken(key, token, "user", "com.charalarm.yui", reply+"あ", now)
	assert.False(t, ok, "返事を変えたら通らない")
	_, ok = verifyVoiceToken(key, token, "other", "com.charalarm.yui", reply, now)
	assert.False(t, ok, "ほかのユーザーでは通らない")
	_, ok = verifyVoiceToken(key, token, "user", "com.charalarm.shiori", reply, now)
	assert.False(t, ok, "ほかのキャラでは通らない")
	_, ok = verifyVoiceToken(NewVoiceTokenKey("sk_other"), token, "user", "com.charalarm.yui", reply, now)
	assert.False(t, ok, "ほかの鍵では通らない")
	_, ok = verifyVoiceToken(key, token, "user", "com.charalarm.yui", reply, now.Add(31*time.Minute))
	assert.False(t, ok, "期限が切れたら通らない")
	_, ok = verifyVoiceToken(nil, token, "user", "com.charalarm.yui", reply, now)
	assert.False(t, ok, "鍵がなければ通らない")
	_, ok = verifyVoiceToken(key, "v1.x", "user", "com.charalarm.yui", reply, now)
	assert.False(t, ok)
}

func TestIsPartOfReply(t *testing.T) {
	reply := "[smile]おはよう！今日は十時から\n打ち合わせだよ。"
	assert.True(t, isPartOfReply("おはよう！", reply))
	assert.True(t, isPartOfReply("今日は十時から打ち合わせだよ。", reply), "改行や空白の違いは見ない")
	assert.False(t, isPartOfReply("好きって言って。", reply))
	assert.False(t, isPartOfReply("  ", reply))
}

func TestTTSOptionsOf(t *testing.T) {
	s := &TextToSpeech{VoiceTokenKey: NewVoiceTokenKey("sk_test"), ElevenLabsModel: "eleven_v4_turbo"}
	yui := &database.Chara{CharaID: "com.charalarm.yui", ElevenLabsVoice: &database.ElevenLabsVoice{VoiceID: "voice123"}}
	reply := "おはよう！今日もがんばろうね。"
	token := s.voiceToken("user", yui, "ja", reply)
	assert.NotEmpty(t, token)

	opts := s.ttsOptionsOf("user", TTSRequest{CharaID: yui.CharaID, Text: "今日もがんばろうね。", Reply: reply, VoiceToken: token, Language: "en"})
	assert.Equal(t, ttsOptions{language: "ja", cloned: true}, opts, "署名した返事の一部なら複製した声。言語は署名のもの")

	opts = s.ttsOptionsOf("user", TTSRequest{CharaID: yui.CharaID, Text: "好きって言って。", Reply: reply, VoiceToken: token, Language: "ja"})
	assert.False(t, opts.cloned, "返事にない文は複製した声で読まない")
	opts = s.ttsOptionsOf("user", TTSRequest{CharaID: yui.CharaID, Text: "今日もがんばろうね。", Language: "ja"})
	assert.Equal(t, ttsOptions{language: "ja"}, opts, "署名がなければ Gemini の声")
	opts = s.ttsOptionsOf("user", TTSRequest{CharaID: yui.CharaID, Text: "うんうん。", Language: "ja"})
	assert.True(t, opts.cloned, "決まった相づちは複製した声")

	assert.Empty(t, s.voiceToken("user", &database.Chara{CharaID: "com.charalarm.shiori"}, "ja", reply), "複製した声のないキャラには署名しない")
	assert.Empty(t, (&TextToSpeech{}).voiceToken("user", yui, "ja", reply), "鍵のない環境では署名しない")
}

func TestElevenLabsLanguage(t *testing.T) {
	assert.Equal(t, "ja", elevenLabsLanguage("ja"))
	assert.Equal(t, "zh", elevenLabsLanguage("zh-Hant"))
	assert.Equal(t, "", elevenLabsLanguage(""))
	assert.Equal(t, "", elevenLabsLanguage("xx"))
}
