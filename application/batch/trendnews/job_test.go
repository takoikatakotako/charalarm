package trendnews

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"github.com/takoikatakotako/charalarm/api/service/llm"
)

type fakeSearcher struct {
	results map[string][]Story
	errs    map[string]error
}

func (f *fakeSearcher) Search(_ context.Context, query string, _ int, _ int) ([]Story, error) {
	if err := f.errs[query]; err != nil {
		return nil, err
	}
	return f.results[query], nil
}

type fakeLLM struct {
	answer string
	// answers があれば、呼ばれた順に返す (空の文字なら失敗)
	answers  []string
	err      error
	messages []llm.Message
	calls    int
}

func (f *fakeLLM) Chat(_ context.Context, messages []llm.Message) (string, error) {
	f.messages = messages
	f.calls++
	if len(f.answers) > 0 {
		answer := f.answers[f.calls-1]
		if answer == "" {
			return "", errors.New("timeout")
		}
		return answer, nil
	}
	return f.answer, f.err
}

type fakePublisher struct {
	files map[string][]byte
	order []string
	calls int
}

func (f *fakePublisher) Publish(key, contentType, cacheControl string, data []byte) error {
	f.calls++
	if f.files == nil {
		f.files = map[string][]byte{}
	}
	f.files[key] = data
	f.order = append(f.order, key)
	if contentType != "application/json" || cacheControl != feedCacheControl {
		return errors.New("unexpected headers")
	}
	return nil
}

func story(id, name string) Story {
	return Story{ID: id, Name: name, Hook: name + "のつかみ", Summary: name + "の要約", UpdatedAt: "2026-11-04T09:46:08.000Z"}
}

// answer は Gemini の答え。もとの見出しごとに、日本語版・英語版 (見出し1・Title 1 …) を付ける
func answer(sources ...string) string {
	items := []string{}
	for i, source := range sources {
		n := i + 1
		items = append(items, fmt.Sprintf(`{"source":%q,"genre":"game","call":true,"ja":{"title":"見出し%d","hook":"つかみ%d","summary":"要約%d"},"en":{"title":"Title %d","hook":"Hook %d","summary":"Summary %d"}}`, source, n, n, n, n, n, n))
	}
	return "```json\n{\"items\":[" + strings.Join(items, ",") + "]}\n```"
}

func decodeFeed(t *testing.T, data []byte) Feed {
	t.Helper()
	var feed Feed
	require.NoError(t, json.Unmarshal(data, &feed))
	return feed
}

