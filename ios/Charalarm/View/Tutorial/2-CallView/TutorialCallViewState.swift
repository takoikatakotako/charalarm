import SwiftUI
import AVFoundation
import Speech

/// チュートリアルの電話。結衣さんから電話がかかってきて、決まったセリフで短く話す（サーバは使わない）。
/// マイクと音声認識の許可はここで取る。朝のアラームの電話の最中に許可のダイアログを出さないため。
@MainActor @Observable final class TutorialCallViewState {
    enum Phase: Equatable {
        /// 着信中
        case incoming
        /// 結衣さんが話している
        case speaking
        /// マイクを使うか聞いている
        case askingPermission
        /// 返事を聞いている
        case listening
        /// 話し終わった
        case finished
    }

    /// セリフ（音声と字幕）
    enum Line {
        case greeting
        case heard
        case notHeard

        var assetBaseName: String {
            switch self {
            case .greeting: "tutorial-yui-greeting"
            case .heard: "tutorial-yui-heard"
            case .notHeard: "tutorial-yui-not-heard"
            }
        }

        var subtitle: String {
            switch self {
            case .greeting: String(localized: "tutorial-yui-greeting")
            case .heard: String(localized: "tutorial-yui-heard")
            case .notHeard: String(localized: "tutorial-yui-not-heard")
            }
        }
    }

    static let charaID = "com.charalarm.yui"
    static let modelFileURL = URL(string: "\(Variables.resourceEndpoint)/\(charaID)/yui.vrm")

    private(set) var phase: Phase = .incoming
    private(set) var subtitle = ""
    private(set) var mouthTrack: VRMMouthTrack?
    /// ユーザーが話したこと。字幕に出す
    private(set) var userText = ""
    let listener = TutorialSpeechListener()

    private var incomingAudioPlayer: AVAudioPlayer?
    private var voiceAudioPlayer: AVAudioPlayer?
    private var callTask: Task<Void, Never>?
    private var permissionContinuation: CheckedContinuation<Bool, Never>?

    /// 端末の言語が日本語なら日本語、それ以外は英語で話す
    private let isJapanese = Bundle.main.preferredLocalizations.first?.hasPrefix("ja") ?? false

    func onAppear() {
        guard phase == .incoming else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        if let sound = NSDataAsset(name: "ringtone") {
            incomingAudioPlayer = try? AVAudioPlayer(data: sound.data)
            incomingAudioPlayer?.numberOfLoops = -1
            incomingAudioPlayer?.volume = 0.3
            incomingAudioPlayer?.play()
            incomingAudioPlayer?.setVolume(1.0, fadeDuration: 0.5)
        }
    }

    func answerButtonTapped() {
        guard phase == .incoming else { return }
        incomingAudioPlayer?.setVolume(0, fadeDuration: 1)
        withAnimation {
            phase = .speaking
        }
        callTask = Task { [weak self] in
            await self?.runCall()
        }
    }

    /// マイクの説明で「使う」「あとで」を選んだ
    func permissionChoiceMade(allow: Bool) {
        permissionContinuation?.resume(returning: allow)
        permissionContinuation = nil
    }

    func onDisappear() {
        callTask?.cancel()
        callTask = nil
        listener.stop()
        permissionChoiceMade(allow: false)
        incomingAudioPlayer?.setVolume(0.0, fadeDuration: 0.5)
        voiceAudioPlayer?.setVolume(0.0, fadeDuration: 0.5)
        mouthTrack = nil
    }

    private func runCall() async {
        try? await Task.sleep(for: .seconds(1))
        incomingAudioPlayer?.stop()
        guard !Task.isCancelled else { return }

        await play(.greeting)
        guard !Task.isCancelled else { return }

        // 許可の説明。許可済みなら聞かずに進む
        let allowed: Bool
        if TutorialSpeechListener.hasPermissions {
            allowed = true
        } else {
            withAnimation { phase = .askingPermission }
            let wantsToTry = await withCheckedContinuation { continuation in
                permissionContinuation = continuation
            }
            allowed = wantsToTry ? await TutorialSpeechListener.requestPermissions() : false
        }
        guard !Task.isCancelled else { return }

        var heard = ""
        if allowed {
            withAnimation { phase = .listening }
            let locale = Locale(identifier: isJapanese ? "ja-JP" : "en-US")
            heard = await listener.listen(locale: locale)
            userText = heard
        }
        guard !Task.isCancelled else { return }

        withAnimation { phase = .speaking }
        await play(heard.isEmpty ? .notHeard : .heard)
        guard !Task.isCancelled else { return }

        withAnimation { phase = .finished }
    }

    /// セリフを流し、口を動かす。流し終わるまで待つ
    private func play(_ line: Line) async {
        let name = "\(line.assetBaseName)-\(isJapanese ? "ja" : "en")"
        subtitle = line.subtitle
        guard let asset = NSDataAsset(name: name),
              let player = try? AVAudioPlayer(data: asset.data) else {
            CharalarmLogger.error("チュートリアルの音声が見つかりません: \(name)", error: ConversationError.ringtoneNotFound)
            return
        }
        // 聞き取りのあとでも鳴るように、スピーカーから流す
        let audioSession = AVAudioSession.sharedInstance()
        if audioSession.category != .playAndRecord {
            try? audioSession.setCategory(.playback)
        }
        try? audioSession.setActive(true)

        voiceAudioPlayer = player
        mouthTrack = VRMMouthTrack(audioData: asset.data)
        player.play()
        try? await Task.sleep(for: .seconds(player.duration + 0.3))
        mouthTrack = nil
    }
}

extension TutorialSpeechListener {
    /// マイクと音声認識のどちらも許可済みか
    static var hasPermissions: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized
            && AVAudioApplication.shared.recordPermission == .granted
    }
}
