package service

import (
	"errors"
	"fmt"
	"regexp"
	"sort"
	"strings"
	"time"

	"github.com/aws/aws-sdk-go-v2/service/dynamodb/types"
	"github.com/takoikatakotako/charalarm/admin_api/service/output"
	"github.com/takoikatakotako/charalarm/infrastructure"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
)

var (
	// ErrInvalidChara は入力がキャラのタイプに合わないときのエラー。
	ErrInvalidChara = errors.New("invalid chara")
	// ErrCharaAlreadyExists は追加しようとした charaID のキャラがもうあるときのエラー。
	ErrCharaAlreadyExists = errors.New("chara already exists")
)

// charaIDPattern はリバースドメイン形式 (例: com.charalarm.yui)。S3 のパスにも使う。
var charaIDPattern = regexp.MustCompile(`^[a-z0-9-]+(\.[a-z0-9-]+)+$`)

type Chara struct {
	AWS infrastructure.AWS
}

// ScanCharas キャラ一覧を表示順 (displayOrder の昇順、同じなら charaID 順) で返す (enable の有無に関わらず全件)。
func (s *Chara) ScanCharas() ([]output.Chara, error) {
	charaList, err := s.AWS.GetCharaList()
	if err != nil {
		return nil, err
	}

	out := make([]output.Chara, 0, len(charaList))
	for _, c := range charaList {
		out = append(out, toCharaOutput(c))
	}
	sort.SliceStable(out, func(i, j int) bool {
		if out[i].Settings.DisplayOrder != out[j].Settings.DisplayOrder {
			return out[i].Settings.DisplayOrder < out[j].Settings.DisplayOrder
		}
		return out[i].CharaID < out[j].CharaID
	})
	return out, nil
}

// GetChara 指定 charaID のキャラを返す。
func (s *Chara) GetChara(charaID string) (output.Chara, error) {
	chara, err := s.AWS.GetChara(charaID)
	if err != nil {
		return output.Chara{}, err
	}
	return toCharaOutput(chara), nil
}

// CreateChara キャラを追加する。calls と expressions は空で作り、リソースと一緒にあとから足す。
func (s *Chara) CreateChara(charaID string, settings output.CharaSettings) (output.Chara, error) {
	if !charaIDPattern.MatchString(charaID) {
		return output.Chara{}, fmt.Errorf("%w: charaID はリバースドメイン形式 (例: com.charalarm.yui) にしてください", ErrInvalidChara)
	}
	if err := validateCharaSettings(settings); err != nil {
		return output.Chara{}, err
	}

	today := time.Now().Format("2006-01-02")
	chara := database.Chara{
		CharaID:     charaID,
		CreatedAt:   today,
		UpdatedAd:   today,
		Profiles:    []database.CharaProfile{},
		Expressions: map[string]database.CharaExpression{},
		Calls:       []database.CharaCall{},
	}
	applyCharaSettings(&chara, settings)

	if err := s.AWS.CreateChara(chara); err != nil {
		var conditionalCheckFailed *types.ConditionalCheckFailedException
		if errors.As(err, &conditionalCheckFailed) {
			return output.Chara{}, ErrCharaAlreadyExists
		}
		return output.Chara{}, err
	}
	return toCharaOutput(chara), nil
}

// UpdateChara 既存キャラの設定を更新する (calls と expressions はそのまま)。
func (s *Chara) UpdateChara(charaID string, settings output.CharaSettings) (output.Chara, error) {
	if err := validateCharaSettings(settings); err != nil {
		return output.Chara{}, err
	}

	chara, err := s.AWS.GetChara(charaID)
	if err != nil {
		return output.Chara{}, err
	}

	applyCharaSettings(&chara, settings)
	chara.UpdatedAd = time.Now().Format("2006-01-02")

	updated, err := s.AWS.UpdateCharaFields(chara, updatedCharaFields(settings))
	if err != nil {
		return output.Chara{}, err
	}
	return toCharaOutput(updated), nil
}

// updatedCharaFields は設定の保存で書き換える chara-table の項目。applyCharaSettings が変える項目とそろえる。
// 話し方は送られてきたときだけ入れる。話し方を知らない古い画面の保存で、同時に保存された話し方を戻さない。
func updatedCharaFields(settings output.CharaSettings) []string {
	fields := []string{
		"updated_at", "enable", "name", "description", "profiles", "displayOrder", "preset", "portraitFileName",
		"appearanceType", "vrmFileName", "live2DFileName", "vrmSettings",
		"conversationType", "voiceProvider", "conversationPrompt", "voicevoxStyleID", "conversationLanguages",
		"geminiVoice", "geminiVoiceStyle", "callOpeningPrompt", "callEndingPrompt", "callNoInputEndingPrompt",
	}
	if settings.ConversationStyles != nil {
		fields = append(fields, "conversationStyles")
	}
	return fields
}