func TestJobRun(t *testing.T) {
	now := time.Date(2026, 11, 4, 19, 0, 0, 0, time.UTC)

	t.Run("集めて重なりを除き、Gemini が選んだ順に日本語版と英語版を配る", func(t *testing.T) {
		searcher := &fakeSearcher{results: map[string][]Story{
			"ゲーム": {story("1", "人狼バーガー"), story("2", "けがの話")},
			"アニメ": {story("1", "人狼バーガー"), story("3", "Fans Celebrate Amuro Ray's Birthday")},
			"マンガ": {{ID: "4", Name: "要約なし"}},
		}}
		model := &fakeLLM{answer: answer("Fans celebrate  Amuro Ray’s Birthday", "人狼バーガー")}
		publisher := &fakePublisher{}
		job := Job{Searcher: searcher, LLM: model, Publisher: publisher, Now: func() time.Time { return now }}

		require.NoError(t, job.Run(context.Background()))
		assert.Equal(t, []string{FeedKeyEnglish, FeedKeyJapanese}, publisher.order, "日本語は最後に置く")

		ja := decodeFeed(t, publisher.files[FeedKeyJapanese])
		assert.Equal(t, "2026-11-04T19:00:00Z", ja.GeneratedAt)
		require.Len(t, ja.Items, 2)
		assert.Equal(t, FeedItem{ID: "3", Title: "見出し1", Hook: "つかみ1", Summary: "要約1", URL: "https://x.com/i/trending/3", UpdatedAt: "2026-11-04T09:46:08.000Z", Genre: GenreGame, ForCall: true}, ja.Items[0])
		assert.Equal(t, "1", ja.Items[1].ID)

		en := decodeFeed(t, publisher.files[FeedKeyEnglish])
		require.Len(t, en.Items, 2)
		assert.Equal(t, "Title 1", en.Items[0].Title)
		assert.Equal(t, "https://x.com/i/trending/3", en.Items[0].URL)
		assert.Equal(t, ja.GeneratedAt, en.GeneratedAt)

		// Gemini には 3 件 (重なりと要約なしを除く。英語のニュースも渡す) を渡す
		user := model.messages[len(model.messages)-1].Content
		assert.Contains(t, user, "見出し: 人狼バーガー")
		assert.Contains(t, user, "見出し: Fans Celebrate Amuro Ray's Birthday")
		assert.NotContains(t, user, "要約なし")
	})

	t.Run("一部の検索で失敗しても、取れた分で続ける", func(t *testing.T) {
		searcher := &fakeSearcher{
			results: map[string][]Story{"アニメ": {story("3", "薬屋のひとりごと")}},
			errs:    map[string]error{"ゲーム": errors.New("status 503")},
		}
		publisher := &fakePublisher{}
		job := Job{Searcher: searcher, LLM: &fakeLLM{answer: answer("薬屋のひとりごと")}, Publisher: publisher}
		require.NoError(t, job.Run(context.Background()))
		assert.Equal(t, 2, publisher.calls)
	})

	t.Run("5 件ずつ頼み、失敗したらやり直し、それでもだめなら残りで続ける。検索語が偏らないように並べる", func(t *testing.T) {
		stories := []Story{}
		for i := 1; i <= 25; i++ {
			stories = append(stories, story(fmt.Sprint(i), fmt.Sprintf("ニュース%d", i)))
		}
		model := &fakeLLM{answers: []string{"崩れた答え", answer("ニュース1", "ニュース2"), "", "", `{"items":[]}`, `{"items":[]}`, answer("ニュース25")}}
		publisher := &fakePublisher{}
		job := Job{Searcher: &fakeSearcher{results: map[string][]Story{"ゲーム": stories}}, LLM: model, Publisher: publisher}
		require.NoError(t, job.Run(context.Background()))
		assert.Equal(t, 7, model.calls, "失敗したら 1 回だけやり直す")
		ids := []string{}
		for _, item := range decodeFeed(t, publisher.files[FeedKeyJapanese]).Items {
			ids = append(ids, item.ID)
		}
		assert.Equal(t, []string{"1", "25", "2"}, ids)
	})

	t.Run("取れない・選べない・Gemini が失敗・答えが JSON でないなら、前の一覧を残す", func(t *testing.T) {
		one := map[string][]Story{"ゲーム": {story("1", "a")}}
		cases := map[string]Job{
			"取れない":         {Searcher: &fakeSearcher{}, LLM: &fakeLLM{answer: answer("a")}},
			"選べるものがない":     {Searcher: &fakeSearcher{results: one}, LLM: &fakeLLM{answer: `{"items":[]}`}},
			"Gemini が失敗":   {Searcher: &fakeSearcher{results: one}, LLM: &fakeLLM{err: errors.New("timeout")}},
			"答えが JSON でない": {Searcher: &fakeSearcher{results: one}, LLM: &fakeLLM{answer: "1"}},
		}
		for name, job := range cases {
			t.Run(name, func(t *testing.T) {
				publisher := &fakePublisher{}
				job.Publisher = publisher
				assert.Error(t, job.Run(context.Background()))
				assert.Equal(t, 0, publisher.calls)
			})
		}
	})
}

