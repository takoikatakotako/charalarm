import Foundation

/// backend `/chat` のリクエストボディ。charaID と会話履歴を送る。
/// キャラの人格はサーバ側で付与する。
struct ChatRequest: Encodable {
    let charaID: String
    /// 会話の言語（"ja" / "en"）。キャラが話せなければサーバがキャラの言語にする。
    let language: String
    /// 端末で使える道具（例: calendar.read）。許可がないものは入れない
    let capabilities: [String]
    /// 今日の予定（JSON）。電話の最初のひとことで、設定でオンにしているときだけ送る
    let todayEvents: String?
    /// 天気を伝える地域（都道府県コード）。電話の最初のひとことで、設定で地域を選んでいるときだけ送る
    let weatherRegion: String?
    let messages: [ChatMessage]
    let context: ChatContext
    /// 返事の最初の文の声も一緒にほしいか（サーバで声を作るキャラだけ）。/tts の往復が 1 回減る (#324)
    var voice = false
    /// 返事に声の署名（voiceToken）を付けてほしいか。/tts に送り返すと、キャラの複製した声で読んでもらえる
    var signedVoice = true
}

/// 端末のその場の情報。サーバが「今日は何曜日の何時か」をキャラに伝えるのに使う。
struct ChatContext: Encodable {
    /// 端末の現在時刻（RFC 3339）。
    let now: String
    let timeZone: String

    static func current(date: Date = Date(), timeZone: TimeZone = .current) -> ChatContext {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = timeZone
        return ChatContext(now: formatter.string(from: date), timeZone: timeZone.identifier)
    }
}
