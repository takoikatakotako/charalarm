package database

const (
	CharaTableName    = "chara-table"
	CharaTableCharaID = "charaID"
	// CharaTableConversationStyles は言語ごとの話し方 (ConversationStyles)
	CharaTableConversationStyles = "conversationStyles"
)

type Chara struct {
	CharaID     string                     `dynamodbav:"charaID"`
	Enable      bool                       `dynamodbav:"enable"`
	CreatedAt   string                     `dynamodbav:"created_at"`
	UpdatedAd   string                     `dynamodbav:"updated_at"`
	Name        string                     `dynamodbav:"name"`
	Description string                     `dynamodbav:"description"`
	Profiles    []CharaProfile             `dynamodbav:"profiles"`
	Expressions map[string]CharaExpression `dynamodbav:"expressions"`
	Calls       []CharaCall                `dynamodbav:"calls"`

	// DisplayOrder は一覧の表示順 (昇順)。
	DisplayOrder int `dynamodbav:"displayOrder"`

	// PortraitFileName はキャラ選びのカードに出す絵 (背景が透けた上半身か顔) のファイル名。空ならアプリが立ち絵を使う。
	PortraitFileName string `dynamodbav:"portraitFileName"`

	// Preset は「自分のキャラ」の土台になるキャラ (置き換え用キャラ)。ふつうのキャラ一覧やランダムのアラームには出さず、
	// /chara/presets で返す。ユーザーは見た目・名前・性格・会話の声を端末で選ぶ。
	// 性格と声の設定は会話のリクエストにだけ付ける。未指定の声と録音ボイスはこのキャラの設定を使う。
	Preset bool `dynamodbav:"preset"`

	// AppearanceType は見た目のタイプ。空なら illustration。AppearanceTypeOf で読む。
	AppearanceType string `dynamodbav:"appearanceType"`
	// VRMFileName は appearanceType が vrm のときの 3D モデルのファイル名。
	VRMFileName string `dynamodbav:"vrmFileName"`
	// VRMSettings は 3D モデルの口パク・表情の動き方 (#366)。書いていない項目はアプリ (viewer.js) がモデルを見て決めるか既定値を使う
	VRMSettings *VRMSettings `dynamodbav:"vrmSettings,omitempty"`
	// Live2DFileName は Live2D のモデルの入口 (model3.json) の、キャラのフォルダからのパス (例: live2d-20261224/Yui.model3.json)。
	// モデルのほかのファイルは model3.json と同じフォルダに置く。モデルを更新するときはフォルダの名前を変える (端末はフォルダごとキャッシュする)
	Live2DFileName string `dynamodbav:"live2DFileName"`

	// ConversationType は会話のタイプ。空なら古い項目から導く。ConversationTypeOf で読む。
	ConversationType string `dynamodbav:"conversationType"`
	// ConversationPrompt は人格 (性格・好きなもの・ユーザーとの関係・してはいけないこと)。どの言語でも同じ。PersonaFor で読む。
	ConversationPrompt string `dynamodbav:"conversationPrompt"`
	// ConversationStyles は言語ごとの話し方 (口調・一人称・ユーザーの呼び方など)。キーは言語 (例: "ja")。
	// 会話の言語の分だけを人格に足す。なければ人格だけで話す。
	ConversationStyles map[string]string `dynamodbav:"conversationStyles,omitempty"`
	VoicevoxStyleID    int               `dynamodbav:"voicevoxStyleID"`
	// ConversationLanguages は会話できる言語 (例: ["ja", "en"])。空なら日本語だけ。ConversationLanguagesOf で読む。
	ConversationLanguages []string `dynamodbav:"conversationLanguages"`

	// VoiceProvider は ConversationType より前の項目 ("voicevox" / "gemini")。
	// ConversationType が空のキャラを読むときだけ使う。
	VoiceProvider string `dynamodbav:"voiceProvider"`
	// GeminiVoice は Gemini TTS の声 (例: ja-jp-advisor-5、複製した声なら voice_...)。空ならサーバの既定。
	GeminiVoice string `dynamodbav:"geminiVoice"`
	// GeminiVoiceStyle は Gemini TTS の話し方の指示 (省略可)。
	GeminiVoiceStyle string `dynamodbav:"geminiVoiceStyle"`
	// ElevenLabsVoice は ElevenLabs の声。あれば GeminiVoice より優先して ElevenLabs で合成する。
	ElevenLabsVoice *ElevenLabsVoice `dynamodbav:"elevenLabsVoice,omitempty"`

	// 通話の場面のプロンプト。空ならサーバの既定を使う。
	CallOpeningPrompt       string `dynamodbav:"callOpeningPrompt"`
	CallEndingPrompt        string `dynamodbav:"callEndingPrompt"`
	CallNoInputEndingPrompt string `dynamodbav:"callNoInputEndingPrompt"`
}

