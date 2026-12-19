package service

import (
	"context"
	"errors"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/takoikatakotako/charalarm/api/service/llm"
	"github.com/takoikatakotako/charalarm/api/service/tts"
	"github.com/takoikatakotako/charalarm/api/service/weather"
	"github.com/takoikatakotako/charalarm/infrastructure/database"
)

func TestValidateChatInput(t *testing.T) {
	user := llm.Message{Role: llm.RoleUser, Content: "おはよう"}

	tests := []struct {
		name    string
		input   ChatInput
		wantErr bool
	}{
		{"最小", ChatInput{Messages: []llm.Message{user}}, false},
		{"system を含む", ChatInput{Messages: []llm.Message{{Role: llm.RoleSystem, Content: "電話に出たところ"}, user}}, false},
		{"記憶と現在時刻つき", ChatInput{
			Memory:   "呼び方はたこさん",
			Context:  &ChatContext{Now: "2026-10-11T07:00:00+09:00", TimeZone: "Asia/Tokyo"},
			Messages: []llm.Message{user},
		}, false},
		{"英語", ChatInput{Language: "en", Messages: []llm.Message{user}}, false},
		{"ドイツ語", ChatInput{Language: "de", Messages: []llm.Message{user}}, false},
		{"中国語 (繁体字)", ChatInput{Language: "zh-Hant", Messages: []llm.Message{user}}, false},
		{"知らない言語", ChatInput{Language: "xx", Messages: []llm.Message{user}}, true},
		{"カレンダーを読める", ChatInput{Capabilities: []string{CapabilityCalendarRead}, Messages: []llm.Message{user}}, false},
		{"知らない道具", ChatInput{Capabilities: []string{"contacts.read"}, Messages: []llm.Message{user}}, true},
		{"道具の呼び出しと結果", ChatInput{Messages: []llm.Message{
			user,
			{Role: llm.RoleAssistant, ToolCalls: []llm.ToolCall{{ID: "call_1", Name: ToolCalendarToday}}},
			{Role: llm.RoleTool, ToolCallID: "call_1", Content: "[]"},
		}}, false},
		{"知らない道具の呼び出し", ChatInput{Messages: []llm.Message{
			user, {Role: llm.RoleAssistant, ToolCalls: []llm.ToolCall{{ID: "call_1", Name: "contacts.read"}}},
		}}, true},
		{"結果の ID がない", ChatInput{Messages: []llm.Message{user, {Role: llm.RoleTool, Content: "[]"}}}, true},
		{"結果が長すぎる", ChatInput{Messages: []llm.Message{
			user, {Role: llm.RoleTool, ToolCallID: "call_1", Content: strings.Repeat("a", chatMaxToolResultLength+1)},
		}}, true},
		{"user が道具を呼ぶ", ChatInput{Messages: []llm.Message{
			{Role: llm.RoleUser, Content: "x", ToolCalls: []llm.ToolCall{{ID: "call_1", Name: ToolCalendarToday}}},
		}}, true},
		{"メッセージなし", ChatInput{}, true},
		{"メッセージが多すぎる", ChatInput{Messages: repeatMessage(user, chatMaxMessages+1)}, true},
		{"メッセージが上限ちょうど", ChatInput{Messages: repeatMessage(user, chatMaxMessages)}, false},
		{"未知の role", ChatInput{Messages: []llm.Message{{Role: "tool", Content: "x"}}}, true},
		{"空のメッセージ", ChatInput{Messages: []llm.Message{{Role: llm.RoleUser, Content: ""}}}, true},
		{"メッセージが長すぎる", ChatInput{Messages: []llm.Message{{Role: llm.RoleUser, Content: strings.Repeat("あ", chatMaxMessageLength+1)}}}, true},
		{"メッセージが上限ちょうど（文字数で数える）", ChatInput{Messages: []llm.Message{{Role: llm.RoleUser, Content: strings.Repeat("あ", chatMaxMessageLength)}}}, false},
		{"記憶が長すぎる", ChatInput{Memory: strings.Repeat("あ", chatMaxMemoryLength+1), Messages: []llm.Message{user}}, true},
		{"現在時刻の形式が違う", ChatInput{Context: &ChatContext{Now: "2026/10/11 07:00"}, Messages: []llm.Message{user}}, true},
		{"タイムゾーンが長すぎる", ChatInput{
			Context:  &ChatContext{Now: "2026-10-11T07:00:00+09:00", TimeZone: strings.Repeat("a", chatMaxTimeZoneLength+1)},
			Messages: []llm.Message{user},
		}, true},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			err := validateChatInput(tt.input)
			if tt.wantErr {
				assert.Error(t, err)
			} else {
				assert.NoError(t, err)
			}
		})
	}
}

