import Foundation

/// キャラと会話する言語。設定画面で選び、キャラが話せればその言語で会話する。
/// rawValue はサーバと同じ BCP 47 の言語コード。
enum ConversationLanguage: String, CaseIterable, Identifiable {
    case japanese = "ja"
    case english = "en"

    var id: String { rawValue }

    /// 音声認識に使うロケール
    var locale: Locale {
        switch self {
        case .japanese: return Locale(identifier: "ja-JP")
        case .english: return Locale(identifier: "en-US")
        }
    }

    /// 設定画面に出す名前（言語ごとの自分の名前で出す）
    var displayName: String {
        switch self {
        case .japanese: return "日本語"
        case .english: return "English"
        }
    }

    /// 端末の言語。日本語以外なら英語
    static var deviceDefault: ConversationLanguage {
        guard let preferred = Locale.preferredLanguages.first else {
            return .japanese
        }
        return from(languageIdentifier: preferred)
    }

    /// 端末の言語の指定（例: "ja-JP", "zh-Hant-TW"）から選ぶ。日本語以外は英語
    static func from(languageIdentifier identifier: String) -> ConversationLanguage {
        Locale.Language(identifier: identifier).languageCode?.identifier == "ja" ? .japanese : .english
    }
}
