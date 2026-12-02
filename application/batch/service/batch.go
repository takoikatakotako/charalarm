package service

import (
	"fmt"
	"github.com/takoikatakotako/charalarm/environment"
	"github.com/takoikatakotako/charalarm/infrastructure"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
	"github.com/takoikatakotako/charalarm/infrastructure/queue"
	"log/slog"
	"math/rand"
	"runtime"
	"time"
)

type Batch struct {
	AWS                            infrastructure.AWS
	Environment                    environment.Environment
	randomCharaNameAndVoiceFileURL map[string]CharaNameAndVoiceFilePath
	// conversationCharas はキャラごとに会話できるか (メモ化)。VoIP の中身で端末に伝える。
	// nil は「キャラ情報を読めなかったので分からない」
	conversationCharas map[string]*bool
}

type CharaNameAndVoiceFilePath struct {
	CharaID       string
	CharaName     string
	VoiceFilePath string
}

func (b *Batch) QueryDynamoDBAndSendMessage(hour int, minute int, weekday time.Weekday) error {
	// クエリでアラームを取得
	alarmList, err := b.AWS.QueryByAlarmTime(hour, minute, weekday)
	if err != nil {
		return err
	}

	// BaseURLを取得
	resourceBaseURL := b.Environment.ResourceBaseURL
	if err != nil {
		return err
	}

	// 何回もDynamoDBにアクセスすると結構大変だからメモ化する

	// ランダム再生用のキャラクターのボイスを取得
	randomChara, err := b.AWS.GetRandomChara()
	if err != nil {
		return err
	}
	// GetRandomChara はボイスがあるキャラだけを返す
	randomCharaVoiceIndex := rand.Intn(len(randomChara.Calls))
	randomVoiceFileName := randomChara.Calls[randomCharaVoiceIndex].VoiceFileName

	// ランダム用のメモを作成
	b.randomCharaNameAndVoiceFileURL = map[string]CharaNameAndVoiceFilePath{}
	voiceFilePath := b.createVoiceFileURL(resourceBaseURL, randomChara.CharaID, randomVoiceFileName)
	b.randomCharaNameAndVoiceFileURL["RANDOM"] = CharaNameAndVoiceFilePath{CharaID: randomChara.CharaID, CharaName: randomChara.Name, VoiceFilePath: voiceFilePath}
	b.conversationCharas = map[string]*bool{
		randomChara.CharaID: conversationOf(randomChara),
	}

	// 変換してSQSに送信
	for _, alarm := range alarmList {
		// 有効ではない時は何もしない
		if alarm.Enable == false {
			continue
		}

		// タイプごとにだし分ける
		if alarm.Type == "IOS_VOIP_PUSH_NOTIFICATION" {
			err := b.forIOSVoIPPushNotification(resourceBaseURL, alarm)
			if err != nil {
				// 不明なターゲット
				pc, fileName, _, _ := runtime.Caller(1)
				funcName := runtime.FuncForPC(pc).Name()
				slog.Error(err.Error(), slog.String("file", fileName), slog.String("func", funcName))
				continue
			}
		}
	}
	return nil
}

func (b *Batch) createVoiceFileURL(resourceBaseURL string, charaID string, voiceFileName string) string {
	return fmt.Sprintf("%s/%s/%s", resourceBaseURL, charaID, voiceFileName)
}