func TestBuildChatMessages(t *testing.T) {
	user := llm.Message{Role: llm.RoleUser, Content: "おはよう"}

	t.Run("キャラ設定 → 安全 → 話し方 → 記憶 → 現在時刻 → 会話の順に並ぶ", func(t *testing.T) {
		messages, err := buildChatMessages("あなたはずんだもんです。", ChatInput{
			Memory:   "呼び方はたこさん",
			Context:  &ChatContext{Now: "2026-10-11T07:05:00+09:00", TimeZone: "Asia/Tokyo"},
			Messages: []llm.Message{user},
		})
		assert.NoError(t, err)
		assert.Len(t, messages, 7)

		assert.Equal(t, llm.Message{Role: llm.RoleSystem, Content: "あなたはずんだもんです。"}, messages[0])

		// 子どもも使うので、キャラ設定のすぐあとに守ってほしいことを入れる (#378)
		assert.Equal(t, llm.Message{Role: llm.RoleSystem, Content: chatSafetyInstruction}, messages[1])

		assert.Equal(t, llm.Message{Role: llm.RoleSystem, Content: chatSpeechInstruction}, messages[2])

		// カレンダーを読めない端末なので、予定を作らないよう伝える
		assert.Equal(t, llm.Message{Role: llm.RoleSystem, Content: chatNoCalendarInstruction}, messages[3])

		assert.Equal(t, llm.RoleSystem, messages[4].Role)
		assert.Contains(t, messages[4].Content, "<memory>\n呼び方はたこさん\n</memory>")

		assert.Equal(t, llm.Message{
			Role: llm.RoleSystem,
			Content: "現在の日時: 2026年10月11日(日) 07:05（Asia/Tokyo）\n" +
				"今は朝です。あいさつや話す内容は、この時刻に合わせてください（朝でなければ「おはよう」とは言わないでください）。",
		}, messages[5])

		assert.Equal(t, user, messages[6])
	})

	t.Run("英語のときは、会話のあと (最後) に英語で話す指示を入れる", func(t *testing.T) {
		messages, err := buildChatMessages("あなたは時守しおりです。", ChatInput{Language: "en", Messages: []llm.Message{user}})
		assert.NoError(t, err)
		assert.Equal(t, []llm.Message{
			{Role: llm.RoleSystem, Content: "あなたは時守しおりです。"},
			{Role: llm.RoleSystem, Content: chatSafetyInstruction},
			{Role: llm.RoleSystem, Content: chatSpeechInstruction},
			{Role: llm.RoleSystem, Content: chatNoCalendarInstruction},
			user,
			{Role: llm.RoleSystem, Content: chatLanguageInstruction("en")},
		}, messages)
	})

	t.Run("省略したものは入れない（安全と話し方の指示は常に入る）", func(t *testing.T) {
		messages, err := buildChatMessages("", ChatInput{Messages: []llm.Message{user}})
		assert.NoError(t, err)
		assert.Equal(t, []llm.Message{
			{Role: llm.RoleSystem, Content: chatSafetyInstruction},
			{Role: llm.RoleSystem, Content: chatSpeechInstruction},
			{Role: llm.RoleSystem, Content: chatNoCalendarInstruction},
			user,
		}, messages)
	})

	t.Run("カレンダーを読める端末なら、道具で確かめるよう伝える", func(t *testing.T) {
		messages, err := buildChatMessages("", ChatInput{Capabilities: []string{CapabilityCalendarRead}, Messages: []llm.Message{user}})
		assert.NoError(t, err)
		assert.Equal(t, llm.Message{Role: llm.RoleSystem, Content: chatCalendarInstruction}, messages[2])
	})
}

