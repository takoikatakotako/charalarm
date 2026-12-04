import Foundation

/// 報告するキャラの返事（#378）
struct ReplyReportTarget: Identifiable {
    /// サーバ (`/contact`) の返事の文の上限
    static let maxReplyLength = 600

    let id = UUID()
    let charaID: String
    let charaName: String
    /// 運営に送る返事の文。サーバの上限に合わせて後ろを切る
    let reply: String

    init(charaID: String, charaName: String, reply: String) {
        self.charaID = charaID
        self.charaName = charaName
        self.reply = String(reply.prefix(Self.maxReplyLength))
    }
}
