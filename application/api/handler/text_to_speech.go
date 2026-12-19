package handler

import (
	"errors"
	"log/slog"
	"net/http"

	"github.com/labstack/echo/v4"
	"github.com/takoikatakotako/charalarm/api/handler/auth"
	"github.com/takoikatakotako/charalarm/api/handler/request"
	"github.com/takoikatakotako/charalarm/api/handler/response"
	"github.com/takoikatakotako/charalarm/api/service"
	"github.com/takoikatakotako/charalarm/common"
)

type TextToSpeech struct {
	Service service.TextToSpeech
}

// TextToSpeechPost はキャラの発話テキストを音声 (WAV) にして返す。
func (h *TextToSpeech) TextToSpeechPost(c echo.Context) error {
	authorizationHeader := c.Request().Header.Get("Authorization")
	userID, authToken, err := auth.Basic(authorizationHeader)
	if err != nil {
		return c.JSON(http.StatusUnauthorized, response.Message{Message: "Unauthorized"})
	}

	req := new(request.TextToSpeech)
	if err := c.Bind(req); err != nil {
		return c.JSON(http.StatusBadRequest, response.Message{Message: "Bad Request"})
	}

	audio, err := h.Service.Synthesize(c.Request().Context(), userID, authToken, service.TTSRequest{
		CharaID: req.CharaID, Text: req.Text, VoiceID: req.VoiceID,
		Language: req.Language, Reply: req.Reply, VoiceToken: req.VoiceToken,
	})
	if err != nil {
		if errors.Is(err, service.ErrTTSNotConfigured) {
			return c.JSON(http.StatusServiceUnavailable, response.Message{Message: "Service Unavailable"})
		}
		if errors.Is(err, service.ErrTTSPremiumRequired) {
			return c.JSON(http.StatusForbidden, response.Message{Message: "Premium Required"})
		}
		switch err.Error() {
		case common.ErrorInvalidValue:
			return c.JSON(http.StatusBadRequest, response.Message{Message: "Bad Request"})
		case common.ErrorAuthenticationFailure:
			return c.JSON(http.StatusUnauthorized, response.Message{Message: "Unauthorized"})
		case common.ErrorUsageLimitExceeded:
			return c.JSON(http.StatusTooManyRequests, response.Message{Message: "Too Many Requests"})
		}
		slog.Error("tts failed", slog.String("chara", req.CharaID), slog.String("error", err.Error()))
		return c.JSON(http.StatusInternalServerError, response.Message{Message: "Error!"})
	}

	return c.Blob(http.StatusOK, "audio/wav", audio.WAV)
}
