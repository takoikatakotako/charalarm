import Foundation

/// キャラの返事の報告（#378）。ユーザーが見た返事の文・キャラ・理由を `/contact` で運営に送る。
/// 送るのはこの返事だけで、ほかの会話は送らない。
@MainActor @Observable final class ReplyReportViewState {
    enum Reason: String, CaseIterable, Identifiable {
        case inappropriate
        case harmful
        case incorrect
        case other

        var id: String { rawValue }

        var label: String {
            switch self {
            case .inappropriate: String(localized: "report-reply-reason-inappropriate")
            case .harmful: String(localized: "report-reply-reason-harmful")
            case .incorrect: String(localized: "report-reply-reason-incorrect")
            case .other: String(localized: "report-reply-reason-other")
            }
        }
    }

    enum SendState: Equatable {
        case editing
        case sending
        case sent
        case failed
    }

    /// サーバ (`/contact`) の本文の上限
    static let maxCommentLength = 1000

    let target: ReplyReportTarget
    var reason: Reason = .inappropriate
    var comment = "" {
        didSet {
            if comment.count > Self.maxCommentLength {
                comment = String(comment.prefix(Self.maxCommentLength))
            }
        }
    }
    var sendState: SendState = .editing

    private let apiRepository = APIRepository()
    private let keychainRepository = KeychainRepository()

    init(target: ReplyReportTarget) {
        self.target = target
    }

    func send() {
        guard sendState != .sending else { return }
        guard let userID = keychainRepository.getUserID(), let authToken = keychainRepository.getAuthToken() else {
            sendState = .failed
            return
        }
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let request = ContactRequest(
            kind: .report,
            email: "",
            message: comment.trimmingCharacters(in: .whitespacesAndNewlines),
            charaID: target.charaID,
            reason: reason.rawValue,
            reply: target.reply,
            appVersion: appVersion
        )
        sendState = .sending
        Task {
            do {
                try await apiRepository.postContact(userID: userID, authToken: authToken, request: request)
                sendState = .sent
                CharalarmLogger.breadcrumb("返事の報告: 送った reason=\(reason.rawValue)")
            } catch {
                sendState = .failed
                CharalarmLogger.error("返事の報告を送れませんでした", error: error)
            }
        }
    }
}
