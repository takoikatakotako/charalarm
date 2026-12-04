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

// ClaimOnce は key をはじめて使うときだけ true を返す (同じ知らせが二度届いても一度だけ数えるため)。
// usage-table に置き、expiresAt (TTL) で消える。
func (a *AWS) ClaimOnce(key string, expiresAt int64) (bool, error) {
	client, err := a.createDynamoDBClient()
	if err != nil {
		return false, err
	}
	_, err = client.PutItem(context.Background(), &dynamodb.PutItemInput{
		TableName: aws.String(database.UsageTableName),
		Item: map[string]types.AttributeValue{
			database.UsageTableUsageKey:  &types.AttributeValueMemberS{Value: key},
			database.UsageTableExpiresAt: &types.AttributeValueMemberN{Value: strconv.FormatInt(expiresAt, 10)},
		},
		ConditionExpression: aws.String("attribute_not_exists(#key)"),
		ExpressionAttributeNames: map[string]string{
			"#key": database.UsageTableUsageKey,
		},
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
