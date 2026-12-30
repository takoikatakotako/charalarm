package service

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
)

func TestCheckTapLineSensitive(t *testing.T) {
	assert.NoError(t, checkTapLineSensitive("メリークリスマス！今日は少しだけ、のんびりしましょうね。"))
	assert.NoError(t, checkTapLineSensitive("10時になったら休憩しましょう。"))

	for _, text := range []string{
		"連絡は shiori@example.com までどうぞ",
		"詳しくは https://example.com を見てね",
		"www.example.com にアクセスして",
		"電話は 090-1234-5678 です",
		"番号は 1234567 です",
	} {
		assert.ErrorIs(t, checkTapLineSensitive(text), ErrInvalidChara, text)
	}
}

func TestParseTapLineDrafts(t *testing.T) {
	texts, err := parseTapLineDrafts("```json\n[\"おはようございます。\", \" 今日もいい朝ですね。 \"]\n```")
	assert.NoError(t, err)
	assert.Equal(t, []string{"おはようございます。", "今日もいい朝ですね。"}, texts)

	_, err = parseTapLineDrafts("ごめんなさい、書けませんでした")
	assert.Error(t, err)
}

func TestValidateTapLine(t *testing.T) {
	valid := database.CharaTapLine{ID: "a1b2c3d4e5f6", Text: "おはようございます。", Theme: "morning", When: database.CharaTapLineWhen{Hours: []int{5, 11}}}
	assert.NoError(t, validateTapLine(valid))

	// 日をまたぐ時間帯
	line := valid
	line.When = database.CharaTapLineWhen{Hours: []int{23, 5}}
	assert.NoError(t, validateTapLine(line))

	for name, line := range map[string]database.CharaTapLine{
		"ID が使えない": {ID: "../x", Text: "a"},
		"文が空":      {ID: "a1b2c3d4e5f6", Text: ""},
		"知らないテーマ":  {ID: "a1b2c3d4e5f6", Text: "a", Theme: "birthday-party"},
		"日付の形が違う":  {ID: "a1b2c3d4e5f6", Text: "a", When: database.CharaTapLineWhen{Dates: []string{"12/25"}}},
		"時間帯が1つだけ": {ID: "a1b2c3d4e5f6", Text: "a", When: database.CharaTapLineWhen{Hours: []int{5}}},
		"時間帯が範囲の外": {ID: "a1b2c3d4e5f6", Text: "a", When: database.CharaTapLineWhen{Hours: []int{5, 25}}},
		"曜日が範囲の外":  {ID: "a1b2c3d4e5f6", Text: "a", When: database.CharaTapLineWhen{Weekdays: []int{7}}},
	} {
		assert.ErrorIs(t, validateTapLine(line), ErrInvalidChara, name)
	}
}

// 管理画面は一覧を丸ごと送る。対応をやめた言語のセリフが残っていても、ほかのセリフを保存できる
func TestPlanTapLinesKeepsUnsupportedLanguage(t *testing.T) {
	const charaID = "com.charalarm.shiori"
	german := database.CharaTapLine{CharaID: charaID, ID: "aaaaaaaaaaaa", Text: "Guten Morgen!", Language: "de", VoiceFileName: "tap-a.wav"}
	japanese := database.CharaTapLine{CharaID: charaID, ID: "bbbbbbbbbbbb", Text: "おはよう。", Language: "ja", VoiceFileName: "tap-b.wav"}
	english := database.CharaTapLine{CharaID: charaID, ID: "cccccccccccc", Text: "Good morning!", Language: "en", VoiceFileName: "tap-c.wav"}
	current := []database.CharaTapLine{german, japanese, english}

	// 管理画面からはボイスの名前が来ない
	unchanged := german
	unchanged.VoiceFileName = ""
	edited := japanese
	edited.Text = "おはようございます。"
	saved, changed, removed, err := planTapLines(charaID, current, []database.CharaTapLine{unchanged, edited})
	assert.NoError(t, err)
	edited.VoiceFileName = ""
	assert.Equal(t, []database.CharaTapLine{german, edited}, saved)
	assert.Equal(t, []database.CharaTapLine{edited}, changed)
	assert.Equal(t, []database.CharaTapLine{english}, removed)

	// 対応をやめた言語のセリフは、書き換えることも足すこともできない
	rewritten := german
	rewritten.Text = "Guten Tag!"
	added := german
	added.ID = ""
	for name, line := range map[string]database.CharaTapLine{"書き換え": rewritten, "追加": added} {
		_, _, _, err = planTapLines(charaID, current, []database.CharaTapLine{line})
		assert.ErrorIs(t, err, ErrInvalidChara, name)
	}

	// 変わっていないセリフでも、ID の重なりは通さない
	_, _, _, err = planTapLines(charaID, current, []database.CharaTapLine{german, german})
	assert.ErrorIs(t, err, ErrInvalidChara)
}

