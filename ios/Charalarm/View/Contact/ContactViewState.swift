import Foundation
import SwiftUI

@MainActor @Observable final class ContactViewState {
    private let apiRepository = APIRepository()
    private let keychainRepository = KeychainRepository()

    var id: String = ""
    var email: String = ""
    var message: String = ""

    var showingIndicator: Bool = false
    var showingAlert: Bool = false
    var alertEntity: AlertEntity?

    func onAppear() {
        Task { @MainActor in
            id = keychainRepository.getUserID() ?? ""
        }
    }

    func sendMessage() {
        guard 10 < message.count else {
            alertEntity = AlertEntity(title: "エラー", message: "10文字以上入力してください", actionText: "とじる")
            showingAlert = true
            return
        }

        guard let userID = keychainRepository.getUserID(), let authToken = keychainRepository.getAuthToken() else {
            alertEntity = AlertEntity(title: "エラー", message: "送信に失敗しました。時間を空けて再度お試しください。", actionText: "とじる")
            showingAlert = true
            return
        }
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        // サーバが運営（Slack）に届ける。送り先のトークンはアプリに持たない
        let request = ContactRequest(kind: .contact, email: email, message: message, appVersion: appVersion)

        Task { @MainActor in
            showingIndicator = true
            do {
                try await apiRepository.postContact(userID: userID, authToken: authToken, request: request)
                alertEntity = AlertEntity(title: "", message: "送信が完了しました。", actionText: "とじる")
                showingAlert = true
            } catch {
                alertEntity = AlertEntity(title: "エラー", message: "送信に失敗しました。時間を空けて再度お試しください。", actionText: "とじる")
                showingAlert = true
            }
            showingIndicator = false
        }
    }
}