func TestFormatChatTime(t *testing.T) {
	assert.Equal(t, "2026年10月11日(日) 23:59", formatChatTimeString(t, "2026-10-11T23:59:00+09:00", ""))
	// 端末のオフセットのまま表示する
	assert.Equal(t, "2026年10月10日(土) 14:00（UTC）", formatChatTimeString(t, "2026-10-10T14:00:00Z", "UTC"))
}

func formatChatTimeString(t *testing.T, now string, timeZone string) string {
	t.Helper()
	messages, err := buildChatMessages("", ChatInput{
		Context:  &ChatContext{Now: now, TimeZone: timeZone},
		Messages: []llm.Message{{Role: llm.RoleUser, Content: "x"}},
	})
	assert.NoError(t, err)
	line, _, _ := strings.Cut(messages[3].Content, "\n")
	return strings.TrimPrefix(line, "現在の日時: ")
}

func TestTimeOfDay(t *testing.T) {
	// 夜に「おはよう」と言わないよう、20時は夜
	assert.Equal(t, "夜", timeOfDay(20))
	assert.Equal(t, "夜", timeOfDay(3))
	assert.Equal(t, "朝", timeOfDay(4))
	assert.Equal(t, "朝", timeOfDay(10))
	assert.Equal(t, "昼", timeOfDay(11))
	assert.Equal(t, "夕方", timeOfDay(16))
	assert.Equal(t, "夜", timeOfDay(19))
}

func repeatMessage(m llm.Message, n int) []llm.Message {
	messages := make([]llm.Message, n)
	for i := range messages {
		messages[i] = m
	}
	return messages
}

func TestChatTools(t *testing.T) {
	user := llm.Message{Role: llm.RoleUser, Content: "今日の予定は？"}
	calendar := []string{CapabilityCalendarRead}

	// カレンダーを読めない端末には渡さない
	assert.Nil(t, chatTools(ChatInput{Messages: []llm.Message{user}}))

	// 読める端末で、このターンでまだ使っていなければ渡す
	assert.Equal(t, []llm.Tool{calendarTodayTool}, chatTools(ChatInput{Capabilities: calendar, Messages: []llm.Message{user}}))

	// 最初のひと言 (system だけ) でも渡す
	assert.Equal(t, []llm.Tool{calendarTodayTool}, chatTools(ChatInput{
		Capabilities: calendar,
		Messages:     []llm.Message{{Role: llm.RoleSystem, Content: "電話に出たところ"}},
	}))

	// 道具の結果が来たあとは渡さない (頼み返しは1ターンに1回まで)
	assert.Nil(t, chatTools(ChatInput{Capabilities: calendar, Messages: []llm.Message{
		user,
		{Role: llm.RoleAssistant, ToolCalls: []llm.ToolCall{{ID: "call_1", Name: ToolCalendarToday}}},
		{Role: llm.RoleTool, ToolCallID: "call_1", Content: "[]"},
	}}))

	// 次のユーザーの発言があれば、また使える
	assert.Equal(t, []llm.Tool{calendarTodayTool}, chatTools(ChatInput{Capabilities: calendar, Messages: []llm.Message{
		user,
		{Role: llm.RoleAssistant, ToolCalls: []llm.ToolCall{{ID: "call_1", Name: ToolCalendarToday}}},
		{Role: llm.RoleTool, ToolCallID: "call_1", Content: "[]"},
		{Role: llm.RoleAssistant, Content: "10時から歯医者ですよ。"},
		{Role: llm.RoleUser, Content: "明日は？"},
	}}))
}

