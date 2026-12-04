import Foundation

/// 会話の返答テキストを生成する。将来 OpenAI/Claude/Gemini などを
/// backend `/chat` 経由で差し替えられるよう抽象化しておく。
protocol TextGenerationRepository {
    /// charaID を渡すと、そのキャラの人格プロンプトをサーバ側で付与する。
    /// language は会話の言語。
    /// キャラが端末の道具（カレンダー）を使うときは、使うあいだのひとことを onFiller で先に渡す。
    /// todayEvents で、今日の予定を先に送るかを決める。
    func generateResponse(
        charaID: String,
        language: ConversationLanguage,
        inputs: [ChatMessage],
        todayEvents: TodayEventsPolicy,
        onFiller: @escaping @MainActor (String) -> Void
    ) async throws -> String

    /// 返事の最初の文の声も一緒にもらう版 (#324)。wantsVoice が false か、対応しない実装なら声は nil
    func generateResponseWithVoice(
        charaID: String,
        language: ConversationLanguage,
        inputs: [ChatMessage],
        todayEvents: TodayEventsPolicy,
        wantsVoice: Bool,
        onFiller: @escaping @MainActor (String) -> Void
    ) async throws -> GeneratedResponse
}

/// 返事と、サーバが一緒に作った最初の文の声
struct GeneratedResponse {
    let text: String
    let firstVoice: ChatFirstVoice?
}

extension TextGenerationRepository {
    func generateResponseWithVoice(
        charaID: String,
        language: ConversationLanguage,
        inputs: [ChatMessage],
        todayEvents: TodayEventsPolicy,
        wantsVoice: Bool,
        onFiller: @escaping @MainActor (String) -> Void
    ) async throws -> GeneratedResponse {
        let text = try await generateResponse(charaID: charaID, language: language, inputs: inputs, todayEvents: todayEvents, onFiller: onFiller)
        return GeneratedResponse(text: text, firstVoice: nil)
    }
}

/// 今日の予定を先に送るか（カレンダーの許可があるときだけ送る）。
enum TodayEventsPolicy {
    /// 送らない
    case none
    /// 電話の最初のひとこと。電話の設定で予定・天気に触れるなら、今日の予定と天気の地域を送る
    case opening(CallSettings)
    /// 必ず送る（トップの「今日の予定」ボタン）
    case always
}
