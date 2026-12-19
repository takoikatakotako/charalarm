package service

import (
	"crypto/hmac"
	"crypto/sha256"
	"encoding/base64"
	"fmt"
	"strconv"
	"strings"
	"time"
)

// 声の署名 (voiceToken)。
// 複製した声 (ElevenLabs の elevenLabsVoice) で読むのは、サーバが作ったそのキャラの返事と、決まった相づちだけにする
// (声の持ち主の了承の範囲)。/chat が返事に署名を付け、/tts は署名と返事の全文を受け取って、読む文が返事の一部かを確かめる。
// 署名のない文は、キャラの Gemini の声で読む。

// voiceTokenLifetime は署名の有効時間。電話の長さ (最長でも数分) より十分長くする
const voiceTokenLifetime = 30 * time.Minute

// NewVoiceTokenKey は ElevenLabs の API キーから署名の鍵を作る (秘密の値を増やさない)。
func NewVoiceTokenKey(elevenLabsAPIKey string) []byte {
	mac := hmac.New(sha256.New, []byte(elevenLabsAPIKey))
	mac.Write([]byte("charalarm-voice-token-v1"))
	return mac.Sum(nil)
}

func voiceTokenMAC(key []byte, userID, charaID, language string, expires int64, reply string) string {
	mac := hmac.New(sha256.New, key)
	fmt.Fprintf(mac, "%s\n%s\n%s\n%d\n%s", userID, charaID, language, expires, reply)
	return base64.RawURLEncoding.EncodeToString(mac.Sum(nil))
}

// signVoiceToken は返事に署名する。形は "v1.<期限 (unix 秒)>.<言語>.<署名>"
func signVoiceToken(key []byte, userID, charaID, language, reply string, now time.Time) string {
	expires := now.Add(voiceTokenLifetime).Unix()
	return fmt.Sprintf("v1.%d.%s.%s", expires, language, voiceTokenMAC(key, userID, charaID, language, expires, reply))
}

// verifyVoiceToken は署名を確かめ、返事の言語を返す。
func verifyVoiceToken(key []byte, token, userID, charaID, reply string, now time.Time) (string, bool) {
	parts := strings.Split(token, ".")
	if len(key) == 0 || len(parts) != 4 || parts[0] != "v1" {
		return "", false
	}
	expires, err := strconv.ParseInt(parts[1], 10, 64)
	if err != nil || now.Unix() > expires {
		return "", false
	}
	want := voiceTokenMAC(key, userID, charaID, parts[2], expires, reply)
	if !hmac.Equal([]byte(want), []byte(parts[3])) {
		return "", false
	}
	return parts[2], true
}

// isPartOfReply は、読む文が返事の一部か。端末は返事の頭の表情の印を外し、文ごとに分けて送るので、空白を除いて含まれるかで見る
func isPartOfReply(text, reply string) bool {
	t := strings.Join(strings.Fields(text), "")
	return t != "" && strings.Contains(strings.Join(strings.Fields(reply), ""), t)
}

// backchannelPhrases は、端末が署名なしで送る相づち (BackchannelVoices.phrases と同じ)。
// 決まった短い言葉なので、複製した声で読んでよい
var backchannelPhrases = map[string]bool{
	"うんうん。": true, "なるほど。": true, "うん。": true, "へえ。": true,
	"Mm-hmm.": true, "I see.": true, "Oh, okay.": true,
	"嗯嗯。": true, "原来如此。": true, "原來如此。": true, "哦。": true,
	"응응.": true, "그렇구나.": true, "아하.": true,
	"Ajá.": true, "Ya veo.": true, "Mm.": true,
	"Je vois.": true, "Ah d'accord.": true,
	"Mhm.": true, "Verstehe.": true, "Ah, okay.": true,
}