func TestTodayEvents(t *testing.T) {
	opening := llm.Message{Role: llm.RoleSystem, Content: "電話に出たところ"}
	events := `[{"title":"歯医者","start":"10:00","end":"11:00","allDay":false}]`
	input := ChatInput{Capabilities: []string{CapabilityCalendarRead}, TodayEvents: events, Messages: []llm.Message{opening}}

	// 今日の予定を渡したら、最初のあいさつで触れるよう伝え、会話の直前に置く
	messages, err := buildChatMessages("", input)
	assert.NoError(t, err)
	last := messages[len(messages)-2]
	assert.Equal(t, llm.RoleSystem, last.Role)
	assert.Contains(t, last.Content, chatTodayEventsInstruction)
	assert.Contains(t, last.Content, "<events>\n"+events+"\n</events>")
	assert.Equal(t, opening, messages[len(messages)-1])

	// 予定はもう分かっているので、道具は渡さない
	assert.Nil(t, chatTools(input))

	// 長すぎる予定は受け付けない
	input.TodayEvents = strings.Repeat("a", chatMaxToolResultLength+1)
	assert.Error(t, validateChatInput(input))
}

func TestNoScheduleOnOpening(t *testing.T) {
	opening := llm.Message{Role: llm.RoleSystem, Content: "電話に出たところ"}
	calendar := []string{CapabilityCalendarRead}
	contains := func(messages []llm.Message) bool {
		for _, m := range messages {
			if m.Content == chatNoScheduleOnOpeningInstruction {
				return true
			}
		}
		return false
	}

	// 電話の最初に予定を渡さなかったら、あいさつで予定の話をしない
	messages, _ := buildChatMessages("", ChatInput{Capabilities: calendar, Messages: []llm.Message{opening}})
	assert.True(t, contains(messages))

	// ユーザーが話したあとは、道具で予定を確かめてよい
	messages, _ = buildChatMessages("", ChatInput{Capabilities: calendar, Messages: []llm.Message{opening, {Role: llm.RoleUser, Content: "今日の予定は？"}}})
	assert.False(t, contains(messages))

	// 予定を渡したときは、予定に触れる
	messages, _ = buildChatMessages("", ChatInput{Capabilities: calendar, TodayEvents: "[]", Messages: []llm.Message{opening}})
	assert.False(t, contains(messages))
}

func TestChatLanguageInstruction(t *testing.T) {
	assert.Contains(t, chatLanguageInstruction("de"), "spoken German")
	assert.Contains(t, chatLanguageInstruction("zh-Hans"), "Simplified Chinese")
	// すべての言語に名前がある
	for _, language := range database.SupportedLanguages {
		assert.NotEmpty(t, database.LanguageNames[language], language)
	}
}

type fakeWeather struct {
	calls int
	err   error
}

func (f *fakeWeather) Today(_ context.Context, region weather.Region) (weather.Forecast, error) {
	f.calls++
	if f.err != nil {
		return weather.Forecast{}, f.err
	}
	return weather.Forecast{Region: region, Condition: "雨", TemperatureMax: 17, TemperatureMin: 11, PrecipitationChance: 0.7, PrecipitationType: "雨"}, nil
}