func (b *Batch) forIOSVoIPPushNotification(resourceBaseURL string, alarm database.Alarm) error {
	// AlarmInfoに変換
	alarmInfo := queue.IOSVoIPPushAlarmInfoSQSMessage{}
	alarmInfo.AlarmID = alarm.AlarmID
	alarmInfo.UserID = alarm.UserID
	alarmInfo.SNSEndpointArn = alarm.Target
	alarmInfo.Call = alarm.Call

	//
	if alarm.CharaID == "" || alarm.CharaID == "RANDOM" {
		// CharaIDが無い場合 -> Charaとボイスをランダムにする
		alarmInfo.CharaID = b.randomCharaNameAndVoiceFileURL["RANDOM"].CharaID
		alarmInfo.CharaName = b.randomCharaNameAndVoiceFileURL["RANDOM"].CharaName
		alarmInfo.VoiceFileURL = b.randomCharaNameAndVoiceFileURL["RANDOM"].VoiceFilePath
	} else if alarm.CharaID != "" && alarm.CharaID != "RANDOM" && alarm.VoiceFileName != "" && alarm.VoiceFileName != "RANDOM" {
		// CharaIDがあり、VoiceFileNameがある場合 -> 指定のキャラを使い、指定のボイスを使用する
		alarmInfo.CharaID = alarm.CharaID
		alarmInfo.CharaName = alarm.CharaName
		alarmInfo.VoiceFileURL = b.createVoiceFileURL(resourceBaseURL, alarm.CharaID, alarm.VoiceFileName)
	} else {
		// CharaIDがあり、VoiceFileNameがない場合 -> 指定のキャラを使い、ボイスをランダム

		// メモ化が使われているかのチェック
		val, ok := b.randomCharaNameAndVoiceFileURL[alarm.CharaID]
		if ok {
			// キーがある場合
			alarmInfo.CharaID = val.CharaID
			alarmInfo.CharaName = val.CharaName
			alarmInfo.VoiceFileURL = val.VoiceFilePath
		} else {
			// キーがないのでDynamoDBから取得する
			chara, err := b.AWS.GetChara(alarm.CharaID)
			if err != nil {
				return err
			}
			b.conversationCharas[chara.CharaID] = conversationOf(chara)
			charaCallVoicesCount := len(chara.Calls)
			if charaCallVoicesCount == 0 && chara.ConversationTypeOf() != database.ConversationTypeNone {
				// 会話できるキャラは録音ボイスを使わず端末で会話するので、ボイスがなくてもそのキャラで鳴らす
				b.randomCharaNameAndVoiceFileURL[alarm.CharaID] = CharaNameAndVoiceFilePath{
					CharaID:   chara.CharaID,
					CharaName: chara.Name,
				}
			} else if charaCallVoicesCount == 0 {
				// アラームのボイスがまだないキャラは、鳴らさないよりはランダムなキャラで鳴らす
				slog.Warn("chara has no call voice, use random chara", slog.String("charaID", alarm.CharaID))
				b.randomCharaNameAndVoiceFileURL[alarm.CharaID] = b.randomCharaNameAndVoiceFileURL["RANDOM"]
			} else {
				charaCallVoiceIndex := rand.Intn(charaCallVoicesCount)
				charaCallVoiceFileName := chara.Calls[charaCallVoiceIndex].VoiceFileName
				b.randomCharaNameAndVoiceFileURL[alarm.CharaID] = CharaNameAndVoiceFilePath{
					CharaID:       chara.CharaID,
					CharaName:     chara.Name,
					VoiceFilePath: b.createVoiceFileURL(resourceBaseURL, chara.CharaID, charaCallVoiceFileName),
				}
			}

			// 設定
			memo := b.randomCharaNameAndVoiceFileURL[alarm.CharaID]
			alarmInfo.CharaID = memo.CharaID
			alarmInfo.CharaName = memo.CharaName
			alarmInfo.VoiceFileURL = memo.VoiceFilePath
		}
	}

	// 会話できるキャラなら、端末は録音ボイスを流さずに会話画面で電話に出る
	alarmInfo.Conversation = b.isConversationChara(alarmInfo.CharaID)

	// SQSに送信
	return b.AWS.SendAlarmInfoToVoIPPushQueue(alarmInfo)
}

// isConversationChara はキャラが会話できるかを返す。
// キャラ情報を読めなければ nil (分からない) にして、端末に保存した情報で決めてもらう
func (b *Batch) isConversationChara(charaID string) *bool {
	if charaID == "" {
		return nil
	}
	if b.conversationCharas == nil {
		b.conversationCharas = map[string]*bool{}
	}
	if conversation, ok := b.conversationCharas[charaID]; ok {
		return conversation
	}
	chara, err := b.AWS.GetChara(charaID)
	if err != nil {
		slog.Warn("failed to get chara for conversation flag", slog.String("charaID", charaID), slog.String("error", err.Error()))
		b.conversationCharas[charaID] = nil
		return nil
	}
	conversation := conversationOf(chara)
	b.conversationCharas[charaID] = conversation
	return conversation
}

// conversationOf はキャラが会話できるか (会話のタイプが none 以外か) を返す
func conversationOf(chara database.Chara) *bool {
	conversation := chara.ConversationTypeOf() != database.ConversationTypeNone
	return &conversation
}
