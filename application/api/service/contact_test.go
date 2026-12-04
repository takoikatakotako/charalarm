package service

import (
	"context"
	"strings"
	"testing"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/stretchr/testify/assert"
	"github.com/takoikatakotako/charalarm/common"
	"github.com/takoikatakotako/charalarm/infrastructure"
)

type fakeContactSender struct {
	contents []string
}

func (f *fakeContactSender) Send(_ context.Context, content string) error {
	f.contents = append(f.contents, content)
	return nil
}

func TestContactSend(t *testing.T) {
	userID := uuid.New().String()
	authToken := uuid.New().String()

	t.Run("送り先がなければ受け付けない", func(t *testing.T) {
		s := Contact{}
		err := s.Send(context.Background(), userID, authToken, ContactInput{Kind: ContactKindContact, Message: "こんにちは"})
		assert.ErrorIs(t, err, ErrContactNotConfigured)
	})

	t.Run("中身がおかしければ送らない", func(t *testing.T) {
		sender := &fakeContactSender{}
		s := Contact{Sender: sender}
		cases := []ContactInput{
			{Kind: "unknown", Message: "こんにちは"},
			{Kind: ContactKindContact, Message: "   "},
			{Kind: ContactKindContact, Message: strings.Repeat("あ", contactMaxMessage+1)},
			{Kind: ContactKindReport, Reason: "inappropriate"},
			{Kind: ContactKindReport, CharaID: "com.charalarm.yui"},
			{Kind: ContactKindReport, CharaID: "com.charalarm.yui", Reason: "inappropriate", Reply: strings.Repeat("あ", contactMaxReply+1)},
		}
		for _, c := range cases {
			assert.EqualError(t, s.Send(context.Background(), userID, authToken, c), common.ErrorInvalidValue)
		}
		assert.Empty(t, sender.contents)
	})

	t.Run("登録したユーザーの問い合わせと報告を届け、違うトークンは断る", func(t *testing.T) {
		awsRepository := infrastructure.AWS{Profile: "local"}
		assert.NoError(t, (&User{AWS: awsRepository}).Signup(userID, authToken, "iOS"))

		sender := &fakeContactSender{}
		s := Contact{AWS: awsRepository, Sender: sender}

		assert.NoError(t, s.Send(context.Background(), userID, authToken, ContactInput{
			Kind: ContactKindContact, Email: "a@example.com", Message: "アラームが鳴りません", AppVersion: "5.0.0",
		}))
		assert.NoError(t, s.Send(context.Background(), userID, authToken, ContactInput{
			Kind: ContactKindReport, CharaID: "com.charalarm.yui", Reason: "inappropriate", Reply: "その返事",
		}))
		assert.Len(t, sender.contents, 2)
		assert.Contains(t, sender.contents[0], "*問い合わせ*")
		assert.Contains(t, sender.contents[0], "アラームが鳴りません")
		assert.Contains(t, sender.contents[0], userID)
		assert.Contains(t, sender.contents[1], "*返事の報告*")
		assert.Contains(t, sender.contents[1], "com.charalarm.yui")
		assert.Contains(t, sender.contents[1], "その返事")

		err := s.Send(context.Background(), userID, uuid.New().String(), ContactInput{Kind: ContactKindContact, Message: "こんにちは"})
		assert.EqualError(t, err, common.ErrorAuthenticationFailure)
		assert.Len(t, sender.contents, 2)
	})
}

func TestContactContentFitsSlack(t *testing.T) {
	content := contactContent("", uuid.New().String(), ContactInput{
		Kind:    ContactKindReport,
		Email:   strings.Repeat("a", contactMaxEmail),
		CharaID: strings.Repeat("c", contactMaxShortField),
		Reason:  strings.Repeat("r", contactMaxShortField),
		Reply:   strings.Repeat("返", contactMaxReply),
		Message: strings.Repeat("本", contactMaxMessage),
	})
	assert.LessOrEqual(t, utf8.RuneCountInString(content), contactMaxContent)
}

func TestContactContentEscapesMentions(t *testing.T) {
	content := contactContent("", uuid.New().String(), ContactInput{Kind: ContactKindContact, Message: "<!channel> こんにちは"})
	assert.NotContains(t, content, "<!channel>")
	assert.Contains(t, content, "&lt;!channel&gt; こんにちは")
}

func TestContactContentLabel(t *testing.T) {
	content := contactContent("stg", uuid.New().String(), ContactInput{Kind: ContactKindReport, CharaID: "com.charalarm.yui", Reason: "harmful"})
	assert.True(t, strings.HasPrefix(content, "[stg] *返事の報告*"))
	assert.True(t, strings.HasPrefix(contactContent("", "id", ContactInput{Kind: ContactKindContact, Message: "x"}), "*問い合わせ*"))
}
