package service

import (
	"github.com/takoikatakotako/charalarm/api/service/input"
	"github.com/takoikatakotako/charalarm/api/service/output"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
)

func convertTooUserInfoOutput(user database.User) output.UserInfo {
	return output.UserInfo{
		UserID:          user.UserID,
		AuthToken:       maskAuthToken(user.AuthToken),
		Platform:        user.Platform,
		PremiumPlan:     user.PremiumPlan,
		IOSPlatformInfo: convertToIOSPlatformInfoOutput(user.IOSPlatformInfo),
	}
}

func convertToIOSPlatformInfoOutput(iOSPlatformInfo database.UserIOSPlatformInfo) output.IOSPlatformInfo {
	return output.IOSPlatformInfo{
		PushToken:                iOSPlatformInfo.PushToken,
		PushTokenSNSEndpoint:     iOSPlatformInfo.PushTokenSNSEndpoint,
		VoIPPushToken:            iOSPlatformInfo.VoIPPushToken,
		VoIPPushTokenSNSEndpoint: iOSPlatformInfo.VoIPPushTokenSNSEndpoint,
	}
}

func convertToDatabaseAlarm(alarm input.Alarm, target string) database.Alarm {
	// request.Alarmは時差があるため、UTCのdatabase.Alarmに変換する
	var alarmHour int
	var alarmMinute int
	var alarmSunday bool
	var alarmMonday bool
	var alarmTuesday bool
	var alarmWednesday bool
	var alarmThursday bool
	var alarmFriday bool
	var alarmSaturday bool

	// 時差を計算
	diff := (float32(alarm.Hour) + float32(alarm.Minute)/60.0) - alarm.TimeDifference
	if diff > 24 {
		// tomorrow
		diff -= 24.0
		alarmHour = int(diff)
		alarmMinute = int((diff-float32(alarmHour))*60 + 0.5)
		alarmSunday = alarm.Monday
		alarmMonday = alarm.Tuesday
		alarmTuesday = alarm.Wednesday
		alarmWednesday = alarm.Thursday
		alarmThursday = alarm.Friday
		alarmFriday = alarm.Saturday
		alarmSaturday = alarm.Sunday
	} else if diff >= 0 {
		// today
		alarmHour = int(diff)
		alarmMinute = int((diff-float32(alarmHour))*60 + 0.5)
		alarmSunday = alarm.Sunday
		alarmMonday = alarm.Monday
		alarmTuesday = alarm.Tuesday
		alarmWednesday = alarm.Wednesday
		alarmThursday = alarm.Thursday
		alarmFriday = alarm.Friday
		alarmSaturday = alarm.Saturday
	} else {
		// yesterday
		diff += 24.0
		alarmHour = int(diff)
		alarmMinute = int((diff-float32(alarmHour))*60 + 0.5)
		alarmSunday = alarm.Saturday
		alarmMonday = alarm.Sunday
		alarmTuesday = alarm.Monday
		alarmWednesday = alarm.Tuesday
		alarmThursday = alarm.Wednesday
		alarmFriday = alarm.Thursday
		alarmSaturday = alarm.Friday
	}

	databaseAlarm := database.Alarm{
		AlarmID:        alarm.AlarmID,
		UserID:         alarm.UserID,
		Type:           alarm.Type,
		Target:         target,
		Enable:         alarm.Enable,
		Name:           alarm.Name,
		Hour:           alarmHour,
		Minute:         alarmMinute,
		TimeDifference: alarm.TimeDifference,
		CharaID:        alarm.CharaID,
		CharaName:      alarm.CharaName,
		VoiceFileName:  alarm.VoiceFileName,
		Sunday:         alarmSunday,
		Monday:         alarmMonday,
		Tuesday:        alarmTuesday,
		Wednesday:      alarmWednesday,
		Thursday:       alarmThursday,
		Friday:         alarmFriday,
		Saturday:       alarmSaturday,
		Call:           alarm.Call,
	}
	databaseAlarm.SetAlarmTime()
	return databaseAlarm
}

