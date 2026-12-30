package service

import (
	"reflect"
	"testing"

	"github.com/aws/aws-sdk-go-v2/feature/dynamodb/attributevalue"
	"github.com/stretchr/testify/assert"
	"github.com/takoikatakotako/charalarm/admin_api/service/output"
	"github.com/takoikatakotako/charalarm/infrastructure"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
)

func TestValidateCharaSettings(t *testing.T) {
	valid := output.CharaSettings{
		Name:             "結衣",
		AppearanceType:   database.AppearanceTypeIllustration,
		ConversationType: database.ConversationTypeNone,
	}

	t.Run("アラーム専用の立ち絵のキャラ", func(t *testing.T) {
		assert.NoError(t, validateCharaSettings(valid))
	})

	t.Run("名前は必須", func(t *testing.T) {
		s := valid
		s.Name = ""
		assert.ErrorIs(t, validateCharaSettings(s), ErrInvalidChara)
	})

	t.Run("知らないタイプは受け付けない", func(t *testing.T) {
		s := valid
		s.AppearanceType = "spine"
		assert.ErrorIs(t, validateCharaSettings(s), ErrInvalidChara)

		s = valid
		s.ConversationType = "openai"
		assert.ErrorIs(t, validateCharaSettings(s), ErrInvalidChara)
	})

	t.Run("会話するキャラには人格プロンプトと言語が要る", func(t *testing.T) {
		s := valid
		s.ConversationType = database.ConversationTypeGemini
		s.ConversationLanguages = []string{"ja", "en"}
		assert.ErrorIs(t, validateCharaSettings(s), ErrInvalidChara)

		s.ConversationPrompt = "新キャラ"
		assert.NoError(t, validateCharaSettings(s))

		s.ConversationLanguages = nil
		assert.ErrorIs(t, validateCharaSettings(s), ErrInvalidChara)

		s.ConversationLanguages = []string{"xx"}
		assert.ErrorIs(t, validateCharaSettings(s), ErrInvalidChara)
	})

	t.Run("VOICEVOX は日本語だけ", func(t *testing.T) {
		s := valid
		s.ConversationType = database.ConversationTypeVoicevox
		s.ConversationPrompt = "ずんだもん"
		s.ConversationLanguages = []string{"ja"}
		assert.NoError(t, validateCharaSettings(s))

		s.ConversationLanguages = []string{"ja", "en"}
		assert.ErrorIs(t, validateCharaSettings(s), ErrInvalidChara)
	})

	t.Run("VRM のキャラは、有効にするときだけ VRM のファイルが要る", func(t *testing.T) {
		s := valid
		s.AppearanceType = database.AppearanceTypeVRM
		assert.NoError(t, validateCharaSettings(s))

		s.Enable = true
		assert.ErrorIs(t, validateCharaSettings(s), ErrInvalidChara)

		s.VRMFileName = "model.vrm"
		assert.NoError(t, validateCharaSettings(s))
	})

	t.Run("Live2D のキャラは、有効にするときだけ model3.json が要る", func(t *testing.T) {
		s := valid
		s.AppearanceType = database.AppearanceTypeLive2D
		assert.NoError(t, validateCharaSettings(s))

		s.Enable = true
		assert.ErrorIs(t, validateCharaSettings(s), ErrInvalidChara)

		s.Live2DFileName = "live2d-20261224/Yui.model3.json"
		assert.NoError(t, validateCharaSettings(s))
	})

	t.Run("Live2D のパスは、フォルダの中の model3.json だけ", func(t *testing.T) {
		for _, fileName := range []string{"Yui.model3.json", "live2d/Yui.moc3", "../x/Yui.model3.json", "a/b/Yui.model3.json", "/a/Yui.model3.json"} {
			s := valid
			s.Live2DFileName = fileName
			assert.ErrorIs(t, validateCharaSettings(s), ErrInvalidChara, fileName)
		}
	})
}

func TestApplyCharaSettings(t *testing.T) {
	chara := database.Chara{
		CharaID:       "com.charalarm.yui",
		VoiceProvider: "gemini",
		Calls:         []database.CharaCall{{Message: "おはよう", VoiceFileName: "call-01.caf"}},
	}
	applyCharaSettings(&chara, output.CharaSettings{
		Name:             "結衣",
		AppearanceType:   database.AppearanceTypeIllustration,
		ConversationType: database.ConversationTypeNone,
	})

	// 会話のタイプを書き、古い voiceProvider は消す
	assert.Equal(t, database.ConversationTypeNone, chara.ConversationTypeOf())
	assert.Equal(t, "", chara.VoiceProvider)
	// calls は管理画面のこの項目では変えない
	assert.Len(t, chara.Calls, 1)
}

func TestResourceContentType(t *testing.T) {
	contentType, err := resourceContentType("model.VRM")
	assert.NoError(t, err)
	assert.Equal(t, "model/gltf-binary", contentType)

	contentType, err = resourceContentType("call-01.caf")
	assert.NoError(t, err)
	assert.Equal(t, "audio/x-caf", contentType)

	for _, fileName := range []string{"../yui/normal.png", "a b.png", ".hidden.png", "script.js", ""} {
		_, err := resourceContentType(fileName)
		assert.ErrorIs(t, err, ErrInvalidChara, fileName)
	}
}

