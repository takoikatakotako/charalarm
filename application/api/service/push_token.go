package service

import (
	"errors"
	"github.com/takoikatakotako/charalarm/common"
	"github.com/takoikatakotako/charalarm/infrastructure"
)

type PushToken struct {
	AWS infrastructure.AWS
}

func (p *PushToken) AddIOSPushToken(userID string, authToken string, pushToken string) error {
	// ユーザーを取得
	user, err := p.AWS.GetUser(userID)
	if err != nil {
		return err
	}

	// UserID, AuthTokenが一致するか確認する
	if user.UserID == userID && user.AuthToken == authToken {
		// Nothing
	} else {
		return errors.New(common.ErrorAuthenticationFailure)
	}

	// 既に作成されてるか確認
	if user.IOSPlatformInfo.PushToken == pushToken {
		return nil
	}

	// PlatformApplicationを作成
	snsEndpointArn, err := p.AWS.CreateIOSPushPlatformEndpoint(pushToken)
	if err != nil {
		return err
	}

	// DynamoDBに追加
	// トークンだけを書き換える（丸ごと書き直すと premiumPlanEventAt などが消える）
	return p.AWS.UpdateUserIOSPushToken(userID, pushToken, snsEndpointArn)
}

func (p *PushToken) AddIOSVoipPushToken(userID string, authToken string, voIPPushToken string) error {
	// ユーザーを取得
	user, err := p.AWS.GetUser(userID)
	if err != nil {
		return err
	}

	// UserID, AuthTokenが一致するか確認する
	if user.UserID == userID && user.AuthToken == authToken {
		// Nothing
	} else {
		return errors.New(common.ErrorAuthenticationFailure)
	}

	// 既に作成されてるか確認
	if user.IOSPlatformInfo.VoIPPushToken == voIPPushToken {
		return nil
	}

	// PlatformApplicationを作成
	snsEndpointArn, err := p.AWS.CreateIOSVoipPushPlatformEndpoint(voIPPushToken)
	if err != nil {
		return err
	}

	// DynamoDBに追加
	// トークンだけを書き換える（丸ごと書き直すと premiumPlanEventAt などが消える）
	return p.AWS.UpdateUserIOSVoIPPushToken(userID, voIPPushToken, snsEndpointArn)
}
