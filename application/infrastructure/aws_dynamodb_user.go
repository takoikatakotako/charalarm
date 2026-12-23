package infrastructure

import (
	"context"
	"encoding/base64"
	"errors"
	"fmt"
	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/feature/dynamodb/attributevalue"
	"github.com/aws/aws-sdk-go-v2/feature/dynamodb/expression"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb/types"
	"github.com/takoikatakotako/charalarm/common"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
)

// ScanUsers ユーザーをScanで取得する (管理画面用)
// cursor は LastEvaluatedKey の userID を base64 エンコードしたもの
func (a *AWS) ScanUsers(limit int, cursor string) ([]database.User, string, error) {
	client, err := a.createDynamoDBClient()
	if err != nil {
		return nil, "", err
	}

	scanInput := &dynamodb.ScanInput{
		TableName: aws.String(database.UserTableName),
		Limit:     aws.Int32(int32(limit)),
	}

	if cursor != "" {
		decoded, err := base64.URLEncoding.DecodeString(cursor)
		if err != nil {
			return nil, "", fmt.Errorf("invalid cursor: %w", err)
		}
		scanInput.ExclusiveStartKey = map[string]types.AttributeValue{
			database.UserTableUserId: &types.AttributeValueMemberS{
				Value: string(decoded),
			},
		}
	}

	ctx := context.Background()
	output, err := client.Scan(ctx, scanInput)
	if err != nil {
		return nil, "", err
	}

	users := make([]database.User, 0, len(output.Items))
	for _, item := range output.Items {
		user := database.User{}
		if err := attributevalue.UnmarshalMap(item, &user); err != nil {
			continue
		}
		users = append(users, user)
	}

	nextCursor := ""
	if last, ok := output.LastEvaluatedKey[database.UserTableUserId]; ok {
		if v, ok := last.(*types.AttributeValueMemberS); ok {
			nextCursor = base64.URLEncoding.EncodeToString([]byte(v.Value))
		}
	}

	return users, nextCursor, nil
}

// GetUser Userを取得する
func (a *AWS) GetUser(userID string) (database.User, error) {
	ctx := context.Background()

	client, err := a.createDynamoDBClient()
	if err != nil {
		return database.User{}, err
	}

	// 既存レコードの取得
	getInput := &dynamodb.GetItemInput{
		TableName: aws.String(database.UserTableName),
		Key: map[string]types.AttributeValue{
			database.UserTableUserId: &types.AttributeValueMemberS{
				Value: userID,
			},
		},
	}

	// 取得
	output, err := client.GetItem(ctx, getInput)
	if err != nil {
		return database.User{}, err
	}
	getUser := database.User{}

	if len(output.Item) == 0 {
		return database.User{}, errors.New(common.InvalidValue)
	}

	err = attributevalue.UnmarshalMap(output.Item, &getUser)
	if err != nil {
		return database.User{}, err
	}

	return getUser, nil
}

