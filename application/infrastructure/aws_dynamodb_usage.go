package infrastructure

import (
	"context"
	"errors"
	"strconv"

	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/feature/dynamodb/attributevalue"
	"github.com/aws/aws-sdk-go-v2/feature/dynamodb/expression"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb/types"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
)

// AddUsage はその日の使用量を足して、足したあとの値を返す (なければ作る)。
func (a *AWS) AddUsage(usageKey string, chat int, ttsChars int, expiresAt int64) (database.Usage, error) {
	client, err := a.createDynamoDBClient()
	if err != nil {
		return database.Usage{}, err
	}

	update := expression.UpdateBuilder{}.
		Add(expression.Name(database.UsageTableChat), expression.Value(chat)).
		Add(expression.Name(database.UsageTableTTSChars), expression.Value(ttsChars)).
		Set(expression.Name(database.UsageTableExpiresAt), expression.Value(expiresAt))
	expr, err := expression.NewBuilder().WithUpdate(update).Build()
	if err != nil {
		return database.Usage{}, err
	}

	output, err := client.UpdateItem(context.Background(), &dynamodb.UpdateItemInput{
		TableName: aws.String(database.UsageTableName),
		Key: map[string]types.AttributeValue{
			database.UsageTableUsageKey: &types.AttributeValueMemberS{Value: usageKey},
		},
		ExpressionAttributeNames:  expr.Names(),
		ExpressionAttributeValues: expr.Values(),
		UpdateExpression:          expr.Update(),
		ReturnValues:              types.ReturnValueAllNew,
	})
	if err != nil {
		return database.Usage{}, err
	}

	usage := database.Usage{}
	if err := attributevalue.UnmarshalMap(output.Attributes, &usage); err != nil {
		return database.Usage{}, err
	}
	return usage, nil
}

// GetUsage はその日の使用量を返す。まだ使っていなければ 0 の使用量。
func (a *AWS) GetUsage(usageKey string) (database.Usage, error) {
	client, err := a.createDynamoDBClient()
	if err != nil {
		return database.Usage{}, err
	}
	output, err := client.GetItem(context.Background(), &dynamodb.GetItemInput{
		TableName: aws.String(database.UsageTableName),
		Key: map[string]types.AttributeValue{
			database.UsageTableUsageKey: &types.AttributeValueMemberS{Value: usageKey},
		},
	})
	if err != nil {
		return database.Usage{}, err
	}
	usage := database.Usage{UsageKey: usageKey}
	if output.Item == nil {
		return usage, nil
	}
	if err := attributevalue.UnmarshalMap(output.Item, &usage); err != nil {
		return database.Usage{}, err
	}
	return usage, nil
}

// AddAdReward は広告を見て増やした回数を 1 足す。その日にもう max 回増やしていたら足さずに false。
func (a *AWS) AddAdReward(usageKey string, max int, expiresAt int64) (bool, error) {
	client, err := a.createDynamoDBClient()
	if err != nil {
		return false, err
	}
	update := expression.UpdateBuilder{}.
		Add(expression.Name(database.UsageTableAdRewards), expression.Value(1)).
		Set(expression.Name(database.UsageTableExpiresAt), expression.Value(expiresAt))
	condition := expression.Or(
		expression.AttributeNotExists(expression.Name(database.UsageTableAdRewards)),
		expression.LessThan(expression.Name(database.UsageTableAdRewards), expression.Value(max)),
	)
	expr, err := expression.NewBuilder().WithUpdate(update).WithCondition(condition).Build()
	if err != nil {
		return false, err
	}
	_, err = client.UpdateItem(context.Background(), &dynamodb.UpdateItemInput{
		TableName: aws.String(database.UsageTableName),
		Key: map[string]types.AttributeValue{
			database.UsageTableUsageKey: &types.AttributeValueMemberS{Value: usageKey},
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

// AddAdRewardOnce は、広告の知らせ (markerKey) をはじめて受けたときだけ、その日の広告で増やした回数を 1 足す。
// 「受けた」という記録と回数を 1 つのトランザクションで書くので、途中で失敗しても記録だけが残ることはない
// (失敗したら AdMob がやり直したときに、もう一度数えられる)。
// 同じ知らせ・その日にもう max 回増やしていたときは、何も書かずに false。
func (a *AWS) AddAdRewardOnce(markerKey string, usageKey string, max int, expiresAt int64) (bool, error) {
	client, err := a.createDynamoDBClient()
	if err != nil {
		return false, err
	}
	update := expression.UpdateBuilder{}.
		Add(expression.Name(database.UsageTableAdRewards), expression.Value(1)).
		Set(expression.Name(database.UsageTableExpiresAt), expression.Value(expiresAt))
	condition := expression.Or(
		expression.AttributeNotExists(expression.Name(database.UsageTableAdRewards)),
		expression.LessThan(expression.Name(database.UsageTableAdRewards), expression.Value(max)),
	)
	expr, err := expression.NewBuilder().WithUpdate(update).WithCondition(condition).Build()
	if err != nil {
		return false, err
	}
	expiresAtValue := &types.AttributeValueMemberN{Value: strconv.FormatInt(expiresAt, 10)}
	_, err = client.TransactWriteItems(context.Background(), &dynamodb.TransactWriteItemsInput{
		TransactItems: []types.TransactWriteItem{
			{Put: &types.Put{
				TableName: aws.String(database.UsageTableName),
				Item: map[string]types.AttributeValue{
					database.UsageTableUsageKey:  &types.AttributeValueMemberS{Value: markerKey},
					database.UsageTableExpiresAt: expiresAtValue,
				},
				ConditionExpression:      aws.String("attribute_not_exists(#key)"),
				ExpressionAttributeNames: map[string]string{"#key": database.UsageTableUsageKey},
			}},
			{Update: &types.Update{
				TableName: aws.String(database.UsageTableName),
				Key: map[string]types.AttributeValue{
					database.UsageTableUsageKey: &types.AttributeValueMemberS{Value: usageKey},
				},
				UpdateExpression:          expr.Update(),
				ConditionExpression:       expr.Condition(),
				ExpressionAttributeNames:  expr.Names(),
				ExpressionAttributeValues: expr.Values(),
			}},
		},
	})
	var canceled *types.TransactionCanceledException
	if errors.As(err, &canceled) && onlyConditionalCheckFailed(canceled.CancellationReasons) {
		return false, nil
	}
	if err != nil {
		return false, err
	}
	return true, nil
}

// onlyConditionalCheckFailed は、トランザクションが条件 (同じ知らせ・上限) だけで取り消されたか。
// ほかの理由 (書き込みの衝突など) はやり直せるよう、エラーとして返す
func onlyConditionalCheckFailed(reasons []types.CancellationReason) bool {
	failed := false
	for _, reason := range reasons {
		switch aws.ToString(reason.Code) {
		case "", "None":
		case "ConditionalCheckFailed":
			failed = true
		default:
			return false
		}
	}
	return failed
}