// 見た目のタイプ
const (
	// AppearanceTypeIllustration は表情ごとの立ち絵 (expressions の画像)。
	AppearanceTypeIllustration = "illustration"
	// AppearanceTypeVRM は 3D モデル (VRMFileName)。古いアプリ用に立ち絵も持たせる。
	AppearanceTypeVRM = "vrm"
	// AppearanceTypeLive2D は Live2D のモデル (Live2DFileName)。古いアプリ用に立ち絵も持たせる。
	AppearanceTypeLive2D = "live2d"
)

// 会話のタイプ
const (
	// ConversationTypeNone はアラーム専用。録音ボイスで電話をかけるだけ。
	ConversationTypeNone = "none"
	// ConversationTypeVoicevox は端末内の VOICEVOX で合成して会話する。
	ConversationTypeVoicevox = "voicevox"
	// ConversationTypeGemini はサーバの /tts (Gemini TTS) で合成して会話する。
	ConversationTypeGemini = "gemini"
)

// 会話の言語 (BCP 47)
const (
	LanguageJapanese = "ja"
	LanguageEnglish  = "en"
)

// SupportedLanguages は会話に使える言語。
var SupportedLanguages = []string{LanguageJapanese, LanguageEnglish}

// LanguageNames は LLM への指示に使う言語の名前 (英語)。
var LanguageNames = map[string]string{
	LanguageJapanese: "Japanese",
	LanguageEnglish:  "English",
}

// IsSupportedLanguage は会話に使える言語か。
func IsSupportedLanguage(language string) bool {
	for _, l := range SupportedLanguages {
		if l == language {
			return true
		}
	}
	return false
}

// ConversationLanguagesOf は会話できる言語を返す。未設定なら日本語だけ。
// 前に対応していた言語 (中国語など) が保存されていることがあるので、いま使える言語だけにする。
func (c Chara) ConversationLanguagesOf() []string {
	languages := make([]string, 0, len(c.ConversationLanguages))
	for _, l := range c.ConversationLanguages {
		if IsSupportedLanguage(l) {
			languages = append(languages, l)
		}
	}
	if len(languages) == 0 {
		return []string{LanguageJapanese}
	}
	return languages
}

// ConversationLanguageFor はユーザーが選んだ言語で話せればその言語、話せなければキャラの最初の言語を返す。
func (c Chara) ConversationLanguageFor(preferred string) string {
	languages := c.ConversationLanguagesOf()
	for _, l := range languages {
		if l == preferred {
			return l
		}
	}
	return languages[0]
}

// PersonaFor は LLM に渡す人格を返す。共通の人格に、その言語の話し方だけを足す。
func (c Chara) PersonaFor(language string) string {
	style := c.ConversationStyles[language]
	if c.ConversationPrompt == "" || style == "" {
		return c.ConversationPrompt
	}
	return c.ConversationPrompt + "\n\n" + style
}

// AppearanceTypeOf は見た目のタイプを返す。未設定なら illustration。
func (c Chara) AppearanceTypeOf() string {
	if c.AppearanceType == "" {
		return AppearanceTypeIllustration
	}
	return c.AppearanceType
}

// ConversationTypeOf は会話のタイプを返す。
// 未設定なら古い項目から導く: 人格プロンプトが空ならアラーム専用、それ以外は voiceProvider (空なら voicevox)。
func (c Chara) ConversationTypeOf() string {
	if c.ConversationType != "" {
		return c.ConversationType
	}
	if c.ConversationPrompt == "" {
		return ConversationTypeNone
	}
	if c.VoiceProvider == "" {
		return ConversationTypeVoicevox
	}
	return c.VoiceProvider
}

const (
	CharaTapLineTableName    = "chara-tap-line-table"
	CharaTapLineTableCharaID = "charaID"
	CharaTapLineTableLineID  = "lineID"
)

