package infrastructure

import (
	"context"
	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb"
	"github.com/aws/aws-sdk-go-v2/service/dynamodb/types"
	"github.com/google/uuid"
	"github.com/stretchr/testify/assert"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
	"testing"
	"time"
)

func TestDynamoDBRepository_InsertUser(t *testing.T) {
	// AWS Repository
	repository := AWS{Profile: "local"}

	// ユーザー作成
	userID := uuid.New().String()
	authToken := uuid.New().String()
	insertUser := createUser(userID, authToken)
	err := repository.InsertUser(insertUser)
	if err != nil {
		t.Errorf("unexpected error: %v", err)
	}

	// Get
	getUser, err := repository.GetUser(userID)
	if err != nil {
		t.Errorf("unexpected error: %v", err)
	}

	// Assert
	assert.Equal(t, userID, getUser.UserID)
	assert.Equal(t, authToken, getUser.AuthToken)
}

func TestInsertUserAndExist(t *testing.T) {
	// AWS Repository
	repository := AWS{Profile: "local"}

	// UserInfo
	userID := uuid.New().String()
	authToken := uuid.New().String()

	// IsExist
	firstIsExist, err := repository.IsExistUser(userID)
	if err != nil {
		t.Errorf("unexpected error: %v", err)
	}

	// Assert
	assert.Equal(t, firstIsExist, false)

	// Insert
	insertUser := createUser(userID, authToken)
	err = repository.InsertUser(insertUser)
	if err != nil {
		t.Errorf("unexpected error: %v", err)
	}

	// IsExist
	secondIsExist, err := repository.IsExistUser(userID)
	if err != nil {
		t.Errorf("unexpected error: %v", err)
	}

	// Assert
	assert.Equal(t, secondIsExist, true)
}

func TestInsertUserAndDelete(t *testing.T) {
	// AWS Repository
	repository := AWS{Profile: "local"}

	userID := uuid.New().String()
	authToken := uuid.New().String()

	// Insert
	insertUser := createUser(userID, authToken)
	err := repository.InsertUser(insertUser)
	if err != nil {
		t.Errorf("unexpected error: %v", err)
	}

	// IsExist
	firstIsExist, err := repository.IsExistUser(userID)
	if err != nil {
		t.Errorf("unexpected error: %v", err)
	}

	// Assert
	assert.Equal(t, firstIsExist, true)

	// Delete
	err = repository.DeleteUser(userID)
	if err != nil {
		t.Errorf("unexpected error: %v", err)
	}

	// IsExist
	secondIsExist, err := repository.IsExistUser(userID)
	if err != nil {
		t.Errorf("unexpected error: %v", err)
	}

	// Assert
	assert.Equal(t, secondIsExist, false)
}

func TestDynamoDBRepository_UpdateUserPremiumPlan(t *testing.T) {
	// AWS Repository
	repository := AWS{Profile: "local"}

	userID := uuid.New().String()
	authToken := uuid.New().String()

	// Insert
	insertUser := createUser(userID, authToken)
	err := repository.InsertUser(insertUser)
	if err != nil {
		t.Errorf("unexpected error: %v", err)
	}

	// Get User
	user, err := repository.GetUser(userID)
	if err != nil {
		t.Errorf("unexpected error: %v", err)
	}

	// Assert
	assert.Equal(t, user.PremiumPlan, false)

	// Update
	err = repository.UpdateUserPremiumPlan(userID, true)
	if err != nil {
		t.Errorf("unexpected error: %v", err)
	}

	// Get Updated User
	updatedUser, err := repository.GetUser(userID)
	if err != nil {
		t.Errorf("unexpected error: %v", err)
	}

	// Assert
	assert.Equal(t, updatedUser.PremiumPlan, true)
}

// private methods
func createUser(userID string, authToken string) database.User {
	platform := "iOS"
	currentTime := time.Now()

	user := database.User{
		UserID:      userID,
		AuthToken:   authToken,
		Platform:    platform,
		PremiumPlan: false,
		CreatedAt:   currentTime.Format(time.RFC3339),
		UpdatedAt:   currentTime.Format(time.RFC3339),
	}
	return user
}