func TestWeather(t *testing.T) {
	opening := llm.Message{Role: llm.RoleSystem, Content: "電話に出たところ"}
	user := llm.Message{Role: llm.RoleUser, Content: "おはよう"}

	t.Run("知らない地域は受け付けない", func(t *testing.T) {
		assert.NoError(t, validateChatInput(ChatInput{WeatherRegion: "13", Messages: []llm.Message{opening}}))
		assert.Error(t, validateChatInput(ChatInput{WeatherRegion: "99", Messages: []llm.Message{opening}}))
		assert.Error(t, validateChatInput(ChatInput{WeatherRegion: "Tokyo", Messages: []llm.Message{opening}}))
	})

	t.Run("電話の最初のひとことで天気を取り、会話の直前に置く", func(t *testing.T) {
		fake := &fakeWeather{}
		chat := Chat{Weather: fake}
		input := ChatInput{WeatherRegion: "13", Messages: []llm.Message{opening}}
		input.forecast = chat.forecast(context.Background(), input)
		assert.Equal(t, 1, fake.calls)

		messages, err := buildChatMessages("", input)
		assert.NoError(t, err)
		last := messages[len(messages)-2]
		assert.Equal(t, llm.RoleSystem, last.Role)
		assert.Contains(t, last.Content, chatWeatherInstruction)
		assert.Contains(t, last.Content, "<weather>\n地域: 東京都\n今日の天気: 雨\n")
		assert.Equal(t, opening, messages[len(messages)-1])
	})

	t.Run("ユーザーが話したあとは取らない", func(t *testing.T) {
		fake := &fakeWeather{}
		chat := Chat{Weather: fake}
		assert.Equal(t, "", chat.forecast(context.Background(), ChatInput{WeatherRegion: "13", Messages: []llm.Message{opening, user}}))
		assert.Equal(t, 0, fake.calls)
	})

	t.Run("地域が無い・設定が無いときは取らない", func(t *testing.T) {
		fake := &fakeWeather{}
		assert.Equal(t, "", (&Chat{Weather: fake}).forecast(context.Background(), ChatInput{Messages: []llm.Message{opening}}))
		assert.Equal(t, 0, fake.calls)
		assert.Equal(t, "", (&Chat{}).forecast(context.Background(), ChatInput{WeatherRegion: "13", Messages: []llm.Message{opening}}))
	})

	t.Run("取れないときは天気に触れずに続ける", func(t *testing.T) {
		chat := Chat{Weather: &fakeWeather{err: errors.New("timeout")}}
		input := ChatInput{WeatherRegion: "13", Messages: []llm.Message{opening}}
		input.forecast = chat.forecast(context.Background(), input)
		assert.Equal(t, "", input.forecast)
		messages, err := buildChatMessages("", input)
		assert.NoError(t, err)
		for _, m := range messages {
			assert.NotContains(t, m.Content, "<weather>")
		}
	})
}

func TestBlockedChatReply(t *testing.T) {
	assert.Equal(t, chatBlockedReplies["ja"], blockedChatReply(ChatInput{}).Text)
	assert.Equal(t, chatBlockedReplies["en"], blockedChatReply(ChatInput{Language: "en"}).Text)
	assert.Empty(t, blockedChatReply(ChatInput{}).ToolCalls)
}

func TestOpeningTopic(t *testing.T) {
	user := llm.Message{Role: llm.RoleUser, Content: "おはよう"}

	t.Run("最初のひとことでは、選んだ話題のきっかけを渡す", func(t *testing.T) {
		messages, err := buildChatMessages("", ChatInput{openingTopic: "動物"})
		assert.NoError(t, err)
		assert.Equal(t, llm.Message{Role: llm.RoleSystem, Content: chatOpeningTopicInstruction("動物")}, messages[len(messages)-1])
	})

	t.Run("話題を選んでいなければ入れない", func(t *testing.T) {
		messages, err := buildChatMessages("", ChatInput{Messages: []llm.Message{user}})
		assert.NoError(t, err)
		for _, m := range messages {
			assert.NotContains(t, m.Content, "話題を軽くひとこと")
		}
	})

	t.Run("候補に重複がない", func(t *testing.T) {
		seen := map[string]bool{}
		for _, topic := range chatOpeningTopics {
			assert.False(t, seen[topic], topic)
			seen[topic] = true
		}
	})
}

func TestIsCallOpening(t *testing.T) {
	opening := llm.Message{Role: llm.RoleSystem, Content: "電話に出たところ"}
	assert.True(t, isCallOpening(ChatInput{Messages: []llm.Message{opening}}, "電話に出たところ"))
	// ユーザーが話したあとは最初のひとことではない
	assert.False(t, isCallOpening(ChatInput{Messages: []llm.Message{opening, {Role: llm.RoleUser, Content: "おはよう"}}}, "電話に出たところ"))
	// 「今日の予定」などは別の指示なので入れない
	assert.False(t, isCallOpening(ChatInput{Messages: []llm.Message{{Role: llm.RoleSystem, Content: "今日の予定を読んで"}}}, "電話に出たところ"))
	assert.False(t, isCallOpening(ChatInput{Messages: []llm.Message{opening}}, ""))
}

