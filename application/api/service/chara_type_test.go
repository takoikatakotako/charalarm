package service

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/takoikatakotako/charalarm/api/service/output"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
)

func TestSortCharas(t *testing.T) {
	charas := []database.Chara{
		{CharaID: "jp.zunko.zundamon", DisplayOrder: 30},
		{CharaID: "com.senpu-ki-soft.momiji"},
		{CharaID: "com.charalarm.new", DisplayOrder: -10},
		{CharaID: "com.charalarm.yui"},
	}
	sortCharas(charas)

	ids := make([]string, 0, len(charas))
	for _, c := range charas {
		ids = append(ids, c.CharaID)
	}
	assert.Equal(t, []string{"com.charalarm.new", "com.charalarm.yui", "com.senpu-ki-soft.momiji", "jp.zunko.zundamon"}, ids)
}

func TestConvertToCharaAppearance(t *testing.T) {
	baseURL := "https://resource.example.com"

	assert.Equal(t, output.CharaAppearance{Type: database.AppearanceTypeIllustration},
		convertToCharaAppearance(database.Chara{CharaID: "com.charalarm.yui"}, baseURL))

	assert.Equal(t, output.CharaAppearance{
		Type:         database.AppearanceTypeVRM,
		ModelFileURL: "https://resource.example.com/com.charalarm.new/model.vrm",
	}, convertToCharaAppearance(database.Chara{
		CharaID:        "com.charalarm.new",
		AppearanceType: database.AppearanceTypeVRM,
		VRMFileName:    "model.vrm",
	}, baseURL))
}

func TestConvertToCharaPortraitImageURL(t *testing.T) {
	baseURL := "https://resource.example.com"

	// 登録していないキャラは空 (アプリが立ち絵を使う)
	assert.Equal(t, "", convertToCharaPortraitImageURL(database.Chara{CharaID: "com.charalarm.yui"}, baseURL))
	assert.Equal(t, "https://resource.example.com/com.charalarm.yui/portrait.png",
		convertToCharaPortraitImageURL(database.Chara{CharaID: "com.charalarm.yui", PortraitFileName: "portrait.png"}, baseURL))
}

func TestConvertToCharaAppearances(t *testing.T) {
	baseURL := "https://resource.example.com"
	vrm := output.CharaAppearance{Type: database.AppearanceTypeVRM, ModelFileURL: "https://resource.example.com/com.charalarm.shiori/shiori.vrm"}
	illustration := output.CharaAppearance{Type: database.AppearanceTypeIllustration}
	expressions := map[string]database.CharaExpression{"normal": {ImageFileNames: []string{"normal.png"}}}

	t.Run("立ち絵だけのキャラ", func(t *testing.T) {
		assert.Equal(t, []output.CharaAppearance{illustration},
			convertToCharaAppearances(database.Chara{CharaID: "com.charalarm.yui", Expressions: expressions}, baseURL))
	})

	t.Run("VRM と立ち絵の両方があれば両方。既定 (vrm) が先頭", func(t *testing.T) {
		assert.Equal(t, []output.CharaAppearance{vrm, illustration},
			convertToCharaAppearances(database.Chara{
				CharaID: "com.charalarm.shiori", AppearanceType: database.AppearanceTypeVRM, VRMFileName: "shiori.vrm", Expressions: expressions,
			}, baseURL))
	})

	t.Run("既定が立ち絵なら立ち絵が先頭", func(t *testing.T) {
		assert.Equal(t, []output.CharaAppearance{illustration, vrm},
			convertToCharaAppearances(database.Chara{
				CharaID: "com.charalarm.shiori", AppearanceType: database.AppearanceTypeIllustration, VRMFileName: "shiori.vrm", Expressions: expressions,
			}, baseURL))
	})

	t.Run("VRM だけのキャラ", func(t *testing.T) {
		assert.Equal(t, []output.CharaAppearance{vrm},
			convertToCharaAppearances(database.Chara{CharaID: "com.charalarm.shiori", AppearanceType: database.AppearanceTypeVRM, VRMFileName: "shiori.vrm"}, baseURL))
	})

	t.Run("Live2D・VRM・立ち絵があれば 3 つ。既定 (live2d) が先頭", func(t *testing.T) {
		live2D := output.CharaAppearance{Type: database.AppearanceTypeLive2D, ModelFileURL: "https://resource.example.com/com.charalarm.shiori/live2d-1/Shiori.model3.json"}
		assert.Equal(t, []output.CharaAppearance{live2D, vrm, illustration},
			convertToCharaAppearances(database.Chara{
				CharaID: "com.charalarm.shiori", AppearanceType: database.AppearanceTypeLive2D,
				Live2DFileName: "live2d-1/Shiori.model3.json", VRMFileName: "shiori.vrm", Expressions: expressions,
			}, baseURL))
	})

	t.Run("既定が立ち絵なら、Live2D があっても立ち絵が先頭", func(t *testing.T) {
		live2D := output.CharaAppearance{Type: database.AppearanceTypeLive2D, ModelFileURL: "https://resource.example.com/com.charalarm.yui/live2d-1/Yui.model3.json"}
		assert.Equal(t, []output.CharaAppearance{illustration, live2D},
			convertToCharaAppearances(database.Chara{
				CharaID: "com.charalarm.yui", Live2DFileName: "live2d-1/Yui.model3.json", Expressions: expressions,
			}, baseURL))
	})
}

func TestConvertToCharaTapLines(t *testing.T) {
	lines := []database.CharaTapLine{
		{CharaID: "com.charalarm.shiori", ID: "a", Text: "おはようございます。", VoiceFileName: "tap-a.wav", Theme: "morning", When: database.CharaTapLineWhen{Hours: []int{5, 11}}},
		{CharaID: "com.charalarm.shiori", ID: "b", Text: "まだボイスがない", Theme: ""},
	}

	// ボイスができているものだけを返す
	assert.Equal(t, []output.CharaTapLine{{
		Language:     "ja",
		Text:         "おはようございます。",
		VoiceFileURL: "https://resource.example.com/com.charalarm.shiori/tap-a.wav",
		When:         output.CharaTapLineWhen{Dates: []string{}, Hours: []int{5, 11}, Weekdays: []int{}},
	}}, convertToCharaTapLines("com.charalarm.shiori", lines, "https://resource.example.com"))
}

func TestConvertToCharaAppearancesVRMSettings(t *testing.T) {
	mouth := "oh"
	settings := &database.VRMSettings{MouthExpression: &mouth}
	appearances := convertToCharaAppearances(database.Chara{
		CharaID: "com.charalarm.shiori", AppearanceType: database.AppearanceTypeVRM, VRMFileName: "shiori.vrm", VRMSettings: settings,
	}, "https://resource.example.com")
	// 3D の見た目に、口パク・表情の動き方を付けて返す
	assert.Equal(t, settings, appearances[0].VRMSettings)
}