// Push トークンを書き換えても、ほかの項目 (プレミアムとそのイベントの時刻) は残る
func TestDynamoDBRepository_UpdateUserPushTokenKeepsPremiumPlanEventAt(t *testing.T) {
	repository := AWS{Profile: "local"}
	userID := uuid.New().String()
	assert.NoError(t, repository.InsertUser(createUser(userID, uuid.New().String())))

	written, err := repository.UpdateUserPremiumPlanIfNewer(userID, true, 2000)
	assert.NoError(t, err)
	assert.True(t, written)

	assert.NoError(t, repository.UpdateUserIOSPushToken(userID, "push-token", "push-endpoint"))
	assert.NoError(t, repository.UpdateUserIOSVoIPPushToken(userID, "voip-token", "voip-endpoint"))

	user, err := repository.GetUser(userID)
	assert.NoError(t, err)
	assert.True(t, user.PremiumPlan)
	assert.Equal(t, "push-token", user.IOSPlatformInfo.PushToken)
	assert.Equal(t, "push-endpoint", user.IOSPlatformInfo.PushTokenSNSEndpoint)
	assert.Equal(t, "voip-token", user.IOSPlatformInfo.VoIPPushToken)
	assert.Equal(t, "voip-endpoint", user.IOSPlatformInfo.VoIPPushTokenSNSEndpoint)

	// イベントの時刻が残っていれば、古いイベントでは書き換わらない
	written, err = repository.UpdateUserPremiumPlanIfNewer(userID, false, 1000)
	assert.NoError(t, err)
	assert.False(t, written)
}

// いないユーザーの Push トークンは書かない (項目を作らない)
func TestDynamoDBRepository_UpdateUserPushTokenNoUser(t *testing.T) {
	repository := AWS{Profile: "local"}
	userID := uuid.New().String()
	assert.Error(t, repository.UpdateUserIOSPushToken(userID, "push-token", "push-endpoint"))
	exists, err := repository.IsExistUser(userID)
	assert.NoError(t, err)
	assert.False(t, exists)
}

// iosPlatformInfo の無い古いレコードでも、トークンを書け、ほかの項目は残る
func TestDynamoDBRepository_UpdateUserPushTokenWithoutPlatformInfo(t *testing.T) {
	repository := AWS{Profile: "local"}
	userID := uuid.New().String()

	// iosPlatformInfo の無いレコードを直接入れる
	client, err := repository.createDynamoDBClient()
	assert.NoError(t, err)
	_, err = client.PutItem(context.Background(), &dynamodb.PutItemInput{
		TableName: aws.String(database.UserTableName),
		Item: map[string]types.AttributeValue{
			"userID":      &types.AttributeValueMemberS{Value: userID},
			"authToken":   &types.AttributeValueMemberS{Value: uuid.New().String()},
			"platform":    &types.AttributeValueMemberS{Value: "iOS"},
			"premiumPlan": &types.AttributeValueMemberBOOL{Value: false},
			"createdAt":   &types.AttributeValueMemberS{Value: "2020-01-01T00:00:00Z"},
			"updatedAt":   &types.AttributeValueMemberS{Value: "2020-01-01T00:00:00Z"},
		},
	})
	assert.NoError(t, err)

	written, err := repository.UpdateUserPremiumPlanIfNewer(userID, true, 2000)
	assert.NoError(t, err)
	assert.True(t, written)

	assert.NoError(t, repository.UpdateUserIOSVoIPPushToken(userID, "voip-token", "voip-endpoint"))
	assert.NoError(t, repository.UpdateUserIOSPushToken(userID, "push-token", "push-endpoint"))

	user, err := repository.GetUser(userID)
	assert.NoError(t, err)
	assert.True(t, user.PremiumPlan)
	assert.Equal(t, "push-token", user.IOSPlatformInfo.PushToken)
	assert.Equal(t, "push-endpoint", user.IOSPlatformInfo.PushTokenSNSEndpoint)
	assert.Equal(t, "voip-token", user.IOSPlatformInfo.VoIPPushToken)
	assert.Equal(t, "voip-endpoint", user.IOSPlatformInfo.VoIPPushTokenSNSEndpoint)

	written, err = repository.UpdateUserPremiumPlanIfNewer(userID, false, 1000)
	assert.NoError(t, err)
	assert.False(t, written)
}