func (a *AWS) IsExistUser(userID string) (bool, error) {
	// DBClient作成
	client, err := a.createDynamoDBClient()
	if err != nil {
		return false, err
	}

	// 既存レコードの取得
	getInput := &dynamodb.GetItemInput{
		TableName: aws.String(database.UserTableName),
		Key: map[string]types.AttributeValue{
			database.UserTableUserId: &types.AttributeValueMemberS{
				Value: userID,
			},
		},
	}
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

func (a *AWS) InsertUser(user database.User) error {
	// Validate User
	err := database.ValidateUser(user)
	if err != nil {
		return err
	}

	// 新規レコードの追加
	ctx := context.Background()
	client, err := a.createDynamoDBClient()
	if err != nil {
		return err
	}

	av, err := attributevalue.MarshalMap(user)
	if err != nil {
		fmt.Printf("dynamodb marshal: %s\n", err.Error())
		return err
	}
	_, err = client.PutItem(ctx, &dynamodb.PutItemInput{
		TableName: aws.String(database.UserTableName),
		Item:      av,
	})
	if err != nil {
		fmt.Printf("put item: %s\n", err.Error())
		return err
	}

	return nil
}

func (a *AWS) UpdateUserPremiumPlan(userID string, enablePremiumPlan bool) error {
	client, err := a.createDynamoDBClient()
	if err != nil {
		return err
	}

	update := expression.UpdateBuilder{}.Set(expression.Name(database.UserTablePremiumPlan), expression.Value(enablePremiumPlan))
	expr, err := expression.NewBuilder().WithUpdate(update).Build()
	if err != nil {
		fmt.Printf("build update expression: %s\n", err.Error())
		return nil
	}
	updateInput := &dynamodb.UpdateItemInput{
		TableName: aws.String(database.UserTableName),
		Key: map[string]types.AttributeValue{
			database.UserTableUserId: &types.AttributeValueMemberS{
				Value: userID,
			},
		},
		// This block can get really out of hand on big updates
		ExpressionAttributeNames:  expr.Names(),
		ExpressionAttributeValues: expr.Values(),
		UpdateExpression:          expr.Update(),
	}

	ctx := context.Background()
	_, err = client.UpdateItem(ctx, updateInput)
	if err != nil {
		fmt.Printf("update item: %s\n", err.Error())
		return err
	}
	return nil
}

func (a *AWS) DeleteUser(userID string) error {
	client, err := a.createDynamoDBClient()
	if err != nil {
		return err
	}

	deleteInput := &dynamodb.DeleteItemInput{
		TableName: aws.String(database.UserTableName),
		Key: map[string]types.AttributeValue{
			database.UserTableUserId: &types.AttributeValueMemberS{
				Value: userID,
			},
		},
	}

	ctx := context.Background()
	_, err = client.DeleteItem(ctx, deleteInput)
	if err != nil {
		return err
	}

	return nil
}

// UpdateUserPremiumPlanIfNewer は、前に書いたイベントより新しいときだけプレミアムプランを書く。
// RevenueCat の Webhook は重複したり順番が入れ替わったりするので、古いイベントで上書きしない。
// 書いたかどうかを返す (古いイベントやいないユーザーなら false)。
func (a *AWS) UpdateUserPremiumPlanIfNewer(userID string, enablePremiumPlan bool, eventAtMs int64) (bool, error) {
	client, err := a.createDynamoDBClient()
	if err != nil {
		return false, err
	}

	update := expression.UpdateBuilder{}.
		Set(expression.Name(database.UserTablePremiumPlan), expression.Value(enablePremiumPlan)).
		Set(expression.Name(database.UserTablePremiumPlanEventAt), expression.Value(eventAtMs))
	eventAt := expression.Name(database.UserTablePremiumPlanEventAt)
	condition := expression.AttributeExists(expression.Name(database.UserTableUserId)).And(
		expression.Or(expression.AttributeNotExists(eventAt), eventAt.LessThan(expression.Value(eventAtMs))))
	expr, err := expression.NewBuilder().WithUpdate(update).WithCondition(condition).Build()
	if err != nil {
		return false, err
	}

	_, err = client.UpdateItem(context.Background(), &dynamodb.UpdateItemInput{
		TableName: aws.String(database.UserTableName),
		Key: map[string]types.AttributeValue{
			database.UserTableUserId: &types.AttributeValueMemberS{Value: userID},
		},
		ExpressionAttributeNames:  expr.Names(),
		ExpressionAttributeValues: expr.Values(),
		UpdateExpression:          expr.Update(),
		ConditionExpression:       expr.Condition(),
	})
	var conditionFailed *types.ConditionalCheckFailedException
	if errors.As(err, &conditionFailed) {
		return false, nil
	}
	if err != nil {
		return false, err
	}
	return true, nil
}

// UpdateUserIOSPushToken はお知らせ用の Push トークンだけを書き換える。
// 項目を丸ごと書き直す (PutItem) と、ほかで書いた項目 (premiumPlanEventAt など) を消したり、同時に書いたプレミアムを古い値に戻したりするため。
func (a *AWS) UpdateUserIOSPushToken(userID string, pushToken string, snsEndpoint string) error {
	return a.updateUserIOSPlatformInfo(userID, map[string]string{
		"pushToken":            pushToken,
		"pushTokenSNSEndpoint": snsEndpoint,
	})
}

// UpdateUserIOSVoIPPushToken は電話用 (VoIP) の Push トークンだけを書き換える。
func (a *AWS) UpdateUserIOSVoIPPushToken(userID string, voIPPushToken string, snsEndpoint string) error {
	return a.updateUserIOSPlatformInfo(userID, map[string]string{
		"voIPPushToken":            voIPPushToken,
		"voIPPushTokenSNSEndpoint": snsEndpoint,
	})
}

// updateUserIOSPlatformInfo は iosPlatformInfo の中の項目だけを書き換える。ユーザーがいなければ作らずにエラーを返す
func (a *AWS) updateUserIOSPlatformInfo(userID string, fields map[string]string) error {
	client, err := a.createDynamoDBClient()
	if err != nil {
		return err
	}

	// ふつうは 1 回で書く。中の項目を SET するには iosPlatformInfo が要るので、それも条件に入れる
	err = a.setUserIOSPlatformInfoFields(client, userID, fields)
	var conditionFailed *types.ConditionalCheckFailedException
	if !errors.As(err, &conditionFailed) {
		return err
	}

	// 条件に合わなかったとき（iosPlatformInfo の無い古いレコードか、ユーザーがいない）だけ、空の iosPlatformInfo を作ってやり直す。
	// ユーザーがいなければ、作らずにもう一度条件に合わずエラーになる
	if err := a.ensureUserIOSPlatformInfo(client, userID); err != nil {
		return err
	}
	return a.setUserIOSPlatformInfoFields(client, userID, fields)
}

// setUserIOSPlatformInfoFields は、ユーザーがいて iosPlatformInfo があるときだけ、中の項目を書き換える
func (a *AWS) setUserIOSPlatformInfoFields(client *dynamodb.Client, userID string, fields map[string]string) error {
	update := expression.UpdateBuilder{}
	for name, value := range fields {
		update = update.Set(expression.Name("iosPlatformInfo."+name), expression.Value(value))
	}
	condition := expression.AttributeExists(expression.Name(database.UserTableUserId)).And(
		expression.AttributeExists(expression.Name("iosPlatformInfo")))
	expr, err := expression.NewBuilder().WithUpdate(update).WithCondition(condition).Build()
	if err != nil {
		return err
	}

	_, err = client.UpdateItem(context.Background(), &dynamodb.UpdateItemInput{
		TableName: aws.String(database.UserTableName),
		Key: map[string]types.AttributeValue{
			database.UserTableUserId: &types.AttributeValueMemberS{Value: userID},
		},
		ExpressionAttributeNames:  expr.Names(),
		ExpressionAttributeValues: expr.Values(),
		UpdateExpression:          expr.Update(),
		ConditionExpression:       expr.Condition(),
	})
	return err
}

// ensureUserIOSPlatformInfo は、ユーザーがいて iosPlatformInfo が無いときだけ、空の iosPlatformInfo を作る。
// ほかの項目 (premiumPlanEventAt など) には触らない
func (a *AWS) ensureUserIOSPlatformInfo(client *dynamodb.Client, userID string) error {
	emptyInfo, err := attributevalue.Marshal(database.UserIOSPlatformInfo{})
	if err != nil {
		return err
	}
	info := expression.Name("iosPlatformInfo")
	update := expression.UpdateBuilder{}.Set(info, expression.Value(emptyInfo))
	condition := expression.AttributeExists(expression.Name(database.UserTableUserId)).And(expression.AttributeNotExists(info))
	expr, err := expression.NewBuilder().WithUpdate(update).WithCondition(condition).Build()
	if err != nil {
		return err
	}

	_, err = client.UpdateItem(context.Background(), &dynamodb.UpdateItemInput{
		TableName: aws.String(database.UserTableName),
		Key: map[string]types.AttributeValue{
			database.UserTableUserId: &types.AttributeValueMemberS{Value: userID},
		},
		ExpressionAttributeNames:  expr.Names(),
		ExpressionAttributeValues: expr.Values(),
		UpdateExpression:          expr.Update(),
		ConditionExpression:       expr.Condition(),
	})
	// すでにある (ふつうの場合)、またはユーザーがいない (このあとの書き換えでエラーになる) なら何もしない
	var conditionFailed *types.ConditionalCheckFailedException
	if errors.As(err, &conditionFailed) {
		return nil
	}
	return err
}
