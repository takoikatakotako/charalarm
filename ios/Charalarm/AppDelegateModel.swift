import UIKit
import AVKit

class AppDelegateModel {
    /// 着信ごとの中身（キャラ・録音ボイス・電話の設定）。CallKit に渡した通話の UUID で分け、
    /// 着信が続けて届いても、先の着信の設定が後の着信で上書きされないようにする。電話が終わったら消す
    private var incomingCalls: [UUID: IncomingCall] = [:]
    private var audioPlayer = AVAudioPlayer()
    /// 録音ボイスのダウンロードと再生。電話が終わったら止める
    private var voicePlaybackTask: Task<Void, Never>?
    private let apiRepository: APIRepository
    private let fileRepository: FileRepository
    private let keychainRepository: KeychainRepository
    private let userDefaultsRepository: UserDefaultsRepository
    var pushToken: String?
    var voipPushToken: String?

    init(apiRepository: APIRepository, keychainRepository: KeychainRepository) {
        self.apiRepository = APIRepository()
        self.fileRepository = FileRepository()
        self.keychainRepository = KeychainRepository()
        self.userDefaultsRepository = UserDefaultsRepository()
    }

    /// VoIP Push で届いた着信の中身を、通話の UUID で覚えておく
    func receiveIncomingCall(_ call: IncomingCall, callUUID: UUID) {
        incomingCalls[callUUID] = call
    }

    func registerDefaults() {
        userDefaultsRepository.registerDefaults()
    }

    // MARK: - Push Notification
    // Pushトークンを登録
    func registerPushToken(token: String) {
        self.pushToken = token
        Variables.shared.setPushToken(token)

        guard let userID = keychainRepository.getUserID(),
              let authToken = keychainRepository.getAuthToken() else {
            return
        }

        Task {
            do {
                let pushTokenRequest = PushTokenRequest(pushToken: token)
                try await apiRepository.postPushTokenAddPushToken(userID: userID, authToken: authToken, pushToken: pushTokenRequest)
            } catch {
                CharalarmLogger.error("Failed to register push token, file: \(#file), line: \(#line)", error: error)
            }
        }
    }

    // VoIPPushトークンを取得できなかった場合
    func failToRregisterPushToken(error: Error) {
        CharalarmLogger.error("Failed to get VoIP token, file: \(#file), line: \(#line)", error: error)
    }

    // MARK: - Voip Push Notification
    // VoIP Pushトークンを登録
    func registerVoipPushToken(token: String) {
        self.voipPushToken = token
        Variables.shared.setVoipPushToken(token)

        guard let userID = keychainRepository.getUserID(),
              let authToken = keychainRepository.getAuthToken() else {
            return
        }

        Task {
            do {
                let pushTokenRequest = PushTokenRequest(pushToken: token)
                try await apiRepository.postPushTokenAddVoIPPushToken(userID: userID, authToken: authToken, pushToken: pushTokenRequest)
            } catch {
                CharalarmLogger.error("Failed to register VoIP push token, file: \(#file), line: \(#line)", error: error)
            }
        }
    }

    /// 電話の音声が有効になった。アラーム専用のキャラなら、出た電話の録音ボイスを流す
    func receiveVoipPush() {
        // 会話対応キャラは録音ファイルを再生せず、音声会話画面が音声を扱う
        let call = MainActor.assumeIsolated { AnsweredCallStore.shared.call }
        guard let call, !call.conversation, let url = call.fallbackVoiceFileURL else {
            return
        }

        voicePlaybackTask?.cancel()
        voicePlaybackTask = Task { @MainActor in
            do {
                let fileData = try await fileRepository.downloadFile(url: url)
                // ダウンロード中に電話が終わっていたら流さない
                try Task.checkCancellation()

                audioPlayer = try AVAudioPlayer(data: fileData)
                audioPlayer.prepareToPlay()
                // アラーム専用のキャラは、この録音ボイスが最初の声。流せなかったときは記録せず、終話で「話す前に終了」になる
                if audioPlayer.play() {
                    CallTimeline.record(.firstVoice, callUUID: call.callUUID)
                } else {
                    CharalarmLogger.breadcrumb("着信: 録音ボイスを流せなかった")
                }
            } catch {
                // 録音ボイスを取れなかった・電話が終わった
            }
        }
    }

