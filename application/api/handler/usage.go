package handler

import (
	"errors"
	"log/slog"
	"net/http"

	"github.com/labstack/echo/v4"
	"github.com/takoikatakotako/charalarm/api/handler/auth"
	"github.com/takoikatakotako/charalarm/api/handler/response"
	"github.com/takoikatakotako/charalarm/api/service"
	"github.com/takoikatakotako/charalarm/common"
)

type Usage struct {
	Service service.Usage
}

// UsageGet は今日のおしゃべりの残りを返す。
func (h *Usage) UsageGet(c echo.Context) error {
	userID, authToken, err := auth.Basic(c.Request().Header.Get("Authorization"))
	if err != nil {
		return c.JSON(http.StatusUnauthorized, response.Message{Message: "Unauthorized"})
	}
	status, err := h.Service.Status(userID, authToken)
	return h.respond(c, status, err)
}

// AdRewardPost はアプリの「広告を見た」でおしゃべりを増やす。development だけ (ほかの環境は AdMob の知らせで増やす)。
func (h *Usage) AdRewardPost(c echo.Context) error {
	userID, authToken, err := auth.Basic(c.Request().Header.Get("Authorization"))
	if err != nil {
		return c.JSON(http.StatusUnauthorized, response.Message{Message: "Unauthorized"})
	}
	status, err := h.Service.RewardFromApp(userID, authToken)
	return h.respond(c, status, err)
}

func (h *Usage) respond(c echo.Context, status *service.UsageStatus, err error) error {
	if err != nil {
		if errors.Is(err, service.ErrAdRewardNotAllowed) {
			return c.JSON(http.StatusForbidden, response.Message{Message: "Forbidden"})
		}
		switch err.Error() {
		case common.ErrorInvalidValue:
			return c.JSON(http.StatusBadRequest, response.Message{Message: "Bad Request"})
		case common.ErrorAuthenticationFailure:
			return c.JSON(http.StatusUnauthorized, response.Message{Message: "Unauthorized"})
		}
		slog.Error("usage failed", slog.String("error", err.Error()))
		return c.JSON(http.StatusInternalServerError, response.Message{Message: "Error!"})
	}
	if status == nil {
		return c.JSON(http.StatusOK, response.Usage{Limited: false})
	}
	return c.JSON(http.StatusOK, response.Usage{
		Limited:            true,
		RemainingCalls:     status.RemainingCalls,
		DailyCalls:         status.DailyCalls,
		AdRewardsRemaining: status.AdRewardsRemaining,
		AdRewardCalls:      status.AdRewardCalls,
	})
}

// AdMobRewardGet は AdMob のリワード広告の知らせ (SSV のコールバック) を受けて、おしゃべりを増やす。
// 署名を確かめるので、認証はない。AdMob の画面で URL を保存するときの確かめ (パラメータなし) には 200 を返す
func (h *Usage) AdMobRewardGet(c echo.Context) error {
	rawQuery := c.Request().URL.RawQuery
	if rawQuery == "" {
		return c.NoContent(http.StatusOK)
	}
	if err := h.Service.RewardFromAdMob(c.Request().Context(), rawQuery); err != nil {
		if errors.Is(err, service.ErrAdRewardInvalid) {
			slog.Warn("admob reward rejected", slog.String("error", err.Error()))
			return c.JSON(http.StatusBadRequest, response.Message{Message: "Bad Request"})
		}
		slog.Error("admob reward failed", slog.String("error", err.Error()))
		return c.JSON(http.StatusInternalServerError, response.Message{Message: "Error!"})
	}
	return c.NoContent(http.StatusOK)
}
