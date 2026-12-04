import Foundation

extension ConversationViewState {
    /// ユーザーの話を聞いて会話するか。「今日の予定」は読み上げるだけで、マイクも使わない
    var listensToUser: Bool {
        if case .todaySchedule = topic { return false }
        return true
    }

    /// 画面を閉じたか、停止ボタンでこの流れを止めた
    var isFinished: Bool {
        shouldDismiss || Task.isCancelled
    }

    /// ユーザーが話した回数
    var userTurnCount: Int {
        chatMessages.filter { $0.role == ChatMessage.Role.user.rawValue }.count
    }
}
