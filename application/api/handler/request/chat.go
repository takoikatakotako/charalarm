package request

import "github.com/takoikatakotako/charalarm/api/service"

// ChatMessage は会話の1メッセージ (role: system/user/assistant/tool)。
type ChatMessage struct {
	Role    string `json:"role"`
	Content string `json:"content"`
	// ToolCalls は assistant が端末の道具を呼んだとき (/chat が返した calls をそのまま入れる)。
	ToolCalls []ChatToolCall `json:"toolCalls"`
	// ToolCallID は role が tool のとき、どの呼び出しの結果か。
	ToolCallID string `json:"toolCallID"`
}

// ChatToolCall は道具の呼び出し。signature は /chat が返したものをそのまま送り返す。
type ChatToolCall struct {
	ID        string         `json:"id"`
	Name      string         `json:"name"`
	Arguments map[string]any `json:"arguments"`
	Signature string         `json:"signature"`
}

// ChatContext は端末から渡すその場の情報。
type ChatContext struct {
	// Now は端末の現在時刻 (RFC 3339)。
	Now string `json:"now"`
	// TimeZone は端末のタイムゾーン (例: Asia/Tokyo)。
	TimeZone string `json:"timeZone"`
}

// Chat は /chat のリクエストボディ。
// CharaID を指定すると、そのキャラの人格プロンプトをサーバ側で先頭に付与する。
// Memory は端末に保存してあるキャラごとの記憶 (サーバには保存しない)。
type Chat struct {
	CharaID string                   `json:"charaID"`
	MyChara *service.MyCharaSettings `json:"myChara"`
	// Language はユーザーが選んだ会話の言語 ("ja" / "en")。省略すると日本語。キャラが話せなければキャラの言語になる。
	Language string `json:"language"`
	// Capabilities は端末で使える道具 (例: calendar.read)。許可がないものは含めない。
	Capabilities []string `json:"capabilities"`
	// Voice は返事の最初の文の声も一緒にほしいか。古いアプリは送らない (false)
	Voice bool `json:"voice"`
	// SignedVoice は、端末が声の署名 (voiceToken) を /tts に送り返せるか。古いアプリは送らない (false)
	SignedVoice bool `json:"signedVoice"`
	// TodayEvents は今日の予定 (タイトルと時刻の JSON)。電話の最初のひとことで、ユーザーが設定でオンにしているときだけ送られる
	TodayEvents string `json:"todayEvents"`
	// WeatherRegion は天気を伝える地域 (都道府県コード "01"〜"47")。電話の最初のひとことで、ユーザーが設定で地域を選んでいるときだけ送られる
	WeatherRegion string        `json:"weatherRegion"`
	Memory        string        `json:"memory"`
	Context       *ChatContext  `json:"context"`
	Messages      []ChatMessage `json:"messages"`
}
