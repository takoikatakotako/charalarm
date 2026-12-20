import Foundation

/// 話題のニュースを取る。
protocol TrendNewsRepository {
    /// ダミー（サンプル）のニュースなら true。画面に「サンプル」と出す
    var isSample: Bool { get }
    func fetchTrendNews() async throws -> [TrendNews]
}

enum TrendNewsError: Error {
    /// 配っている一覧を取れなかった
    case unavailable
}

/// batch が 1 日に数回作って CloudFront で配るニュース（resource の trend-news/ja.json と en.json）。
/// X のニュースから、事件や性的な話題などを Gemini で除き、ジャンルと日本語版・英語版を付けてある。
/// 一覧は画面の言語、電話は会話の言語に合わせ、日本語なら日本語版、それ以外は英語版を読む（キャラが会話の言語で紹介し直す）。古くなったものは使わない。本番は 1 日 1 回の更新に CloudFront のキャッシュ時間を見込み、25 時間で失効する
struct ResourceTrendNewsRepository: TrendNewsRepository {
    let isSample = false
    /// 日本語版を読むか（false なら英語版）
    let isJapanese: Bool

    /// 画面に出す一覧。画面の言語に合わせる
    static var forDisplay: Self {
        Self(isJapanese: Bundle.main.preferredLocalizations.first?.hasPrefix("ja") ?? false)
    }

    /// 電話でキャラが触れるニュース。会話の言語に合わせる
    static var forCall: Self {
        Self(isJapanese: UserDefaultsRepository().getConversationLanguage() == .japanese)
    }

    /// これより古い一覧は使わない（batch が止まっていても、古いニュースを読み上げない）
    static var maxAge: TimeInterval { Variables.trendNewsMaxAgeHours * 60 * 60 }

    private struct Feed: Decodable {
        let generatedAt: Date
        let items: [TrendNews]
    }

    func fetchTrendNews() async throws -> [TrendNews] {
        let file = isJapanese ? "ja" : "en"
        guard let url = URL(string: Variables.resourceEndpoint + "/trend-news/\(file).json") else {
            throw TrendNewsError.unavailable
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 5
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw TrendNewsError.unavailable
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let feed = try decoder.decode(Feed.self, from: data)
        guard Date().timeIntervalSince(feed.generatedAt) < Self.maxAge else {
            return []
        }
        return feed.items
    }
}

/// 画面と会話の流れを試すためのダミーのニュース（プレビュー用）。
struct DummyTrendNewsRepository: TrendNewsRepository {
    let isSample = true

    func fetchTrendNews() async throws -> [TrendNews] {
        [
            TrendNews(
                id: "sample-zelda",
                title: "『ゼルダの伝説』シリーズの新作が発売予定",
                summary: "任天堂から『ゼルダの伝説』シリーズの新作が近く発売される予定です。（サンプルのニュースです）",
                genre: "game"
            ),
            TrendNews(
                id: "sample-mario",
                title: "マリオの新作アクションゲームが登場予定",
                summary: "任天堂からマリオの新しいアクションゲームが発売される予定です。（サンプルのニュースです）"
            ),
            TrendNews(
                id: "sample-direct",
                title: "ニンテンドーダイレクトで新作がまとめて紹介",
                summary: "ニンテンドーダイレクトで、これから発売されるゲームがまとめて紹介されました。（サンプルのニュースです）"
            )
        ]
    }
}
