package queue

import "github.com/takoikatakotako/charalarm/infrastructure/database"

type IOSVoIPPushAlarmInfoSQSMessage struct {
	AlarmID        string `json:"alarmID"`
	UserID         string `json:"userID"`
	SNSEndpointArn string `json:"snsEndpointArn"`
	CharaID        string `json:"charaID"`
	CharaName      string `json:"charaName"`
	VoiceFileURL   string `json:"voiceFileURL"`
	// Conversation はキャラが会話できるか。true なら端末は会話画面で電話に出る。
	// キャラ情報を読めなかったときは nil (端末に保存した情報で決めてもらう)
	Conversation *bool `json:"conversation,omitempty"`
	// Call はアラームの電話（AI 会話）の設定。nil ならアプリ共通の設定
	Call *database.AlarmCall `json:"call,omitempty"`
}
