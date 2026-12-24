package output

import "github.com/takoikatakotako/charalarm/infrastructure/database"

type Chara struct {
	CharaID     string `json:"charaID"`
	Enable      bool   `json:"enable"`
	Name        string `json:"name"`
	CreatedAt   string `json:"createdAt"`
	UpdatedAt   string `json:"updatedAt"`
	Description string `json:"description"`
	// PortraitImageURL はキャラ選びのカードに出す絵 (背景が透けた上半身か顔)。無いキャラは空で、アプリは立ち絵を使う
	PortraitImageURL string                     `json:"portraitImageURL,omitempty"`
	Profiles         []CharaProfile             `json:"profiles"`
	Resources        []CharaResource            `json:"resources"`
	Expression       map[string]CharaExpression `json:"expressions"`
	Calls            []CharaCall                `json:"calls"`
	// Appearance は既定の見た目 (古いアプリ用)。Appearances は選べる見た目で、先頭が既定。
	Appearance  CharaAppearance   `json:"appearance"`
	Appearances []CharaAppearance `json:"appearances"`
	// TapLines はトップでキャラをタップしたときのセリフ (ボイスができているものだけ)。古いアプリは読まない
	TapLines []CharaTapLine `json:"tapLines"`
	// Conversation は会話に対応するキャラだけが持つ。
	Conversation *CharaConversation `json:"conversation,omitempty"`
}

// CharaTapLine はタップしたときのセリフ。端末が When を見て、今の日時に合うものを選んで流す。
type CharaTapLine struct {
	// Language はセリフの言語 ("ja" / "en")。端末は会話の言語に合うセリフを流す
	Language     string           `json:"language"`
	Text         string           `json:"text"`
	VoiceFileURL string           `json:"voiceFileURL"`
	When         CharaTapLineWhen `json:"when"`
}

// CharaTapLineWhen はセリフを流す条件。空の項目は条件にしない。
type CharaTapLineWhen struct {
	// Dates は日付 ("MM-DD")
	Dates []string `json:"dates"`
	// Hours は時間帯 [開始, 終了)。開始 > 終了なら日をまたぐ
	Hours []int `json:"hours"`
	// Weekdays は曜日 (0 = 日曜)
	Weekdays []int `json:"weekdays"`
}

// CharaAppearance は見た目。Type が vrm のときは ModelFileURL に 3D モデル、live2d のときは Live2D のモデルの入口 (model3.json) がある。
// 古いアプリは見ないので、vrm・live2d のキャラも expressions に立ち絵を持たせる。
type CharaAppearance struct {
	// Type は "illustration"、"vrm" か "live2d"。
	Type         string `json:"type"`
	ModelFileURL string `json:"modelFileURL,omitempty"`
	// VRMSettings は 3D モデルの口パク・表情の動き方 (#366)。無ければアプリがモデルを見て決める
	VRMSettings *database.VRMSettings `json:"vrmSettings,omitempty"`
}

// CharaConversation は会話の設定。キャラの人格プロンプトと Gemini の声はサーバだけが持つ。
type CharaConversation struct {
	// VoiceProvider は "voicevox" (端末内で合成) か "gemini" (/tts で合成)。
	VoiceProvider   string `json:"voiceProvider"`
	VoicevoxStyleID int    `json:"voicevoxStyleID"`
	// Languages は会話できる言語 ("ja" / "en")。先頭がキャラの第一言語。
	Languages           []string `json:"languages"`
	OpeningPrompt       string   `json:"openingPrompt"`
	EndingPrompt        string   `json:"endingPrompt"`
	NoInputEndingPrompt string   `json:"noInputEndingPrompt"`
}

type CharaProfile struct {
	Title string `json:"title"`
	Name  string `json:"name"`
	URL   string `json:"url"`
}

type CharaResource struct {
	FileURL string `json:"fileURL"`
}

type CharaExpression struct {
	ImageFileURLs []string `json:"imageFileURLs"`
	VoiceFileURLs []string `json:"voiceFileURLs"`
}

type CharaCall struct {
	Message       string `json:"message"`
	VoiceFileName string `json:"voiceFileName"`
	VoiceFileURL  string `json:"voiceFileURL"`
}
