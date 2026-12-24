import CallKit
import Foundation

/// 応答した電話
struct AnsweredCall: Equatable {
    let charaID: String
    let charaName: String
    let callUUID: UUID
    /// 会話画面で出るか（でなければ録音ボイスを流す画面）
    let conversation: Bool
    /// 鳴ったアラームの電話の設定。nil ならアプリ共通の設定
    let callSettings: CallSettings?
    /// 録音ボイスの URL。会話キャラでも、うまく話し出せなかったときに代わりに流す。無ければ nil
    var fallbackVoiceFileURL: URL?
}

/// 通話中の電話を、電話が終わるまで持っておく。
/// アプリが動いていない状態で電話に出ると、RootView が知らせを受け取る準備をする前に応答が届くことがある。
/// 知らせを取り逃しても、ここを見れば電話の画面に合わせられる
@MainActor final class AnsweredCallStore {
    static let shared = AnsweredCallStore()

    private(set) var call: AnsweredCall?
    /// CallKit が電話の音声を使えるようにした。これより前に流した音は聞こえない
    private(set) var isAudioActive = false

    func answer(_ call: AnsweredCall) {
        self.call = call
        NotificationCenter.default.post(name: NSNotification.answerCall, object: self)
    }

    func activateAudio() {
        isAudioActive = true
        NotificationCenter.default.post(name: NSNotification.callAudioDidActivate, object: self)
    }

    /// CallKit がもう知らない電話を、アプリの中だけで終わらせる。AppDelegate が音を止めてから end() まで行う
    var endLocally: (@MainActor (UUID) -> Void)?

    /// 「通話を終了」で CallKit に終話を頼んだが、CallKit がその電話をもう知らなかったとき (#133)。
    /// 画面だけが残って押しても閉じなくならないよう、アプリの中で終わらせる
    func endAfterCallKitFailure(callUUID: UUID, error: Error) {
        guard (error as? CXErrorCodeRequestTransactionError)?.code == .unknownCallUUID else { return }
        CharalarmLogger.error("CallKit が知らない電話なので、アプリの中で終わらせる", error: error)
        if let endLocally {
            endLocally(callUUID)
        } else {
            end()
        }
    }

    func end() {
        call = nil
        isAudioActive = false
        NotificationCenter.default.post(name: NSNotification.endCall, object: self)
    }
}
