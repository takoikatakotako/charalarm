import UIKit
import AVKit

class AppDelegateModel {
    private(set) var charaID: String = ""
    private(set) var charaName: String = ""
    private(set) var voiceFileURL: String = ""
    /// サーバが知らせてきた「会話できるキャラか」。知らせが無ければ nil
    private(set) var conversation: Bool?
    /// 鳴ったアラームの電話の設定。nil ならアプリ共通の設定
    private(set) var callSettings: CallSettings?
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

    func setCharaID(charaID: String) {
        self.charaID = charaID
    }

    func setCharaName(charaName: String) {
        self.charaName = charaName
    }

    func setVoiceFileURL(voiceFileURL: String) {
        self.voiceFileURL = voiceFileURL
    }

    func setConversation(_ conversation: Bool?) {
        self.conversation = conversation
    }

    func setCallSettings(_ callSettings: CallSettings?) {
        self.callSettings = callSettings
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

    /// 会話画面で電話に出るか。
    /// サーバの知らせ（true / false）があればそれに従う。サーバで会話を止めたキャラは、端末の古い情報があっても録音ボイスで出る。
    /// 知らせが無いとき（古いサーバなど）だけ、端末に保存したキャラ情報と、録音ボイスが付いていないかで決める
    private var answersWithConversation: Bool {
        // 年齢の確認（13歳以上）に答えていない人は、会話せず録音ボイスで出る
        guard AgeConfirmation.isConfirmed else {
            return false
        }
        if let conversation {
            return conversation
        }
        return ConversationCapability.isCapable(charaID: charaID) || (!charaID.isEmpty && voiceFileURL.isEmpty)
    }

    // VoIP Pushを受信
    func receiveVoipPush() {
        // 会話対応キャラは録音ファイルを再生せず、音声会話画面が音声を扱う
        if answersWithConversation {
            return
        }

        guard let url = URL(string: voiceFileURL) else {
            // エラーだよメッセージを流す
            return
        }

        // 準備中の音を再生

        voicePlaybackTask?.cancel()
        voicePlaybackTask = Task { @MainActor in
            let callUUID = AnsweredCallStore.shared.call?.callUUID
            do {
                let fileData = try await fileRepository.downloadFile(url: url)
                // ダウンロード中に電話が終わっていたら流さない
                try Task.checkCancellation()

                // 準備中の音を停止
                audioPlayer = try AVAudioPlayer(data: fileData)
                audioPlayer.prepareToPlay()
                // アラーム専用のキャラは、この録音ボイスが最初の声。流せなかったときは記録せず、終話で「話す前に終了」になる
                if audioPlayer.play() {
                    CallTimeline.record(.firstVoice, callUUID: callUUID)
                } else {
                    CharalarmLogger.breadcrumb("着信: 録音ボイスを流せなかった")
                }

            } catch {
                // エラーだよメッセージを流す
            }
        }
    }

    /// 電話に出たら、マナーモードでも声が聞こえる音声カテゴリにしておく。
    /// トップのタップのボイスは、マナーモードのとき鳴らないカテゴリ (.ambient) に切り替えることがあり、
    /// それが残ったまま着信すると、着信音やキャラの声が消えてしまう。CallKit が音声を有効にする前に設定する
    func configureAudioSessionForAnsweredCall() {
        let audioSession = AVAudioSession.sharedInstance()
        do {
            if answersWithConversation {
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
        // charaID が未取得(旧ペイロード等)の場合は空のまま = 非会話キャラ扱いで従来の録音再生にフォールバック
        let call = AnsweredCall(
            charaID: charaID,
            charaName: charaName,
            callUUID: callUUID,
            conversation: answersWithConversation,
            callSettings: callSettings,
            fallbackVoiceFileURL: URL(string: voiceFileURL)
        )
        // CallKit の知らせはメインスレッドで届く (CXProvider の delegate の queue が nil)
        MainActor.assumeIsolated {
            AnsweredCallStore.shared.answer(call)
        }
    }

    func endCall() {
        // 録音ボイスをダウンロード中なら取りやめ、流していたら止める (会話画面の音声は、画面を閉じるときに片付く)
        voicePlaybackTask?.cancel()
        voicePlaybackTask = nil
        audioPlayer.stop()
        MainActor.assumeIsolated {
            AnsweredCallStore.shared.end()
        }
    }
}
