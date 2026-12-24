import SwiftUI
import CallKit
import UIKit
import AVFoundation

@MainActor @Observable final class CallingViewState {
    let charaID: String?
    let charaName: String?
    let callUUID: UUID?

    init(charaID: String?, charaName: String?, callUUID: UUID?) {
        self.charaID = charaID
        self.charaName = charaName
        self.callUUID = callUUID
    }

    private let controller = CXCallController()

    func endCall() {
        guard let callUUID = callUUID else {
            // 電話が分からなければ、画面を残さずに閉じる (#133)
            CharalarmLogger.error("endCall failed: callUUID is nil", error: nil)
            AnsweredCallStore.shared.end()
            return
        }

        let endCallAction = CXEndCallAction(call: callUUID)
        let transaction = CXTransaction(action: endCallAction)
        controller.request(transaction) { error in
            if let error = error {
                CharalarmLogger.critical("end call error", error: error)
                // CallKit がもう知らない電話なら、アプリの中で終わらせる
                Task { @MainActor in
                    AnsweredCallStore.shared.endAfterCallKitFailure(callUUID: callUUID, error: error)
                }
            }
        }
    }
}
