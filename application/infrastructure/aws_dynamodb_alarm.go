package infrastructure

import (
	"context"
	"errors"
	"fmt"
	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/feature/dynamodb/attributevalue"
	"github.com/aws/aws-sdk-go-v2/feature/dynamodb/expression"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb/types"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
	"log/slog"
	"time"
)

// IsExistAlarm Alarmが存在するか
func (a *AWS) IsExistAlarm(alarmID string) (bool, error) {
	client, err := a.createDynamoDBClient()
	if err != nil {
		return false, err
	}

	// 既存レコードの取得
	getInput := &dynamodb.GetItemInput{
		TableName: aws.String(database.AlarmTableName),
		Key: map[string]types.AttributeValue{
			database.AlarmTableColumnAlarmID: &types.AttributeValueMemberS{
				Value: alarmID,
			},
		},
	}

	// 取得
	ctx := context.Background()
	response, err := client.GetItem(ctx, getInput)
	if err != nil {
		return false, err
	}

	if len(response.Item) == 0 {
		return false, nil
	} else {
		return true, nil
	}
}

func (a *AWS) GetAlarmList(userID string) ([]database.Alarm, error) {
	client, err := a.createDynamoDBClient()
	if err != nil {
		return []database.Alarm{}, err
	}

	// クエリ実行
	keyEx := expression.Key(database.AlarmTableColumnUserID).Equal(expression.Value(userID))
	expr, err := expression.NewBuilder().WithKeyCondition(keyEx).Build()
	if err != nil {
		return []database.Alarm{}, err
	}
	output, err := client.Query(context.TODO(), &dynamodb.QueryInput{
		TableName:                 aws.String(database.AlarmTableName),
		IndexName:                 aws.String(database.AlarmTableIndexUserID),
		ExpressionAttributeNames:  expr.Names(),
		ExpressionAttributeValues: expr.Values(),
		KeyConditionExpression:    expr.KeyCondition(),
	})
	if err != nil {
		return []database.Alarm{}, err
	}

	// 取得結果を struct の配列に変換
	alarmList := make([]database.Alarm, 0)
	for _, item := range output.Items {
		alarm := database.Alarm{}
		err := attributevalue.UnmarshalMap(item, &alarm)
		if err != nil {
			// 中身 (アラーム名・プッシュの宛先) はログに出さない
			slog.Warn("skip alarm that cannot be decoded", slog.String("error", err.Error()))
			continue
		}
		alarmList = append(alarmList, alarm)
	}

	return alarmList, nil
}

func (a *AWS) QueryByAlarmTime(hour int, minute int, weekday time.Weekday) ([]database.Alarm, error) {
	alarmTime := fmt.Sprintf("%02d-%02d", hour, minute)

	// clientの作成
	client, err := a.createDynamoDBClient()
	if err != nil {
		return []database.Alarm{}, err
	}

	keyEx := expression.Key(database.AlarmTableColumnTime).Equal(expression.Value(alarmTime))
	expr, err := expression.NewBuilder().WithKeyCondition(keyEx).Build()
	if err != nil {
		return []database.Alarm{}, err
	}

	output, err := client.Query(context.TODO(), &dynamodb.QueryInput{
		TableName:                 aws.String(database.AlarmTableName),
		IndexName:                 aws.String(database.AlarmTableIndexAlarmTime),
		ExpressionAttributeNames:  expr.Names(),
		ExpressionAttributeValues: expr.Values(),
		KeyConditionExpression:    expr.KeyCondition(),
	})
	if err != nil {
		return []database.Alarm{}, err
	}

	// 取得結果を struct の配列に変換
	alarmList := make([]database.Alarm, 0)
	for _, item := range output.Items {
		alarm := database.Alarm{}
		err := attributevalue.UnmarshalMap(item, &alarm)
		if err != nil {
			// 中身 (アラーム名・プッシュの宛先) はログに出さない
			slog.Warn("skip alarm that cannot be decoded", slog.String("error", err.Error()))
			continue
		}

		// 曜日が一致するもの
		switch weekday {
		case time.Sunday:
			if alarm.Sunday {
				alarmList = append(alarmList, alarm)
			}
		case time.Monday:
			if alarm.Monday {
				alarmList = append(alarmList, alarm)
			}
		case time.Tuesday:
			if alarm.Tuesday {
				alarmList = append(alarmList, alarm)
			}
		case time.Wednesday:
			if alarm.Wednesday {
				alarmList = append(alarmList, alarm)
			}
		case time.Thursday:
			if alarm.Thursday {
				alarmList = append(alarmList, alarm)
			}
		case time.Friday:
			if alarm.Friday {
				alarmList = append(alarmList, alarm)
			}
		case time.Saturday:
			if alarm.Saturday {
				alarmList = append(alarmList, alarm)
			}
		}
	}

	return alarmList, nil
}

