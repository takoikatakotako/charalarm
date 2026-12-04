import Foundation

extension ConversationViewState {
    /// 報告できるキャラの返事（いちばん新しい返事。表情の印は除いた文）。まだ話していなければ nil
    var reportTarget: ReplyReportTarget? {
        guard let reply = chatMessages.last(where: { $0.role == ChatMessage.Role.assistant.rawValue })?.content,
              !reply.isEmpty else {
            return nil
        }
        return ReplyReportTarget(charaID: charaID, charaName: charaName, reply: reply)
    }
}
