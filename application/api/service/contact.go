package service

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"unicode/utf8"

	"github.com/takoikatakotako/charalarm/common"
	"github.com/takoikatakotako/charalarm/infrastructure"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
	"github.com/takoikatakotako/charalarm/infrastructure/slack"
)

// ErrContactNotConfigured は問い合わせの送り先 (Slack) が設定されていないとき。
var ErrContactNotConfigured = errors.New("contact: not configured")

// 問い合わせの種類
const (
	ContactKindContact = "contact"
	ContactKindReport  = "report"
)

const (
	contactMaxMessage    = 1000
	contactMaxEmail      = 254
	contactMaxReply      = 600
	contactMaxShortField = 100
	// Slack に送る文の上限 (Slack は 4,000 字ほどまでを勧めている)
	contactMaxContent = 3000
)

// ContactInput は問い合わせ・報告の中身。
type ContactInput struct {
	Kind       string
	Email      string
	Message    string
	CharaID    string
	Reason     string
	Reply      string
	AppVersion string
}

// ContactSender は問い合わせを運営に届ける (Slack)。
type ContactSender interface {
	Send(ctx context.Context, content string) error
}

// Contact は問い合わせと、会話の不適切な返事の報告 (#378) を運営に届ける。
// Slack のトークンはアプリに入れず、サーバだけが持つ。本文はログに出さない。
type Contact struct {
	AWS    infrastructure.AWS
	Sender ContactSender
	// Label はメッセージの頭に付ける環境の名前 (例: dev, stg)。本番は空
	Label string
}

// Send はユーザーを確かめてから、問い合わせを運営に届ける。
func (s *Contact) Send(ctx context.Context, userID string, authToken string, input ContactInput) error {
	if s.Sender == nil {
		return ErrContactNotConfigured
	}
	if !database.IsValidUUID(userID) || !database.IsValidUUID(authToken) {
		return errors.New(common.ErrorInvalidValue)
	}
	if err := validateContact(input); err != nil {
		return err
	}

	// 実在するユーザーだけ受け付ける (いたずらで送り先を埋められないように)
	user, err := s.AWS.GetUser(userID)
	if err != nil {
		return err
	}
	if user.UserID != userID || user.AuthToken != authToken {
		return errors.New(common.ErrorAuthenticationFailure)
	}

	return s.Sender.Send(ctx, contactContent(s.Label, userID, input))
}

func validateContact(input ContactInput) error {
	invalid := errors.New(common.ErrorInvalidValue)
	if utf8.RuneCountInString(input.Message) > contactMaxMessage ||
		utf8.RuneCountInString(input.Email) > contactMaxEmail ||
		utf8.RuneCountInString(input.Reply) > contactMaxReply ||
		utf8.RuneCountInString(input.CharaID) > contactMaxShortField ||
		utf8.RuneCountInString(input.Reason) > contactMaxShortField ||
		utf8.RuneCountInString(input.AppVersion) > contactMaxShortField {
		return invalid
	}
	switch input.Kind {
	case ContactKindContact:
		if strings.TrimSpace(input.Message) == "" {
			return invalid
		}
	case ContactKindReport:
		if strings.TrimSpace(input.CharaID) == "" || strings.TrimSpace(input.Reason) == "" {
			return invalid
		}
	default:
		return invalid
	}
	return nil
}

// contactContent は Slack に送る文 (mrkdwn) を作る。上限を超えたら後ろを切る。
// ユーザーが書いた部分は Escape して、<!channel> などのメンションや偽のリンクにならないようにする。
func contactContent(label string, userID string, input ContactInput) string {
	e := slack.Escape
	var b strings.Builder
	if label != "" {
		fmt.Fprintf(&b, "[%s] ", e(label))
	}
	switch input.Kind {
	case ContactKindReport:
		b.WriteString("*返事の報告*\n")
	default:
		b.WriteString("*問い合わせ*\n")
	}
	fmt.Fprintf(&b, "*ID:* %s\n", userID)
	if input.AppVersion != "" {
		fmt.Fprintf(&b, "*App:* %s\n", e(input.AppVersion))
	}
	if input.Email != "" {
		fmt.Fprintf(&b, "*Email:* %s\n", e(input.Email))
	}
	if input.Kind == ContactKindReport {
		fmt.Fprintf(&b, "*Chara:* %s\n*Reason:* %s\n*Reply:*\n%s\n", e(input.CharaID), e(input.Reason), e(input.Reply))
	}
	if input.Message != "" {
		fmt.Fprintf(&b, "*Message:*\n%s\n", e(input.Message))
	}
	content := b.String()
	if utf8.RuneCountInString(content) > contactMaxContent {
		runes := []rune(content)
		content = string(runes[:contactMaxContent-1]) + "…"
	}
	return content
}
