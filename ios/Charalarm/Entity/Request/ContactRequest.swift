import Foundation

/// `/contact` のリクエスト。問い合わせと、会話の不適切な返事の報告（#378）。
/// 運営への送り先（Slack）はサーバだけが持つ
struct ContactRequest: Encodable {
    enum Kind: String, Encodable {
        case contact
        case report
    }

    let kind: Kind
    let email: String
    let message: String
    /// 報告のときだけ
    var charaID: String?
    /// 報告のときだけ（例: inappropriate）
    var reason: String?
    /// 報告のときだけ。ユーザーが見て送るキャラの返事の文
    var reply: String?
    let appVersion: String
}