func convertToAlarmOutput(alarm database.Alarm) output.Alarm {
	// UTCのdatabase.Alarmを時差のあるresponse.Alarmに変換する
	var alarmHour int
	var alarmMinute int
	var alarmSunday bool
	var alarmMonday bool
	var alarmTuesday bool
	var alarmWednesday bool
	var alarmThursday bool
	var alarmFriday bool
	var alarmSaturday bool

	// 時差を計算
	diff := (float32(alarm.Hour) + float32(alarm.Minute)/60.0) + alarm.TimeDifference
	if diff > 24 {
		// tomorrow
		diff -= 24.0
		alarmHour = int(diff)
		alarmMinute = int((diff-float32(alarmHour))*60 + 0.5)
		alarmSunday = alarm.Monday
		alarmMonday = alarm.Tuesday
		alarmTuesday = alarm.Wednesday
		alarmWednesday = alarm.Thursday
		alarmThursday = alarm.Friday
		alarmFriday = alarm.Saturday
		alarmSaturday = alarm.Sunday
	} else if diff >= 0 {
		// today
		alarmHour = int(diff)
		alarmMinute = int((diff-float32(alarmHour))*60 + 0.5)
		alarmSunday = alarm.Sunday
		alarmMonday = alarm.Monday
		alarmTuesday = alarm.Tuesday
		alarmWednesday = alarm.Wednesday
		alarmThursday = alarm.Thursday
		alarmFriday = alarm.Friday
		alarmSaturday = alarm.Saturday
	} else {
		// yesterday
		diff += 24.0
		alarmHour = int(diff)
		alarmMinute = int((diff-float32(alarmHour))*60 + 0.5)
		alarmSaturday = alarm.Friday
		alarmFriday = alarm.Thursday
		alarmThursday = alarm.Wednesday
		alarmWednesday = alarm.Tuesday
		alarmTuesday = alarm.Monday
		alarmMonday = alarm.Sunday
		alarmSunday = alarm.Saturday
	}

	return output.Alarm{
		AlarmID:        alarm.AlarmID,
		UserID:         alarm.UserID,
		Type:           alarm.Type,
		Enable:         alarm.Enable,
		Name:           alarm.Name,
		Hour:           alarmHour,
		Minute:         alarmMinute,
		TimeDifference: alarm.TimeDifference,
		CharaID:        alarm.CharaID,
		CharaName:      alarm.CharaName,
		VoiceFileName:  alarm.VoiceFileName,
		Sunday:         alarmSunday,
		Monday:         alarmMonday,
		Tuesday:        alarmTuesday,
		Wednesday:      alarmWednesday,
		Thursday:       alarmThursday,
		Friday:         alarmFriday,
		Saturday:       alarmSaturday,
		Call:           alarm.Call,
	}
}

func convertToCharaOutputs(databaseCharas []database.Chara, baseURL string) []output.Chara {
	charaOutputs := make([]output.Chara, 0)
	for i := 0; i < len(databaseCharas); i++ {
		// 一覧にはタップのセリフを含めない (キャラを選んだときの取得で返す)
		charaOutput := convertToCharaOutput(databaseCharas[i], baseURL, nil)
		charaOutputs = append(charaOutputs, charaOutput)
	}
	return charaOutputs
}

// convertToCharaOutput はキャラを返す形にする。tapLines はキャラを選んだときの取得だけで渡す (一覧は nil)。
func convertToCharaOutput(databaseChara database.Chara, baseURL string, tapLines []database.CharaTapLine) output.Chara {
	return output.Chara{
		CharaID:          databaseChara.CharaID,
		Enable:           databaseChara.Enable,
		Name:             databaseChara.Name,
		CreatedAt:        databaseChara.CreatedAt,
		UpdatedAt:        databaseChara.UpdatedAd,
		Description:      databaseChara.Description,
		PortraitImageURL: convertToCharaPortraitImageURL(databaseChara, baseURL),
		Profiles:         databaseCharaProfileListToResponseCharaProfileList(databaseChara.Profiles),
		Resources:        databaseCharaToResponseCharaResourceList(databaseChara, baseURL),
		Expression:       databaseCharaExpressionMapToResponseCharaExpressionMap(databaseChara.Expressions, baseURL, databaseChara.CharaID),
		Calls:            databaseCharaCallListToResponseCharaCallList(databaseChara.Calls, baseURL, databaseChara.CharaID),
		Appearance:       convertToCharaAppearance(databaseChara, baseURL),
		Appearances:      convertToCharaAppearances(databaseChara, baseURL),
		TapLines:         convertToCharaTapLines(databaseChara.CharaID, tapLines, baseURL),
		Conversation:     convertToCharaConversation(databaseChara),
	}
}

// convertToCharaPortraitImageURL はキャラ選びのカードの絵の URL を返す。登録していなければ空。
func convertToCharaPortraitImageURL(databaseChara database.Chara, baseURL string) string {
	if databaseChara.PortraitFileName == "" {
		return ""
	}
	return createFileURL(baseURL, databaseChara.CharaID, databaseChara.PortraitFileName)
}

