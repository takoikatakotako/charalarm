package infrastructure

import (
	"context"
	"fmt"
	"testing"

	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb/types"
	"github.com/google/uuid"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
)

func TestDynamoDBRepository_GetChara(t *testing.T) {
	repository := AWS{Profile: "local"}

	// com.charalarm.yui を取得できることを確認
	chara, err := repository.GetChara("com.charalarm.yui")
	if err != nil {
		t.Errorf("unexpected error: %v", err)
	}

	// Assert
	assert.Equal(t, "com.charalarm.yui", chara.CharaID)
	assert.Equal(t, true, chara.Enable)
	assert.Equal(t, "井上結衣", chara.Name)
	assert.Equal(t, "com.charalarm.yui", chara.CharaID)
	assert.Equal(t, "イラストレーター", chara.Profiles[0].Title)
	assert.Equal(t, "さいもん", chara.Profiles[0].Name)
	assert.Equal(t, "https://twitter.com/simon_ns", chara.Profiles[0].URL)
	assert.Equal(t, "声優", chara.Profiles[1].Title)
	assert.Equal(t, "Mai", chara.Profiles[1].Name)
	assert.Equal(t, "https://twitter.com/mai_mizuiro", chara.Profiles[1].URL)
	assert.Equal(t, "スクリプト", chara.Profiles[2].Title)
	assert.Equal(t, "小旗ふたる！", chara.Profiles[2].Name)
	assert.Equal(t, "https://twitter.com/Kass_kobataku", chara.Profiles[2].URL)
	assert.Equal(t, "井上結衣さんのボイス15", chara.Calls[0].Message)
	assert.Equal(t, "com-charalarm-yui-15.caf", chara.Calls[0].VoiceFileName)
	assert.Equal(t, "井上結衣さんのボイス15", chara.Calls[0].Message)
	assert.Equal(t, "normal.png", chara.Expressions["normal"].ImageFileNames[0])
	assert.Equal(t, "com-charalarm-yui-1.caf", chara.Expressions["normal"].VoiceFileNames[0])

	// fmt.Println(chara.Expressions["normal"])

	// 	assert.Equal(t, "xxx", chara.Expressions["normal"].ImageFileNames[0])

}

func TestGetCharaNotFound(t *testing.T) {
	repository := AWS{Profile: "local"}

	// com.charalarm.not.found を取得できないことを確認
	_, err := repository.GetChara("com.charalarm.not.found")
	assert.Error(t, fmt.Errorf("item not found"), err)
}

func TestGetCharaList(t *testing.T) {
	repository := AWS{Profile: "local"}

	charaList, err := repository.GetCharaList()
	if err != nil {
		t.Errorf("unexpected error: %v", err)
	}

	// Assert (最初から入っている yui / momiji / zundamon の3体がいる。
	// ほかのテストが一時的にキャラを足すことがあるので、件数は決め打ちしない)
	charaIDs := make([]string, 0, len(charaList))
	for _, chara := range charaList {
		charaIDs = append(charaIDs, chara.CharaID)
	}
	assert.Subset(t, charaIDs, []string{"com.charalarm.yui", "com.senpu-ki-soft.momiji", "jp.zunko.zundamon"})
}

func TestGetRandomChara(t *testing.T) {
	repository := AWS{Profile: "local"}

	chara, err := repository.GetRandomChara()
	if err != nil {
		t.Errorf("unexpected error: %v", err)
	}

	// Assert
	assert.NotEqual(t, len(chara.CharaID), 0)
}

func TestCharaTapLines(t *testing.T) {
	repository := AWS{Profile: "local"}
	const charaID = "com.example.taplines"

	line := database.CharaTapLine{
		CharaID: charaID, ID: "a1b2c3d4e5f6", Text: "おはようございます。", Theme: "morning", Language: "ja",
		When: database.CharaTapLineWhen{Hours: []int{5, 11}},
	}
	assert.NoError(t, repository.PutCharaTapLine(line))
	assert.NoError(t, repository.PutCharaTapLine(database.CharaTapLine{CharaID: charaID, ID: "b1b2c3d4e5f6", Text: "Hello.", Language: "en"}))

	lines, err := repository.ListCharaTapLines(charaID)
	assert.NoError(t, err)
	assert.Len(t, lines, 2)
	assert.Equal(t, line, lines[0])

	assert.NoError(t, repository.DeleteCharaTapLine(charaID, "a1b2c3d4e5f6"))
	assert.NoError(t, repository.DeleteCharaTapLine(charaID, "b1b2c3d4e5f6"))
	lines, err = repository.ListCharaTapLines(charaID)
	assert.NoError(t, err)
	assert.Empty(t, lines)
}

