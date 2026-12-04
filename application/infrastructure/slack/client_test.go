package slack

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestClientSend(t *testing.T) {
	var got map[string]any
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		assert.Equal(t, http.MethodPost, r.Method)
		assert.Equal(t, "Bearer xoxb-test", r.Header.Get("Authorization"))
		require.NoError(t, json.NewDecoder(r.Body).Decode(&got))
		_, _ = w.Write([]byte(`{"ok":true}`))
	}))
	defer server.Close()

	c := Client{Token: "xoxb-test", ChannelID: "C123", Endpoint: server.URL}
	require.NoError(t, c.Send(context.Background(), "こんにちは"))
	assert.Equal(t, "C123", got["channel"])
	assert.Equal(t, "こんにちは", got["text"])
	assert.Equal(t, false, got["unfurl_links"])
	assert.Equal(t, false, got["unfurl_media"])
}

func TestClientSendNotOK(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		_, _ = w.Write([]byte(`{"ok":false,"error":"channel_not_found"}`))
	}))
	defer server.Close()

	err := Client{Token: "xoxb-test", ChannelID: "C123", Endpoint: server.URL}.Send(context.Background(), "x")
	assert.EqualError(t, err, "slack: channel_not_found")
}

func TestClientSendStatusError(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusTooManyRequests)
	}))
	defer server.Close()

	err := Client{Token: "xoxb-test", ChannelID: "C123", Endpoint: server.URL}.Send(context.Background(), "x")
	assert.EqualError(t, err, "slack: status 429")
}

func TestEscape(t *testing.T) {
	assert.Equal(t, "&lt;!channel&gt; &amp; &lt;https://evil|ok&gt;", Escape("<!channel> & <https://evil|ok>"))
}