func (a *AWS) InsertAlarm(alarm database.Alarm) error {
	// Alarm のバリデーション
	err := alarm.Validate()
	if err != nil {
		return err
	}

	client, err := a.createDynamoDBClient()
	if err != nil {
		fmt.Printf("err, %v", err)
		return err
	}

	// 新規レコードの追加
	av, err := attributevalue.MarshalMap(alarm)
	if err != nil {
		fmt.Printf("dynamodb marshal: %s\n", err.Error())
		return err
	}
	_, err = client.PutItem(context.Background(), &dynamodb.PutItemInput{
		TableName: aws.String(database.AlarmTableName),
		Item:      av,
	})
	if err != nil {
		fmt.Printf("put item: %s\n", err.Error())
		return err
	}

	return nil
}

// ErrAlarmNotOwned は、更新・削除しようとしたアラームが無いか、別の人のアラームのときに返す
var ErrAlarmNotOwned = errors.New("alarm not found or not owned by the user")

// alarmOwnerCondition は、アラームがあり、保存済みの userID が本人のときだけ書き換える条件
func alarmOwnerCondition(userID string) (*string, map[string]string, map[string]types.AttributeValue) {
	return aws.String("attribute_exists(#alarmID) AND #userID = :userID"),
		map[string]string{
			"#alarmID": database.AlarmTableColumnAlarmID,
			"#userID":  database.AlarmTableColumnUserID,
		},
		map[string]types.AttributeValue{
			":userID": &types.AttributeValueMemberS{Value: userID},
		}
}

// UpdateAlarm はアラームを丸ごと置き換える (PutItem)。保存済みのアラームが alarm.UserID の人のものでなければ ErrAlarmNotOwned を返す
func (a *AWS) UpdateAlarm(alarm database.Alarm) error {
	// Alarm のバリデーション
	err := alarm.Validate()
	if err != nil {
		fmt.Printf("err, %v", err)
		return err
	}

	// レコードを更新する
	client, err := a.createDynamoDBClient()
	if err != nil {
		fmt.Printf("err, %v", err)
		return err
	}

	av, err := attributevalue.MarshalMap(alarm)
	if err != nil {
		fmt.Printf("dynamodb marshal: %s\n", err.Error())
		return err
	}
	condition, names, values := alarmOwnerCondition(alarm.UserID)
	_, err = client.PutItem(context.Background(), &dynamodb.PutItemInput{
		TableName:                 aws.String(database.AlarmTableName),
		Item:                      av,
		ConditionExpression:       condition,
		ExpressionAttributeNames:  names,
		ExpressionAttributeValues: values,
	})
	var conditionFailed *types.ConditionalCheckFailedException
	if errors.As(err, &conditionFailed) {
		return ErrAlarmNotOwned
	}
	if err != nil {
		fmt.Printf("put item: %s\n", err.Error())
		return err
	}

	return nil
}