// 読み込んだあとに別の項目が保存されても、書き換える項目以外は戻さない
func TestUpdateCharaFieldsKeepsOtherFields(t *testing.T) {
	repository := AWS{Profile: "local"}
	charaID := "com.charalarm.test." + uuid.NewString()
	mouth := 0.5
	stale := database.Chara{CharaID: charaID, Name: "前の名前", ConversationPrompt: "人格",
		ConversationStyles: map[string]string{"ja": "前の話し方"}, VRMSettings: &database.VRMSettings{MouthMaxOpen: &mouth}}
	require.NoError(t, repository.UpsertChara(stale))
	t.Cleanup(func() { deleteChara(t, repository, charaID) })

	// 話し方が古いままのキャラで、名前を変え、VRM の設定を消す
	_, err := repository.UpdateCharaFields(stale, nil, map[string]string{"ja": "新しい話し方"})
	require.NoError(t, err)
	stale.Name = "新しい名前"
	stale.VRMSettings = nil
	updated, err := repository.UpdateCharaFields(stale, []string{"name", "vrmSettings"}, nil)
	require.NoError(t, err)
	saved, err := repository.GetChara(charaID)
	require.NoError(t, err)
	assert.Equal(t, saved, updated)
	assert.Equal(t, "新しい名前", saved.Name)
	assert.Nil(t, saved.VRMSettings)
	assert.Equal(t, "人格", saved.ConversationPrompt)
	assert.Equal(t, map[string]string{"ja": "新しい話し方"}, saved.ConversationStyles)

	// 渡した言語だけを変え、空なら消す
	for _, step := range []struct{ styles, want map[string]string }{
		{map[string]string{"en": "Speak gently."}, map[string]string{"ja": "新しい話し方", "en": "Speak gently."}},
		{map[string]string{"ja": "もっと新しい話し方"}, map[string]string{"ja": "もっと新しい話し方", "en": "Speak gently."}},
		{map[string]string{"ja": ""}, map[string]string{"en": "Speak gently."}},
	} {
		updated, err = repository.UpdateCharaFields(stale, []string{"name"}, step.styles)
		require.NoError(t, err)
		assert.Equal(t, step.want, updated.ConversationStyles)
	}

	// ないキャラは作らない
	_, err = repository.UpdateCharaFields(database.Chara{CharaID: charaID + ".none", Name: "a"}, []string{"name"}, map[string]string{"ja": "a"})
	var notFound *types.ConditionalCheckFailedException
	assert.ErrorAs(t, err, &notFound)
}

// 話し方がまだないキャラにも、言語ごとに足したり消したりできる
func TestUpdateCharaFieldsAddsFirstStyle(t *testing.T) {
	repository := AWS{Profile: "local"}
	charaID := "com.charalarm.test." + uuid.NewString()
	require.NoError(t, repository.UpsertChara(database.Chara{CharaID: charaID}))
	t.Cleanup(func() { deleteChara(t, repository, charaID) })

	updated, err := repository.UpdateCharaFields(database.Chara{CharaID: charaID}, nil, map[string]string{"ja": ""})
	require.NoError(t, err)
	assert.Empty(t, updated.ConversationStyles)
	updated, err = repository.UpdateCharaFields(database.Chara{CharaID: charaID}, nil, map[string]string{"en": "Speak gently."})
	require.NoError(t, err)
	assert.Equal(t, map[string]string{"en": "Speak gently."}, updated.ConversationStyles)
}

func deleteChara(t *testing.T, repository AWS, charaID string) {
	client, err := repository.createDynamoDBClient()
	require.NoError(t, err)
	_, err = client.DeleteItem(context.Background(), &dynamodb.DeleteItemInput{
		TableName: aws.String(database.CharaTableName),
		Key:       map[string]types.AttributeValue{database.CharaTableCharaID: &types.AttributeValueMemberS{Value: charaID}},
	})
	require.NoError(t, err)
}
