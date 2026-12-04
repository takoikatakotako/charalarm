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

type Contact struct {
	Service service.Contact
}

// ContactPost は問い合わせと、会話の不適切な返事の報告を受けて運営に届ける。
// 本文・メールアドレス・返事の文はログに出さない。
func (h *Contact) ContactPost(c echo.Context) error {
	userID, authToken, err := auth.Basic(c.Request().Header.Get("Authorization"))
	if err != nil {
		return c.JSON(http.StatusUnauthorized, response.Message{Message: "Unauthorized"})
	}

	req := new(request.Contact)
	if err := c.Bind(req); err != nil {
		return c.JSON(http.StatusBadRequest, response.Message{Message: "Bad Request"})
	}

	err = h.Service.Send(c.Request().Context(), userID, authToken, service.ContactInput{
		Kind:       req.Kind,
		Email:      req.Email,
		Message:    req.Message,
		CharaID:    req.CharaID,
		Reason:     req.Reason,
		Reply:      req.Reply,
		AppVersion: req.AppVersion,
	})
	if err != nil {
		if errors.Is(err, service.ErrContactNotConfigured) {
			return c.JSON(http.StatusServiceUnavailable, response.Message{Message: "Service Unavailable"})
		}
		switch err.Error() {
		case common.ErrorInvalidValue:
			return c.JSON(http.StatusBadRequest, response.Message{Message: "Bad Request"})
		case common.ErrorAuthenticationFailure:
			return c.JSON(http.StatusUnauthorized, response.Message{Message: "Unauthorized"})
		}
		slog.Error("contact failed", slog.String("kind", req.Kind), slog.String("error", err.Error()))
		return c.JSON(http.StatusInternalServerError, response.Message{Message: "Error!"})
	}
	slog.Info("contact sent", slog.String("kind", req.Kind))
	return c.JSON(http.StatusOK, response.Message{Message: "OK"})
}