// validateCharaSettings はタイプごとに必要な項目がそろっているかを確かめる。
func validateCharaSettings(settings output.CharaSettings) error {
	if settings.Name == "" {
		return fmt.Errorf("%w: 名前を入れてください", ErrInvalidChara)
	}

	if err := validateVRMSettings(settings.VRMSettings); err != nil {
		return err
	}
	if err := validateLive2DFileName(settings.Live2DFileName); err != nil {
		return err
	}

	switch settings.AppearanceType {
	case database.AppearanceTypeIllustration:
	case database.AppearanceTypeVRM:
		// 準備中は VRM がなくてもよいが、有効にするなら要る
		if settings.Enable && settings.VRMFileName == "" {
			return fmt.Errorf("%w: VRM のキャラを有効にするには、VRM のファイル名を入れてください", ErrInvalidChara)
		}
	case database.AppearanceTypeLive2D:
		if settings.Enable && settings.Live2DFileName == "" {
			return fmt.Errorf("%w: Live2D のキャラを有効にするには、model3.json のパスを入れてください", ErrInvalidChara)
		}
	default:
		return fmt.Errorf("%w: 見た目のタイプ %q はありません", ErrInvalidChara, settings.AppearanceType)
	}

	for language := range settings.ConversationStyles {
		if !database.IsSupportedLanguage(language) {
			return fmt.Errorf("%w: 話し方の言語 %q はありません", ErrInvalidChara, language)
		}
	}

	switch settings.ConversationType {
	case database.ConversationTypeNone:
	case database.ConversationTypeVoicevox, database.ConversationTypeGemini:
		if settings.ConversationPrompt == "" {
			return fmt.Errorf("%w: 会話するキャラには人格プロンプトを入れてください", ErrInvalidChara)
		}
		if settings.ConversationType == database.ConversationTypeVoicevox && settings.VoicevoxStyleID < 0 {
			return fmt.Errorf("%w: VOICEVOX のスタイル ID は 0 以上にしてください", ErrInvalidChara)
		}
		if len(settings.ConversationLanguages) == 0 {
			return fmt.Errorf("%w: 会話できる言語を1つ以上選んでください", ErrInvalidChara)
		}
		for _, language := range settings.ConversationLanguages {
			if !database.IsSupportedLanguage(language) {
				return fmt.Errorf("%w: 会話の言語 %q はありません", ErrInvalidChara, language)
			}
			// VOICEVOX は日本語しか話せない
			if settings.ConversationType == database.ConversationTypeVoicevox && language != database.LanguageJapanese {
				return fmt.Errorf("%w: VOICEVOX のキャラは日本語でしか会話できません", ErrInvalidChara)
			}
		}
	default:
		return fmt.Errorf("%w: 会話のタイプ %q はありません", ErrInvalidChara, settings.ConversationType)
	}
	return nil
}

// applyCharaSettings は管理画面で編集する項目を chara に書く。
func applyCharaSettings(chara *database.Chara, settings output.CharaSettings) {
	chara.Enable = settings.Enable
	chara.Name = settings.Name
	chara.Description = settings.Description
	chara.Profiles = make([]database.CharaProfile, 0, len(settings.Profiles))
	for _, p := range settings.Profiles {
		chara.Profiles = append(chara.Profiles, database.CharaProfile{Title: p.Title, Name: p.Name, URL: p.URL})
	}
	chara.DisplayOrder = settings.DisplayOrder
	chara.Preset = settings.Preset
	chara.PortraitFileName = settings.PortraitFileName
	chara.AppearanceType = settings.AppearanceType
	chara.VRMFileName = settings.VRMFileName
	chara.Live2DFileName = settings.Live2DFileName
	chara.VRMSettings = settings.VRMSettings
	chara.ConversationType = settings.ConversationType
	// conversationType を書いたキャラは古い voiceProvider を使わない
	chara.VoiceProvider = ""
	chara.ConversationPrompt = settings.ConversationPrompt
	// 話し方を知らない古い画面から保存しても、消さない
	if settings.ConversationStyles != nil {
		chara.ConversationStyles = trimConversationStyles(settings.ConversationStyles)
	}
	chara.VoicevoxStyleID = settings.VoicevoxStyleID
	chara.ConversationLanguages = settings.ConversationLanguages
	chara.GeminiVoice = settings.GeminiVoice
	chara.GeminiVoiceStyle = settings.GeminiVoiceStyle
	chara.CallOpeningPrompt = settings.CallOpeningPrompt
	chara.CallEndingPrompt = settings.CallEndingPrompt
	chara.CallNoInputEndingPrompt = settings.CallNoInputEndingPrompt
}

// trimConversationStyles は空の話し方を外す。
func trimConversationStyles(styles map[string]string) map[string]string {
	trimmed := make(map[string]string, len(styles))
	for language, style := range styles {
		if style = strings.TrimSpace(style); style != "" {
			trimmed[language] = style
		}
	}
	return trimmed
}