func TestValidateAssets(t *testing.T) {
	files := []infrastructure.ResourceFile{{FileName: "normal.png"}, {FileName: "tap-01.caf"}, {FileName: "call-01.caf"}}

	assert.NoError(t, validateAssets(
		map[string]output.CharaExpression{"normal": {ImageFileNames: []string{"normal.png"}, VoiceFileNames: []string{"tap-01.caf"}}},
		[]output.CharaCall{{Message: "おはよう", VoiceFileName: "call-01.caf"}},
		files,
	))

	// アップロードしていないファイルは指せない
	assert.ErrorIs(t, validateAssets(
		map[string]output.CharaExpression{"smile": {ImageFileNames: []string{"smile.png"}}},
		nil, files,
	), ErrInvalidChara)
	assert.ErrorIs(t, validateAssets(nil, []output.CharaCall{{Message: "おはよう"}}, files), ErrInvalidChara)
}

func TestValidateVRMSettings(t *testing.T) {
	number := func(v float64) *float64 { return &v }
	assert.NoError(t, validateVRMSettings(nil))
	assert.NoError(t, validateVRMSettings(&database.VRMSettings{MouthMaxOpen: number(0.9), MouthOpenSpeed: number(30), SmileWeight: number(0)}))
	assert.ErrorIs(t, validateVRMSettings(&database.VRMSettings{MouthMaxOpen: number(1.5)}), ErrInvalidChara)
	assert.ErrorIs(t, validateVRMSettings(&database.VRMSettings{MouthCloseSpeed: number(0)}), ErrInvalidChara)
	assert.ErrorIs(t, validateVRMSettings(&database.VRMSettings{SmileExpressions: make([]string, 11)}), ErrInvalidChara)
}

func TestConversationStyles(t *testing.T) {
	settings := output.CharaSettings{Name: "紅葉", AppearanceType: database.AppearanceTypeIllustration, ConversationType: database.ConversationTypeNone}
	settings.ConversationStyles = map[string]string{"ja": " 廓言葉で話す。\n", "en": "  "}
	assert.NoError(t, validateCharaSettings(settings))

	var chara database.Chara
	applyCharaSettings(&chara, settings)
	assert.Equal(t, map[string]string{"ja": "廓言葉で話す。"}, chara.ConversationStyles)

	// 話し方を送らない古い画面から保存しても残る。空を送れば消える
	settings.ConversationStyles = nil
	applyCharaSettings(&chara, settings)
	assert.Equal(t, map[string]string{"ja": "廓言葉で話す。"}, chara.ConversationStyles)
	settings.ConversationStyles = map[string]string{}
	applyCharaSettings(&chara, settings)
	assert.Empty(t, chara.ConversationStyles)

	settings.ConversationStyles = map[string]string{"de": "Sprich sanft."}
	assert.ErrorIs(t, validateCharaSettings(settings), ErrInvalidChara)

	// 対応をやめた言語の話し方が保存されていても、返したものをそのまま保存できる
	got := toCharaOutput(database.Chara{ConversationStyles: map[string]string{"de": "Sprich sanft.", "en": "Speak gently."}})
	assert.Equal(t, map[string]string{"en": "Speak gently."}, got.Settings.ConversationStyles)
}

// applyCharaSettings が変える項目は、すべて保存の対象に入っている (項目を足したときの書き忘れを防ぐ)
func TestUpdatedCharaFieldsMatchSettings(t *testing.T) {
	mouth := 0.5
	settings := output.CharaSettings{
		Enable: true, Name: "a", Description: "a", Profiles: []output.CharaProfile{{Title: "a"}}, DisplayOrder: 1, Preset: true,
		PortraitFileName: "a", AppearanceType: "vrm", VRMFileName: "a", Live2DFileName: "a", VRMSettings: &database.VRMSettings{MouthMaxOpen: &mouth},
		ConversationType: "gemini", ConversationPrompt: "a", ConversationStyles: map[string]string{"ja": "a"}, VoicevoxStyleID: 1,
		ConversationLanguages: []string{"ja"}, GeminiVoice: "a", GeminiVoiceStyle: "a",
		CallOpeningPrompt: "a", CallEndingPrompt: "a", CallNoInputEndingPrompt: "a",
	}
	// 設定に項目を足したら、上にも足す
	value := reflect.ValueOf(settings)
	for i := range value.NumField() {
		assert.False(t, value.Field(i).IsZero(), value.Type().Field(i).Name)
	}

	before := database.Chara{VoiceProvider: "voicevox"}
	after := before
	applyCharaSettings(&after, settings)
	after.UpdatedAd = "2026-12-30"
	beforeItem, err := attributevalue.MarshalMap(before)
	assert.NoError(t, err)
	afterItem, err := attributevalue.MarshalMap(after)
	assert.NoError(t, err)
	changed := []string{}
	for field, v := range afterItem {
		if !reflect.DeepEqual(beforeItem[field], v) {
			changed = append(changed, field)
		}
	}
	assert.ElementsMatch(t, changed, updatedCharaFields(settings))

	settings.ConversationStyles = nil
	assert.NotContains(t, updatedCharaFields(settings), "conversationStyles")
}