// DeleteAlarm は userID の人のアラームを消す。アラームが無いか別の人のものなら、消さずに ErrAlarmNotOwned を返す (API は成功として扱う)
func (a *AWS) DeleteAlarm(userID string, alarmID string) error {
	client, err := a.createDynamoDBClient()
	if err != nil {
		return err
	}

	condition, names, values := alarmOwnerCondition(userID)
	_, err = client.DeleteItem(context.Background(), &dynamodb.DeleteItemInput{
		TableName: aws.String(database.AlarmTableName),
		Key: map[string]types.AttributeValue{
			database.AlarmTableColumnAlarmID: &types.AttributeValueMemberS{Value: alarmID},
		},
		ConditionExpression:       condition,
		ExpressionAttributeNames:  names,
		ExpressionAttributeValues: values,
	})
	var conditionFailed *types.ConditionalCheckFailedException
	if errors.As(err, &conditionFailed) {
		return ErrAlarmNotOwned
	}
	return err
}

func (a *AWS) DeleteAlarmByTarget(target string) error {
	ctx := context.Background()
	client, err := a.createDynamoDBClient()
	if err != nil {
		return err
	}

	// target から Alarm を検索
	input := &dynamodb.QueryInput{
		TableName:              aws.String(database.AlarmTableName),
		IndexName:              aws.String(database.AlarmTableTargetIndexName),
		KeyConditionExpression: aws.String("target = :target"),
		ExpressionAttributeValues: map[string]types.AttributeValue{
			":target": &types.AttributeValueMemberS{Value: target},
		},
	}

	output, err := client.Query(ctx, input)
	if err != nil {
		return err
	}

	alarmIDs := make([]string, 0)
	for _, item := range output.Items {
		// alarmIDを取得
		alarm := database.Alarm{}
		if err := attributevalue.UnmarshalMap(item, &alarm); err != nil {
			return err
		}
		alarmIDs = append(alarmIDs, alarm.AlarmID)
	}

	return a.batchDeleteAlarm(ctx, alarmIDs)
}

func (a *AWS) DeleteUserAlarm(userID string) error {
	var err error
	var ctx = context.Background()

	client, err := a.createDynamoDBClient()
	if err != nil {
		return err
	}

	// userIDからアラームを検索
	output, err := client.Query(ctx, &dynamodb.QueryInput{
		TableName:              aws.String(database.AlarmTableName),
		IndexName:              aws.String(database.UserTableUserIdIndexName),
		KeyConditionExpression: aws.String("userID = :userID"),
		ExpressionAttributeValues: map[string]types.AttributeValue{
			":userID": &types.AttributeValueMemberS{Value: userID},
		},
	})
	if err != nil {
		return err
	}

	// UserID から取得した AlarmIDを取得
	alarmIDs := make([]string, 0)
	for _, item := range output.Items {
		// alarmIDを取得
		alarm := database.Alarm{}
		if err := attributevalue.UnmarshalMap(item, &alarm); err != nil {
			return err
		}
		alarmIDs = append(alarmIDs, alarm.AlarmID)
	}
	return a.batchDeleteAlarm(ctx, alarmIDs)
}

func (a *AWS) batchDeleteAlarm(ctx context.Context, alarmIDs []string) error {
	client, err := a.createDynamoDBClient()
	if err != nil {
		return err
	}

	// 一括削除のためのrequestItemsを作成
	requestItems := make([]types.WriteRequest, 0)

	// requestItemsを作成
	for _, alarmID := range alarmIDs {
		requestItem := types.WriteRequest{
			DeleteRequest: &types.DeleteRequest{
				Key: map[string]types.AttributeValue{
					database.AlarmTableColumnAlarmID: &types.AttributeValueMemberS{Value: alarmID},
				},
			},
		}
		requestItems = append(requestItems, requestItem)
	}

	// BatchWriteItem は1回最大25件のため、チャンク分割して実行
	const maxBatchSize = 25
	for i := 0; i < len(requestItems); i += maxBatchSize {
		end := i + maxBatchSize
		if end > len(requestItems) {
			end = len(requestItems)
		}
		chunk := requestItems[i:end]

		_, err = client.BatchWriteItem(ctx, &dynamodb.BatchWriteItemInput{
			RequestItems: map[string][]types.WriteRequest{
				database.AlarmTableName: chunk,
			},
		})
		if err != nil {
			return err
		}
	}
	return nil
}