// 日付は 1 つずつ比べる。カンマでつないだ不正な日付を「変更なし」として通さない
func TestPlanTapLinesChecksJoinedDates(t *testing.T) {
	const charaID = "com.charalarm.shiori"
	christmas := database.CharaTapLine{CharaID: charaID, ID: "aaaaaaaaaaaa", Text: "メリークリスマス！", Language: "ja", When: database.CharaTapLineWhen{Dates: []string{"12-24", "12-25"}}}
	current := []database.CharaTapLine{christmas}

	joined := christmas
	joined.When.Dates = []string{"12-24,12-25"}
	_, _, _, err := planTapLines(charaID, current, []database.CharaTapLine{joined})
	assert.ErrorIs(t, err, ErrInvalidChara)

	// 条件の空の配列と未設定は同じ (書き直さない)
	same := christmas
	same.When.Hours, same.When.Weekdays = []int{}, []int{}
	_, changed, _, err := planTapLines(charaID, current, []database.CharaTapLine{same})
	assert.NoError(t, err)
	assert.Empty(t, changed)
}

func TestTapLineThemes(t *testing.T) {
	// テーマの条件は、保存するときの入力チェックを通る
	for _, theme := range TapLineThemes {
		assert.NoError(t, validateTapLine(database.CharaTapLine{ID: "a1b2c3d4e5f6", Text: "a", Theme: theme.Key, When: theme.When}), theme.Key)
	}
	christmas, ok := findTapLineTheme("christmas")
	assert.True(t, ok)
	assert.Equal(t, []string{"12-24", "12-25"}, christmas.When.Dates)
}

func TestIsTapLineInLanguage(t *testing.T) {
	assert.True(t, isTapLineInLanguage("おはようございます。", "ja"))
	assert.True(t, isTapLineInLanguage("Good morning! Did you sleep well?", "en"))
	assert.False(t, isTapLineInLanguage("おはようございます。", "en"))
	assert.False(t, isTapLineInLanguage("Good morning、主様。", "en"))
	assert.False(t, isTapLineInLanguage("좋은 아침이에요.", "en"))
}

// ボイスのファイル名は中身で変わる。作り直したら名前が変わり、端末が新しい声を取りに行く
func TestTapLineVoiceFileName(t *testing.T) {
	first := tapLineVoiceFileName("morning-01", []byte("voice-1"))
	assert.Regexp(t, `^tap-morning-01-[0-9a-f]{8}\.wav$`, first)
	assert.Equal(t, first, tapLineVoiceFileName("morning-01", []byte("voice-1")))
	assert.NotEqual(t, first, tapLineVoiceFileName("morning-01", []byte("voice-2")))
}

func TestTapLinePersona(t *testing.T) {
	styles := map[string]string{"ja": "廓言葉で話す。", "en": "Speak gently."}
	assert.Equal(t, "鬼の末裔です。\n\nSpeak gently.", tapLinePersona(database.Chara{Name: "紅葉", ConversationPrompt: "鬼の末裔です。", ConversationStyles: styles}, "en"))
	// 会話しないキャラでも、話し方を使う
	assert.Equal(t, "キャラクターの名前: 紅葉\n鬼の少女\n\n廓言葉で話す。", tapLinePersona(database.Chara{Name: "紅葉", Description: "鬼の少女", ConversationStyles: styles}, "ja"))
	assert.Equal(t, "キャラクターの名前: 紅葉\n鬼の少女", tapLinePersona(database.Chara{Name: "紅葉", Description: "鬼の少女"}, "ja"))
}
