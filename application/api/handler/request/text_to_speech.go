package request

// TextToSpeech は /tts のリクエストボディ。
// 通常のキャラの声はサーバで決める。プリセットでは公開一覧の声を選べる。
type TextToSpeech struct {
	CharaID string `json:"charaID"`
	Text    string `json:"text"`
	// VoiceID can select a public catalog voice only for a preset character.
	VoiceID string `json:"voiceID"`
	// Language は会話の言語 (例: ja)。相づちなど、署名のない文の読み方に使う (省略可)
	Language string `json:"language"`
	// Reply と VoiceToken は /chat が返した返事の全文と署名 (voiceToken)。Text がその一部なら、キャラの複製した声で読む
	Reply      string `json:"reply"`
	VoiceToken string `json:"voiceToken"`
}