// convertToCharaTapLines はボイスができているタップのセリフを返す。
func convertToCharaTapLines(charaID string, tapLines []database.CharaTapLine, baseURL string) []output.CharaTapLine {
	lines := make([]output.CharaTapLine, 0, len(tapLines))
	for _, line := range tapLines {
		if line.VoiceFileName == "" {
			continue
		}
		lines = append(lines, output.CharaTapLine{
			Language:     line.LanguageOf(),
			Text:         line.Text,
			VoiceFileURL: createFileURL(baseURL, charaID, line.VoiceFileName),
			When: output.CharaTapLineWhen{
				Dates:    nonNilStrings(line.When.Dates),
				Hours:    nonNilInts(line.When.Hours),
				Weekdays: nonNilInts(line.When.Weekdays),
			},
		})
	}
	return lines
}

func nonNilStrings(s []string) []string {
	if s == nil {
		return []string{}
	}
	return s
}

func nonNilInts(s []int) []int {
	if s == nil {
		return []int{}
	}
	return s
}

// convertToCharaAppearances はキャラの選べる見た目を返す。そろっているファイルから決める:
// Live2D のモデルがあれば Live2D、VRM のファイル名があれば 3D、表情の画像があれば立ち絵。既定の見た目 (appearanceType) を先頭にする。
func convertToCharaAppearances(databaseChara database.Chara, baseURL string) []output.CharaAppearance {
	appearances := make([]output.CharaAppearance, 0, 3)
	if databaseChara.Live2DFileName != "" {
		appearances = append(appearances, output.CharaAppearance{
			Type:         database.AppearanceTypeLive2D,
			ModelFileURL: createFileURL(baseURL, databaseChara.CharaID, databaseChara.Live2DFileName),
		})
	}
	if databaseChara.VRMFileName != "" {
		appearances = append(appearances, output.CharaAppearance{
			Type:         database.AppearanceTypeVRM,
			ModelFileURL: createFileURL(baseURL, databaseChara.CharaID, databaseChara.VRMFileName),
			VRMSettings:  databaseChara.VRMSettings,
		})
	}
	if hasExpressionImage(databaseChara) {
		appearances = append(appearances, output.CharaAppearance{Type: database.AppearanceTypeIllustration})
	}
	if len(appearances) == 0 {
		return []output.CharaAppearance{convertToCharaAppearance(databaseChara, baseURL)}
	}

	// 既定の見た目を先頭にする
	defaultType := databaseChara.AppearanceTypeOf()
	for i, appearance := range appearances {
		if appearance.Type == defaultType && i > 0 {
			appearances[0], appearances[i] = appearances[i], appearances[0]
		}
	}
	return appearances
}

func hasExpressionImage(databaseChara database.Chara) bool {
	for _, expression := range databaseChara.Expressions {
		if len(expression.ImageFileNames) > 0 {
			return true
		}
	}
	return false
}

func convertToCharaAppearance(databaseChara database.Chara, baseURL string) output.CharaAppearance {
	appearance := output.CharaAppearance{Type: databaseChara.AppearanceTypeOf()}
	if appearance.Type == database.AppearanceTypeVRM && databaseChara.VRMFileName != "" {
		appearance.ModelFileURL = createFileURL(baseURL, databaseChara.CharaID, databaseChara.VRMFileName)
		appearance.VRMSettings = databaseChara.VRMSettings
	}
	if appearance.Type == database.AppearanceTypeLive2D && databaseChara.Live2DFileName != "" {
		appearance.ModelFileURL = createFileURL(baseURL, databaseChara.CharaID, databaseChara.Live2DFileName)
	}
	return appearance
}

func databaseCharaProfileListToResponseCharaProfileList(databaseCharaProfiles []database.CharaProfile) []output.CharaProfile {
	responseCharaProfileList := make([]output.CharaProfile, 0)
	for i := 0; i < len(databaseCharaProfiles); i++ {
		responseCharaProfile := databaseCharaProfileToResponseCharaProfile(databaseCharaProfiles[i])
		responseCharaProfileList = append(responseCharaProfileList, responseCharaProfile)
	}
	return responseCharaProfileList
}

