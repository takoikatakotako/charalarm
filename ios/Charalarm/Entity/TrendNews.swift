import Foundation

/// 話題のニュース（ゲーム・アニメ・マンガなど）。キャラが見出しを紹介する。
/// batch が X のニュースから、事件や性的な話題などを除いて配る。アプリのお知らせ（News）とは別。
struct TrendNews: Identifiable, Equatable, Decodable {
    let id: String
    let title: String
    /// 1〜2 文の短い紹介。キャラが読み上げるときに使う
    var hook: String = ""
    /// 長めの要約。一覧で見せる
    let summary: String
    /// X のニュースのページ（もとの投稿を辿れる）。古い一覧には無い
    var url: URL?
    /// ジャンル（game / anime / other）。古い一覧には無い
    var genre: String?
    /// 朝の電話でキャラが触れてよい明るい話題か。古い一覧には無い（明るい話題だけを配っていた）
    var forCall: Bool?

    /// キャラに渡す紹介文。短い紹介がなければ要約
    var introduction: String {
        hook.isEmpty ? summary : hook
    }
}

/// 話題のニュースのジャンル（一覧の絞り込み）
enum TrendNewsGenre: String, CaseIterable, Identifiable {
    case game
    case anime
    case other

    var id: Self { self }

    var displayName: String {
        switch self {
        case .game: return String(localized: "trend-news-genre-game")
        case .anime: return String(localized: "trend-news-genre-anime")
        case .other: return String(localized: "trend-news-genre-other")
        }
    }

    /// ニュースがあるジャンルだけを、決まった順に返す
    static func available(in news: [TrendNews]) -> [TrendNewsGenre] {
        allCases.filter { genre in news.contains { $0.genre == genre.rawValue } }
    }
}