// CharaTapLine はトップでキャラをタップしたときのセリフ。chara-tap-line-table に1行ずつ置く
// (キャラの項目に入れると、言語とセリフが増えたときに項目が大きくなりすぎるため)。
// ボイスは事前に作り、リソース (公開の S3 + CloudFront) に置く。
type CharaTapLine struct {
	CharaID string `dynamodbav:"charaID"`
	ID      string `dynamodbav:"lineID"`
	Text    string `dynamodbav:"text"`
	// VoiceFileName はボイスのファイル名 (tap-<ID>-<中身のハッシュ>.wav。前は tap-<ID>.wav)。まだ作っていなければ空
	VoiceFileName string `dynamodbav:"voiceFileName"`
	// Theme は作ったときのテーマ (morning / christmas など)。空ならいつでも
	Theme string           `dynamodbav:"theme"`
	When  CharaTapLineWhen `dynamodbav:"when"`
	// Language はセリフの言語 (SupportedLanguages のどれか)。空なら日本語。LanguageOf で読む
	Language string `dynamodbav:"language"`
}

// LanguageOf はセリフの言語を返す。未設定なら日本語。
func (l CharaTapLine) LanguageOf() string {
	if l.Language == "" {
		return LanguageJapanese
	}
	return l.Language
}

// CharaTapLineWhen はセリフを流す条件。空の項目は条件にしない (全部空ならいつでも)。
type CharaTapLineWhen struct {
	// Dates は日付 ("MM-DD")。どれかに当たれば流す
	Dates []string `dynamodbav:"dates"`
	// Hours は時間帯 [開始, 終了) (0〜24)。開始 > 終了なら日をまたぐ (例: [22, 5])
	Hours []int `dynamodbav:"hours"`
	// Weekdays は曜日 (0 = 日曜)
	Weekdays []int `dynamodbav:"weekdays"`
}

type CharaProfile struct {
	Title string `dynamodbav:"title"`
	Name  string `dynamodbav:"name"`
	URL   string `dynamodbav:"url"`
}

type CharaResource struct {
	FileName string `dynamodbav:"fileName"`
}

type CharaExpression struct {
	ImageFileNames []string `dynamodbav:"imageFileNames"`
	VoiceFileNames []string `dynamodbav:"voiceFileNames"`
}

type CharaCall struct {
	Message       string `dynamodbav:"message"`
	VoiceFileName string `dynamodbav:"voiceFileName"`
}

// VRMSettings は 3D モデルの口パク・表情の動き方 (#366)。モデルごとに違うので、見た目ごとに持つ。
// どの項目も省略でき、省略した項目はアプリ (viewer.js) がモデルを見て決めるか既定値を使う。
// 管理画面・API・アプリで同じ形 (JSON の名前は viewer.js の設定と同じ) にする
type VRMSettings struct {
	// MouthExpression は口パクに使う表情の名前 (例: aa)
	MouthExpression *string `json:"mouthExpression,omitempty" dynamodbav:"mouthExpression,omitempty"`
	// MouthMaxOpen は口の開き具合の上限 (0〜1)
	MouthMaxOpen *float64 `json:"mouthMaxOpen,omitempty" dynamodbav:"mouthMaxOpen,omitempty"`
	// MouthOpenSpeed・MouthCloseSpeed は口の開く・閉じる速さ (1〜60)
	MouthOpenSpeed  *float64 `json:"mouthOpenSpeed,omitempty" dynamodbav:"mouthOpenSpeed,omitempty"`
	MouthCloseSpeed *float64 `json:"mouthCloseSpeed,omitempty" dynamodbav:"mouthCloseSpeed,omitempty"`
	// SmileExpressions はふだんの微笑みの口の表情の名前 (前から順に、モデルにあるものを使う)
	SmileExpressions []string `json:"smileExpressions,omitempty" dynamodbav:"smileExpressions,omitempty"`
	// SmileWeight は微笑みの口の強さ (0〜1)
	SmileWeight *float64 `json:"smileWeight,omitempty" dynamodbav:"smileWeight,omitempty"`
	// SpeakingEmotionDamping は話しているあいだ表情を弱める割合 (0〜1)
	SpeakingEmotionDamping *float64 `json:"speakingEmotionDamping,omitempty" dynamodbav:"speakingEmotionDamping,omitempty"`
}

// ElevenLabsVoice は ElevenLabs で合成するときの声の設定。
type ElevenLabsVoice struct {
	// VoiceID は ElevenLabs の声の ID (複製した声など)。
	VoiceID string `dynamodbav:"voiceID"`
	// Stability・Similarity は声の安定度と似せ具合 (0〜1)。なければ ElevenLabs の既定。
	Stability  *float64 `dynamodbav:"stability,omitempty"`
	Similarity *float64 `dynamodbav:"similarity,omitempty"`
}