func TestFirstVoiceText(t *testing.T) {
	// 最初の文で切る
	assert.Equal(t, "おはようございます。", firstVoiceText("おはようございます。今日もいい天気ですね。"))
	// 6 文字以上になってから最初の読点で切る
	assert.Equal(t, "今日はちょっと寒いので、", firstVoiceText("今日はちょっと寒いので、上着を持っていきましょう。"))
	// 短いところの読点では切らない
	assert.Equal(t, "あ、おはようございます。", firstVoiceText("あ、おはようございます。"))
	// 表情の印は読み上げない
	assert.Equal(t, "おはよう！", firstVoiceText("[happy]おはよう！元気？"))
	// 文の終わりがなければ全部
	assert.Equal(t, "おはよう", firstVoiceText("おはよう"))
}

type fakeTTSClient struct {
	texts []string
}

func (f *fakeTTSClient) Synthesize(_ context.Context, text string, _ tts.Voice) (tts.Audio, error) {
	f.texts = append(f.texts, text)
	return tts.Audio{WAV: []byte("RIFF"), Seconds: 1}, nil
}

func TestWithFirstVoice(t *testing.T) {
	client := &fakeTTSClient{}
	s := &Chat{TTS: &TextToSpeech{Client: client}}
	user := database.User{UserID: "u"}
	gemini := &database.Chara{CharaID: "com.charalarm.yui", ConversationType: database.ConversationTypeGemini, ConversationPrompt: "あなたは結衣です。"}
	voicevox := &database.Chara{CharaID: "jp.zunko.zundamon", ConversationType: database.ConversationTypeVoicevox, ConversationPrompt: "ずんだもん"}
	reply := ChatReply{Text: "おはようございます。今日も一日がんばりましょう。"}

	got := s.withFirstVoice(context.Background(), ChatInput{Voice: true}, user, gemini, reply)
	assert.Equal(t, &ChatVoice{Text: "おはようございます。", Audio: []byte("RIFF")}, got.FirstVoice)
	assert.Equal(t, reply.Text, got.Text)
	assert.Equal(t, []string{"おはようございます。"}, client.texts)

	// 頼まれていない・端末で合成するキャラ・キャラが分からないときは声を付けない
	assert.Nil(t, s.withFirstVoice(context.Background(), ChatInput{}, user, gemini, reply).FirstVoice)
	assert.Nil(t, s.withFirstVoice(context.Background(), ChatInput{Voice: true}, user, voicevox, reply).FirstVoice)
	assert.Nil(t, s.withFirstVoice(context.Background(), ChatInput{Voice: true}, user, nil, reply).FirstVoice)
	assert.Len(t, client.texts, 1)
}

func TestTTSPremiumOnly(t *testing.T) {
	client := &fakeTTSClient{}
	tts := &TextToSpeech{Client: client, PremiumOnly: true}
	s := &Chat{TTS: tts}
	yui := database.Chara{CharaID: "com.charalarm.yui", ConversationType: database.ConversationTypeGemini, ConversationPrompt: "あなたは結衣です。"}
	reply := ChatReply{Text: "おはようございます。今日も一日がんばりましょう。"}

	_, err := tts.synthesizeForChara(context.Background(), database.User{UserID: "free"}, yui, "おはよう", "", ttsOptions{})
	assert.ErrorIs(t, err, ErrTTSPremiumRequired, "無料の人にはキャラの声を作らない")
	assert.Nil(t, s.withFirstVoice(context.Background(), ChatInput{Voice: true}, database.User{UserID: "free"}, &yui, reply).FirstVoice)
	assert.Empty(t, client.texts)

	got := s.withFirstVoice(context.Background(), ChatInput{Voice: true}, database.User{UserID: "premium", PremiumPlan: true}, &yui, reply)
	assert.NotNil(t, got.FirstVoice, "プレミアムの人には作る")
}