func TestPickStories(t *testing.T) {
	stories := []Story{story("a", "A"), story("b", "B"), story("c", "C")}
	ids := func(s []SelectedStory) []string {
		out := []string{}
		for _, x := range s {
			out = append(out, x.Story.ID)
		}
		return out
	}
	pick := func(answer string) []SelectedStory {
		selected, err := pickStories(stories, answer)
		require.NoError(t, err)
		return selected
	}
	assert.Equal(t, []string{"c", "a"}, ids(pick(answer("C", "A"))))
	assert.Equal(t, []string{"b"}, ids(pick(answer("B", "B", "", "D"))), "重なり・知らない見出しは捨てる")
	assert.Empty(t, pick(`{"items":[{"source":"A","ja":{"title":"見出し","summary":"要約"},"en":{"title":"","summary":""}}]}`), "英語版が欠けていたら捨てる")
	_, err := pickStories(stories, "なし")
	assert.Error(t, err)

	text := `"ja":{"title":"見出し","summary":"要約"},"en":{"title":"Title","summary":"Summary"}`
	selected := pick(`{"items":[{"source":"A","genre":"anime","call":true,` + text + `},{"source":"B","genre":"sports",` + text + `}]}`)
	require.Len(t, selected, 2)
	assert.Equal(t, GenreAnime, selected[0].Genre)
	assert.True(t, selected[0].ForCall)
	assert.Equal(t, GenreOther, selected[1].Genre, "知らないジャンルは other")
	assert.False(t, selected[1].ForCall, "call がなければ電話では触れない")
}

func TestArrange(t *testing.T) {
	item := func(id string, forCall bool) SelectedStory {
		return SelectedStory{Story: Story{ID: id}, ForCall: forCall}
	}
	got := arrange([][]SelectedStory{
		{item("a1", true), item("a2", false), item("a3", true)},
		{item("b1", false), item("b2", true)},
	})
	ids := []string{}
	for _, s := range got {
		ids = append(ids, s.Story.ID)
	}
	assert.Equal(t, []string{"a1", "b2", "a3", "b1", "a2"}, ids, "明るい話題が先")
	assert.Empty(t, arrange(nil))
}

func TestXClientSearch(t *testing.T) {
	var gotQuery, gotAuth string
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		gotQuery = r.URL.RawQuery
		gotAuth = r.Header.Get("Authorization")
		assert.Equal(t, "ja", r.Header.Get("Accept-Language"))
		assert.Equal(t, "/2/news/search", r.URL.Path)
		_, _ = w.Write([]byte(`{"data":[{"id":"1","name":"人狼バーガー","hook":"h","summary":"s","category":"Entertainment","updated_at":"2026-11-04T09:46:08.000Z"}],"meta":{"result_count":1}}`))
	}))
	defer server.Close()

	client := NewXClient("token")
	client.BaseURL = server.URL
	stories, err := client.Search(context.Background(), "ゲーム", 10, 24)
	require.NoError(t, err)
	require.Len(t, stories, 1)
	assert.Equal(t, "人狼バーガー", stories[0].Name)
	assert.Equal(t, "2026-11-04T09:46:08.000Z", stories[0].UpdatedAt)
	assert.Equal(t, "Bearer token", gotAuth)
	assert.Contains(t, gotQuery, "max_age_hours=24")
	assert.Contains(t, gotQuery, "query=%E3%82%B2%E3%83%BC%E3%83%A0")

	server.Close()
	_, err = client.Search(context.Background(), "ゲーム", 10, 24)
	assert.Error(t, err)
}

func TestIsJapanese(t *testing.T) {
	assert.True(t, isJapanese("『薬屋のひとりごと』劇場版"))
	assert.True(t, isJapanese("JO1「ANIMAL」全米デビュー"))
	assert.False(t, isJapanese("Fans Celebrate Amuro Ray's Birthday"))
	assert.False(t, isJapanese(""))
}

func TestXClientSearchStatusError(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusPaymentRequired)
	}))
	defer server.Close()
	client := NewXClient("token")
	client.BaseURL = server.URL
	_, err := client.Search(context.Background(), "ゲーム", 10, 24)
	require.Error(t, err)
	assert.True(t, strings.Contains(err.Error(), "402"))
}
