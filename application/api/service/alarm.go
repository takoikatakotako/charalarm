package service

import (
	"errors"
	"fmt"
	"github.com/takoikatakotako/charalarm/api/service/input"
	"github.com/takoikatakotako/charalarm/api/service/output"
	"github.com/takoikatakotako/charalarm/common"
	"github.com/takoikatakotako/charalarm/infrastructure"
	"log/slog"
	"runtime"
)

const (
	// MaxUsersAlarm は 1 人が作れるアラームの数。プレミアムの上限（iOS の maxPremiumAlarms）と同じ
	MaxUsersAlarm = 3
)

type Alarm struct {
	AWS infrastructure.AWS
}

// AddAlarm アラームを追加
func (a *Alarm) AddAlarm(input input.AddAlarm) error {
	// ユーザーを取得
	user, err := a.AWS.GetUser(input.UserID)
	if err != nil {
		return err
	}

	// UserID, AuthToken, Alarm.UserID が一致する
	if user.UserID == input.UserID && user.AuthToken == input.AuthToken && input.Alarm.UserID == input.UserID {
	} else {
		return errors.New(common.ErrorAuthenticationFailure)
	}

	// 既に登録されたアラームの件数を取得
	list, err := a.AWS.GetAlarmList(user.UserID)
	if err != nil {
		return err
	}

	// すでに上限まであれば、もう作れない
	if len(list) >= MaxUsersAlarm {
		return errors.New(common.ErrorTooManyAlarms)
	}

	// すでに登録されていないか調べる
	isExist, err := a.AWS.IsExistAlarm(input.Alarm.AlarmID)
	if err != nil {
		// すでに登録されているのが贈られてくのは不審
		pc, fileName, _, _ := runtime.Caller(1)
		funcName := runtime.FuncForPC(pc).Name()
		slog.Error(err.Error(), slog.String("file", fileName), slog.String("func", funcName))
		return err
	}
	if isExist {
		return errors.New(common.ErrorAlarmAlreadyExists)
	}

	// DatabaseAlarmに変換
	var target string
	if input.Alarm.Type == "IOS_PUSH_NOTIFICATION" {
		target = user.IOSPlatformInfo.PushTokenSNSEndpoint
	} else if input.Alarm.Type == "IOS_VOIP_PUSH_NOTIFICATION" {
		target = user.IOSPlatformInfo.VoIPPushTokenSNSEndpoint
	} else {
		// 不明なターゲット
		pc, fileName, _, _ := runtime.Caller(1)
		funcName := runtime.FuncForPC(pc).Name()
		slog.Error("Unknown alarm type", slog.String("alarmType", input.Alarm.Type), slog.String("file", fileName), slog.String("func", funcName))
		return errors.New(common.ErrorInvalidValue)
	}
	if input.Alarm.Call != nil && !input.Alarm.Call.IsValid() {
		return invalidValue("alarm: call time limit", slog.Int("time_limit", input.Alarm.Call.TimeLimit))
	}
	databaseAlarm := convertToDatabaseAlarm(input.Alarm, target)

	// アラームを追加する
	return a.AWS.InsertAlarm(databaseAlarm)
}

// EditAlarm アラームを更新
func (a *Alarm) EditAlarm(input input.EditAlarm) error {
	// ユーザーを取得
	user, err := a.AWS.GetUser(input.UserID)
	if err != nil {
		return err
	}

	// UserID, AuthToken, Alarm.UserID が一致する
	if user.UserID == input.UserID && user.AuthToken == input.AuthToken && input.Alarm.UserID == input.UserID {
	} else {
		return errors.New(common.ErrorAuthenticationFailure)
	}

	// DatabaseAlarmに変換
	var target string
	if input.Alarm.Type == "IOS_PUSH_NOTIFICATION" {
		target = user.IOSPlatformInfo.PushTokenSNSEndpoint
	} else if input.Alarm.Type == "IOS_VOIP_PUSH_NOTIFICATION" {
		target = user.IOSPlatformInfo.VoIPPushTokenSNSEndpoint
	} else {
		// 不明なターゲット
		pc, fileName, _, _ := runtime.Caller(1)
		funcName := runtime.FuncForPC(pc).Name()
		slog.Error("Unknown alarm type", slog.String("alarmType", input.Alarm.Type), slog.String("file", fileName), slog.String("func", funcName))
		return errors.New(common.ErrorInvalidValue)
	}

	if input.Alarm.Call != nil && !input.Alarm.Call.IsValid() {
		return invalidValue("alarm: call time limit", slog.Int("time_limit", input.Alarm.Call.TimeLimit))
	}
	databaseAlarm := convertToDatabaseAlarm(input.Alarm, target)

	// アラームを更新する。保存済みのアラームが本人のものでなければ、UpdateAlarm が書き換えずに失敗する
	return a.AWS.UpdateAlarm(databaseAlarm)
}

// DeleteAlarm アラームを削除
func (a *Alarm) DeleteAlarm(userID string, authToken string, alarmID string) error {
	// ユーザーを取得
	anonymousUser, err := a.AWS.GetUser(userID)
	if err != nil {
		return err
	}

	// UserID, AuthTokenが一致するか確認する
	if anonymousUser.UserID != userID || anonymousUser.AuthToken != authToken {
		return errors.New(common.AuthenticationFailure)
	}

	// アラームを削除する。本人のアラームが無ければ (消し済み・別の人のもの) 何も消さずに成功とする。
	// 削除の応答が届かずに再送されても、失敗と出さないため
	err = a.AWS.DeleteAlarm(userID, alarmID)
	if errors.Is(err, infrastructure.ErrAlarmNotOwned) {
		return nil
	}
	return err
}

// GetAlarms アラームを取得
func (a *Alarm) GetAlarms(userID string, authToken string) (output.GetAlarms, error) {
	// ユーザーを取得
	user, err := a.AWS.GetUser(userID)
	if err != nil {
		fmt.Println("GetUser failer")
		return output.GetAlarms{}, err
	}

	// UserID, AuthTokenが一致するか確認する
	if user.UserID == userID && user.AuthToken == authToken {
		databaseAlarmList, err := a.AWS.GetAlarmList(userID)
		if err != nil {
			fmt.Println("GetAlarms failer")
			return output.GetAlarms{}, err
		}

		// responseAlarmListに変換
		alarms := make([]output.Alarm, 0)
		for i := 0; i < len(databaseAlarmList); i++ {
			databaseAlarm := databaseAlarmList[i]
			responseAlarm := convertToAlarmOutput(databaseAlarm)
			alarms = append(alarms, responseAlarm)
		}

		return output.GetAlarms{
			Alarms: alarms,
		}, nil
	} else {
		pc, fileName, _, _ := runtime.Caller(1)
		funcName := runtime.FuncForPC(pc).Name()
		msg := fmt.Sprintf("Authentication Failure, UserID: %s", user.UserID)
		slog.Error(msg, slog.String("file", fileName), slog.String("func", funcName))
		return output.GetAlarms{}, errors.New(common.ErrorAuthenticationFailure)
	}
}