func databaseCharaProfileToResponseCharaProfile(databaseCharaProfile database.CharaProfile) output.CharaProfile {
	return output.CharaProfile{
		Title: databaseCharaProfile.Title,
		Name:  databaseCharaProfile.Name,
		URL:   databaseCharaProfile.URL,
	}
}

func databaseCharaToResponseCharaResourceList(databaseChara database.Chara, resourceBaseURL string) []output.CharaResource {
	// response2.CharaResourcesを作成
	responseCharaResources := make([]output.CharaResource, 0)

	// expressionsのリソースを生成
	for _, databaseCharaExpression := range databaseChara.Expressions {
		for _, imageFileName := range databaseCharaExpression.ImageFileNames {
			responseCharaResources = append(responseCharaResources, output.CharaResource{
				FileURL: createFileURL(resourceBaseURL, databaseChara.CharaID, imageFileName),
			})
		}

		for _, voiceFileName := range databaseCharaExpression.VoiceFileNames {
			responseCharaResources = append(responseCharaResources, output.CharaResource{
				FileURL: createFileURL(resourceBaseURL, databaseChara.CharaID, voiceFileName),
			})
		}
	}

	// タップのセリフのボイスは入れない (数百個あるので、アプリが流すときにダウンロードする)

	// callsのリソースを生成
	for _, databaseCharaCall := range databaseChara.Calls {
		responseCharaResources = append(responseCharaResources, output.CharaResource{
			FileURL: createFileURL(resourceBaseURL, databaseChara.CharaID, databaseCharaCall.VoiceFileName),
		})
	}

	// 表情と電話で同じファイルを使うことがあるので、重複を除く (順番は保つ)
	return uniqueCharaResources(responseCharaResources)
}

func uniqueCharaResources(resources []output.CharaResource) []output.CharaResource {
	seen := make(map[string]struct{}, len(resources))
	unique := make([]output.CharaResource, 0, len(resources))
	for _, resource := range resources {
		if _, ok := seen[resource.FileURL]; ok {
			continue
		}
		seen[resource.FileURL] = struct{}{}
		unique = append(unique, resource)
	}
	return unique
}

func databaseCharaExpressionMapToResponseCharaExpressionMap(databaseCharaExpressionMap map[string]database.CharaExpression, baseURL string, charaID string) map[string]output.CharaExpression {
	responseCharaExpressionMap := map[string]output.CharaExpression{}
	for key, databaseCharaExpression := range databaseCharaExpressionMap {
		// 画像とボイスにBase URLを追加する
		responseImages := make([]string, 0)
		for _, imageFileName := range databaseCharaExpression.ImageFileNames {
			responseImages = append(responseImages, createFileURL(baseURL, charaID, imageFileName))
		}
		responseVoices := make([]string, 0)
		for _, voiceFileName := range databaseCharaExpression.VoiceFileNames {
			responseVoices = append(responseVoices, createFileURL(baseURL, charaID, voiceFileName))
		}

		responseCharaExpression := output.CharaExpression{
			ImageFileURLs: responseImages,
			VoiceFileURLs: responseVoices,
		}
		responseCharaExpressionMap[key] = responseCharaExpression
	}
	return responseCharaExpressionMap
}

func databaseCharaCallListToResponseCharaCallList(databaseCharaCallList []database.CharaCall, baseURL string, charaID string) []output.CharaCall {
	responseCharaCallList := make([]output.CharaCall, 0)
	for i := 0; i < len(databaseCharaCallList); i++ {
		responseCharaCall := databaseCharaCallToResponseCharaCall(databaseCharaCallList[i], baseURL, charaID)
		responseCharaCallList = append(responseCharaCallList, responseCharaCall)
	}
	return responseCharaCallList
}

func databaseCharaCallToResponseCharaCall(databaseCharaCall database.CharaCall, baseURL string, charaID string) output.CharaCall {
	return output.CharaCall{
		Message:       databaseCharaCall.Message,
		VoiceFileName: databaseCharaCall.VoiceFileName,
		VoiceFileURL:  createFileURL(baseURL, charaID, databaseCharaCall.VoiceFileName),
	}
}

func createFileURL(resourceBaseURL string, charaID string, fileName string) string {
	return resourceBaseURL + "/" + charaID + "/" + fileName
}

// 2文字目移行の文字を*に変換
func maskAuthToken(authToken string) string {
	length := len(authToken)
	var r = ""
	for i := 0; i < length; i++ {
		if i == 0 {
			r += authToken[0:1]
		} else if i == 1 {
			r += authToken[1:2]
		} else {
			r += "*"
		}
	}
	return r
}
