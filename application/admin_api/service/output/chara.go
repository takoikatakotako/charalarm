package output

import "github.com/takoikatakotako/charalarm/infrastructure/database"

type CharaProfile struct {
	Title string
	Name  string
	URL   string
}

type CharaCall struct {
	Message       string
	VoiceFileName string
}

type CharaExpression struct {
	ImageFileNames []string
	VoiceFileNames []string
}

type Chara struct {
	CharaID     string
	CreatedAt   string
	UpdatedAt   string
	Calls       []CharaCall
	Expressions map[string]CharaExpression
	Settings    CharaSettings
}

// CharaSettings は管理画面で編集する項目。キャラの追加と編集で同じものを使う。
// calls と expressions はリソースのアップロードと一緒に別で編集する。
type CharaSettings struct {
	Enable       bool
	Name         string
	Description  string
	Profiles     []CharaProfile
	DisplayOrder int
	// Preset は「自分のキャラ」の土台になるキャラか
	Preset bool
	// PortraitFileName はキャラ選びのカードに出す絵 (背景が透けた上半身か顔) のファイル名
	PortraitFileName string

	// AppearanceType は "illustration"、"vrm" か "live2d"。vrm のときは VRMFileName、live2d のときは Live2DFileName を使う。
	AppearanceType string
	VRMFileName    string
	// Live2DFileName は Live2D のモデルの入口 (model3.json) の、キャラのフォルダからのパス
	Live2DFileName string
	// VRMSettings は 3D モデルの口パク・表情の動き方 (#366)
	VRMSettings *database.VRMSettings

	// ConversationType は "none" (アラーム専用)、"voicevox"、"gemini"。
	ConversationType   string
	ConversationPrompt string
	// ConversationStyles は言語ごとの話し方。保存では、入っている言語だけを変える (空ならその言語の話し方を消す)
	ConversationStyles map[string]string
	VoicevoxStyleID    int
	// ConversationLanguages は会話できる言語 ("ja" / "en")。先頭が第一言語
	ConversationLanguages []string
	GeminiVoice           string
	GeminiVoiceStyle      string
	// 通話の場面のプロンプト。空なら API がサーバの既定を使う。
	CallOpeningPrompt       string
	CallEndingPrompt        string
	CallNoInputEndingPrompt string
}
