// Package slack は Slack の Web API (chat.postMessage) でメッセージを送る。
package slack

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"time"
)

const defaultEndpoint = "https://slack.com/api/chat.postMessage"

// Client は Slack の Bot トークンで決まったチャンネルに送る。トークンは秘密の値なので、ログに出さない。
type Client struct {
	Token     string
	ChannelID string
	// Endpoint はテスト用。空なら Slack の chat.postMessage
	Endpoint string
	HTTP     *http.Client
}

type postMessageBody struct {
	Channel     string `json:"channel"`
	Text        string `json:"text"`
	UnfurlLinks bool   `json:"unfurl_links"`
	UnfurlMedia bool   `json:"unfurl_media"`
}

type postMessageResponse struct {
	OK    bool   `json:"ok"`
	Error string `json:"error"`
}

// Send は本文 (Slack の mrkdwn) を送る。ユーザーが書いた部分は Escape しておくこと。
func (c Client) Send(ctx context.Context, text string) error {
	data, err := json.Marshal(postMessageBody{Channel: c.ChannelID, Text: text})
	if err != nil {
		return err
	}
	endpoint := c.Endpoint
	if endpoint == "" {
		endpoint = defaultEndpoint
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(data))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/json; charset=utf-8")
	req.Header.Set("Authorization", "Bearer "+c.Token)
	client := c.HTTP
	if client == nil {
		client = &http.Client{Timeout: 10 * time.Second}
	}
	resp, err := client.Do(req)
	if err != nil {
		return fmt.Errorf("slack: request failed")
	}
	defer resp.Body.Close()
	if resp.StatusCode/100 != 2 {
		return fmt.Errorf("slack: status %d", resp.StatusCode)
	}
	// Slack は失敗しても 200 で ok=false を返す
	var body postMessageResponse
	if err := json.NewDecoder(resp.Body).Decode(&body); err != nil {
		return fmt.Errorf("slack: invalid response")
	}
	if !body.OK {
		return fmt.Errorf("slack: %s", body.Error)
	}
	return nil
}

// Escape はユーザーが書いた文を Slack の mrkdwn に入れられるようにする。
// <!channel> や <@U…> のメンション、<URL|偽のリンク> にならないよう &, <, > を置き換える。
func Escape(s string) string {
	return strings.NewReplacer("&", "&amp;", "<", "&lt;", ">", "&gt;").Replace(s)
}
