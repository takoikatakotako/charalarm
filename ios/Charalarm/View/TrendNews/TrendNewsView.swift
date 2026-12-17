import SwiftUI

/// 話題のニュースの一覧。ニュースを押すと、キャラがそのニュースを紹介する。
/// お知らせと同じ画面（NewsHubView）のタブに入れる。
struct TrendNewsList: View {
    let repository: TrendNewsRepository
    /// 押したニュースを渡す（キャラが紹介する）
    let onRead: ([TrendNews]) -> Void

    @State private var newsList: [TrendNews] = []
    @State private var failed = false
    @State private var loaded = false
    /// 絞り込んでいるジャンル（nil ならすべて）
    @State private var genre: TrendNewsGenre?

    /// まとめて読んでもらう件数。会話の 1 メッセージの上限（500 文字）があり、長いと 4 件ほどで切れる
    private static let readAllCount = 5

    private var shownNews: [TrendNews] {
        guard let genre else { return newsList }
        return newsList.filter { $0.genre == genre.rawValue }
    }

    var body: some View {
        List {
            Text(String(localized: repository.isSample ? "trend-news-sample-notice" : "trend-news-source-notice"))
                .font(.footnote)
                .foregroundStyle(.secondary)
            let genres = TrendNewsGenre.available(in: newsList)
            if genres.count > 1 {
                genreButtons(genres)
            }
            if !shownNews.isEmpty {
                Button {
                    onRead(Array(shownNews.prefix(Self.readAllCount)))
                } label: {
                    Label(String(localized: "trend-news-read-all"), systemImage: "play.circle.fill")
                        .font(.headline)
                }
            }
            ForEach(shownNews) { news in
                VStack(alignment: .leading, spacing: 6) {
                    Button {
                        onRead([news])
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(news.title)
                                    .font(.headline)
                                Text(news.summary)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "play.circle")
                                .font(.title2)
                                .foregroundStyle(Color.brand)
                                .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(String(localized: "trend-news-read"))
                    // もとの投稿を辿れるよう、X のニュースのページを開く
                    if let url = news.url {
                        Link(destination: url) {
                            Label(String(localized: "trend-news-open-source"), systemImage: "arrow.up.right.square")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                    }
                }
                .padding(.vertical, 4)
            }
            if failed {
                Text(String(localized: "trend-news-failed"))
                    .foregroundStyle(.secondary)
            } else if loaded && newsList.isEmpty {
                Text(String(localized: "trend-news-empty"))
                    .foregroundStyle(.secondary)
            }
        }
        .task {
            do {
                newsList = try await repository.fetchTrendNews()
                loaded = true
            } catch {
                CharalarmLogger.error("話題のニュースを取れませんでした", error: error)
                failed = true
            }
        }
    }

    private func genreButtons(_ genres: [TrendNewsGenre]) -> some View {
        HStack(spacing: 8) {
            genreButton(nil, title: String(localized: "trend-news-genre-all"))
            ForEach(genres) { genre in
                genreButton(genre, title: genre.displayName)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func genreButton(_ genre: TrendNewsGenre?, title: String) -> some View {
        let isSelected = self.genre == genre
        return Button {
            self.genre = genre
        } label: {
            Text(title)
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 10)
                .frame(minHeight: 36)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(isSelected ? Color.brand : Color(.tertiarySystemFill), in: Capsule())
        }
        .buttonStyle(.borderless)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    TrendNewsList(repository: DummyTrendNewsRepository()) { _ in }
}