// conversationStylesOf は、いま使える言語の話し方だけを返す (返したものをそのまま保存できるように)。
func conversationStylesOf(c database.Chara) map[string]string {
	styles := map[string]string{}
	for language, style := range c.ConversationStyles {
		if database.IsSupportedLanguage(language) {
			styles[language] = style
		}
	}
	return styles
}

func toCharaOutput(c database.Chara) output.Chara {
	profiles := make([]output.CharaProfile, 0, len(c.Profiles))
	for _, p := range c.Profiles {
		profiles = append(profiles, output.CharaProfile{Title: p.Title, Name: p.Name, URL: p.URL})
	}

	calls := make([]output.CharaCall, 0, len(c.Calls))
	for _, call := range c.Calls {
		calls = append(calls, output.CharaCall{Message: call.Message, VoiceFileName: call.VoiceFileName})
	}

	expressions := make(map[string]output.CharaExpression, len(c.Expressions))
	for name, e := range c.Expressions {
		expressions[name] = output.CharaExpression{
			ImageFileNames: e.ImageFileNames,
			VoiceFileNames: e.VoiceFileNames,
		}
	}

	return output.Chara{
		CharaID:     c.CharaID,
		CreatedAt:   c.CreatedAt,
		UpdatedAt:   c.UpdatedAd,
		Calls:       calls,
		Expressions: expressions,
		Settings: output.CharaSettings{
			Enable:                  c.Enable,
			Name:                    c.Name,
			Description:             c.Description,
			Profiles:                profiles,
			DisplayOrder:            c.DisplayOrder,
			Preset:                  c.Preset,
			PortraitFileName:        c.PortraitFileName,
			AppearanceType:          c.AppearanceTypeOf(),
			VRMFileName:             c.VRMFileName,
			Live2DFileName:          c.Live2DFileName,
			VRMSettings:             c.VRMSettings,
			ConversationType:        c.ConversationTypeOf(),
			ConversationPrompt:      c.ConversationPrompt,
			ConversationStyles:      conversationStylesOf(c),
			VoicevoxStyleID:         c.VoicevoxStyleID,
			ConversationLanguages:   c.ConversationLanguagesOf(),
			GeminiVoice:             c.GeminiVoice,
			GeminiVoiceStyle:        c.GeminiVoiceStyle,
			CallOpeningPrompt:       c.CallOpeningPrompt,
			CallEndingPrompt:        c.CallEndingPrompt,
			CallNoInputEndingPrompt: c.CallNoInputEndingPrompt,
		},
	}
}

// validateLive2DFileName は Live2D のモデルの入口のパスを確かめる。空はよい (Live2D を使わない)。
// 端末はこのフォルダごとキャッシュするので、model3.json はフォルダの中に置く (キャラのフォルダの直下は不可)
func validateLive2DFileName(fileName string) error {
	if fileName == "" {
		return nil
	}
	if !strings.HasSuffix(fileName, ".model3.json") {
		return fmt.Errorf("%w: Live2D は model3.json のパスを入れてください (%q)", ErrInvalidChara, fileName)
	}
	parts := strings.Split(fileName, "/")
	if len(parts) != 2 || parts[0] == "" || parts[0] == "." || parts[0] == ".." || strings.HasPrefix(fileName, "/") {
		return fmt.Errorf("%w: Live2D は「フォルダ名/名前.model3.json」の形で入れてください (%q)", ErrInvalidChara, fileName)
	}
	return nil
}

// validateVRMSettings は 3D モデルの動き方の数字が使える範囲かを確かめる。書いていない項目は確かめない
func validateVRMSettings(v *database.VRMSettings) error {
	if v == nil {
		return nil
	}
	inRange := func(value *float64, minimum, maximum float64) bool {
		return value == nil || (*value >= minimum && *value <= maximum)
	}
	if !inRange(v.MouthMaxOpen, 0, 1) || !inRange(v.SmileWeight, 0, 1) || !inRange(v.SpeakingEmotionDamping, 0, 1) {
		return fmt.Errorf("%w: 口の開き具合・微笑みの強さ・表情を弱める割合は 0〜1 にしてください", ErrInvalidChara)
	}
	if !inRange(v.MouthOpenSpeed, 1, 60) || !inRange(v.MouthCloseSpeed, 1, 60) {
		return fmt.Errorf("%w: 口の開く・閉じる速さは 1〜60 にしてください", ErrInvalidChara)
	}
	if v.MouthExpression != nil && len(*v.MouthExpression) > 64 {
		return fmt.Errorf("%w: 口パクに使う表情の名前が長すぎます", ErrInvalidChara)
	}
	if len(v.SmileExpressions) > 10 {
		return fmt.Errorf("%w: 微笑みの口の表情は 10 個までにしてください", ErrInvalidChara)
	}
	return nil
}