    /// 電話に出たら、マナーモードでも声が聞こえる音声カテゴリにしておく。
    /// トップのタップのボイスは、マナーモードのとき鳴らないカテゴリ (.ambient) に切り替えることがあり、
    /// それが残ったまま着信すると、着信音やキャラの声が消えてしまう。CallKit が音声を有効にする前に設定する
    func configureAudioSessionForAnsweredCall(callUUID: UUID) {
        let audioSession = AVAudioSession.sharedInstance()
        do {
            if incomingCalls[callUUID]?.answersWithConversation == true {
                // 会話画面がオーディオエンジンを用意するときと同じ設定にしておく (あとで切り替わらないように)
                try audioSession.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetoothHFP])
            } else {
                try audioSession.setCategory(.playback, mode: .spokenAudio)
            }
        } catch {
            CharalarmLogger.error("電話の音声カテゴリを設定できませんでした", error: error)
        }
    }

    func answerCall(callUUID: UUID) {
        // 中身が届いていない（旧ペイロード等）ときは charaID が空 = 非会話キャラ扱いで従来の録音再生にフォールバック
        let incoming = incomingCalls[callUUID] ?? IncomingCall()
        let call = AnsweredCall(
            charaID: incoming.charaID,
            charaName: incoming.charaName,
            callUUID: callUUID,
            conversation: incoming.answersWithConversation,
            callSettings: incoming.callSettings,
            fallbackVoiceFileURL: URL(string: incoming.voiceFileURL)
        )
        // CallKit の知らせはメインスレッドで届く (CXProvider の delegate の queue が nil)
        MainActor.assumeIsolated {
            AnsweredCallStore.shared.answer(call)
        }
    }

    /// CallKit が着信を断った。電話にならないので、中身を捨てるだけにする
    func discardIncomingCall(callUUID: UUID) {
        incomingCalls[callUUID] = nil
    }

    /// 電話が終わった。出ている電話とは別の着信（出なかった・断った）なら、その着信の中身を消すだけにする
    func endCall(callUUID: UUID) {
        incomingCalls[callUUID] = nil
        let answeredCallUUID = MainActor.assumeIsolated { AnsweredCallStore.shared.call?.callUUID }
        guard answeredCallUUID == nil || answeredCallUUID == callUUID else { return }
        stopCall()
    }

    /// CallKit がリセットされた。すべての電話を終わらせる
    func endAllCalls() {
        incomingCalls = [:]
        stopCall()
    }

    private func stopCall() {
        // 録音ボイスをダウンロード中なら取りやめ、流していたら止める (会話画面の音声は、画面を閉じるときに片付く)
        voicePlaybackTask?.cancel()
        voicePlaybackTask = nil
        audioPlayer.stop()
        MainActor.assumeIsolated {
            AnsweredCallStore.shared.end()
        }
    }
}

/// VoIP Push で届いた着信の中身
struct IncomingCall {
    var charaID = ""
    var charaName = ""
    var voiceFileURL = ""
    /// サーバが知らせてきた「会話できるキャラか」。知らせが無ければ nil
    var conversation: Bool?
    /// 鳴ったアラームの電話の設定。nil ならアプリ共通の設定
    var callSettings: CallSettings?

    /// 会話画面で電話に出るか。
    /// サーバの知らせ（true / false）があればそれに従う。サーバで会話を止めたキャラは、端末の古い情報があっても録音ボイスで出る。
    /// 知らせが無いとき（古いサーバなど）だけ、端末に保存したキャラ情報と、録音ボイスが付いていないかで決める
    var answersWithConversation: Bool {
        // 年齢の確認（13歳以上）に答えていない人は、会話せず録音ボイスで出る
        guard AgeConfirmation.isConfirmed else {
            return false
        }
        if let conversation {
            return conversation
        }
        return ConversationCapability.isCapable(charaID: charaID) || (!charaID.isEmpty && voiceFileURL.isEmpty)
    }
}
