import Foundation

@MainActor @Observable final class ContactViewState {
    /// サーバで受け付ける本文の長さ
    private static let maxMessageLength = 1000

    private let apiRepository = APIRepository()
    private let keychainRepository = KeychainRepository()

    /// 返事がほしいときだけ書く（なくても送れる）
    var email: String = ""
    var message: String = ""

    private(set) var showingIndicator = false
    var showingAlert = false
    private(set) var didSend = false

    private var trimmedMessage: String {
        message.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// サーバ (Go) は Unicode のコードポイントで数えるので、同じ数え方にする
    var isMessageTooLong: Bool {
        trimmedMessage.unicodeScalars.count > Self.maxMessageLength
    }

    var canSend: Bool {
        !trimmedMessage.isEmpty && !isMessageTooLong && !showingIndicator && !didSend
    }

    func sendMessage() {
        guard canSend else { return }
        guard let userID = keychainRepository.getUserID(), let authToken = keychainRepository.getAuthToken() else {
            showingAlert = true
            return
        }
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        // サーバが運営（Slack）に届ける。送り先のトークンはアプリに持たない
        let request = ContactRequest(
            kind: .contact,
            email: email.trimmingCharacters(in: .whitespacesAndNewlines),
            message: trimmedMessage,
            appVersion: appVersion
        )

        showingIndicator = true
        Task {
            do {
                try await apiRepository.postContact(userID: userID, authToken: authToken, request: request)
                didSend = true
            } catch {
                CharalarmLogger.error("問い合わせを送れませんでした", error: error)
            }
            showingIndicator = false
            showingAlert = true
        }
    }
}
