import Foundation

/// backend `/chat` のレスポンス。
/// type が toolCall なら、message は道具を使うあいだのひとことで、calls を端末で実行して呼び直す。
struct ChatResponse: Response {
    let type: String?
    let message: String
    let calls: [ChatToolCall]?
    /// 頼んだときの、返事の最初の文とその声（WAV）。作れなかったら無い
    let firstVoice: ChatFirstVoice?
    /// 返事の声の署名。キャラが複製した声で話すときだけ。/tts に返事と一緒に送る
    let voiceToken: String?
}

/// 返事の最初の文と、その声。残りの文だけを /tts で声にする
struct ChatFirstVoice: Decodable {
    let text: String
    /// WAV（JSON では base64）
    let audio: Data
}
