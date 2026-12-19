import Foundation

/// backend `/tts` のリクエストボディ。声はサーバのキャラ設定で決める。
struct TextToSpeechRequest: Encodable {
    let charaID: String
    let text: String
    /// text を含む返事の全文と、その署名（/chat が返したもの）。あれば、キャラの複製した声で読む
    var reply: String?
    var voiceToken: String?
}
