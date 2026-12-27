import AVFoundation
import Speech
import SwiftUI

/// 選んだキャラの録音ボイスで電話を体験する。返事は音声認識で聞き取り、決まった返事を出す。
@MainActor @Observable final class TutorialCallViewState {
    enum Phase {
        case incoming, speaking, askingPermission, listening, finished
    }

    enum Subtitle {
        case spoken(String)
        case guidance(String)
    }

    private enum Line {
        case greeting, heard, notHeard

        var assetName: String {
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

    let character: TutorialCharacter
    let listener = TutorialSpeechListener()
    private(set) var phase: Phase = .incoming
    private(set) var subtitle: Subtitle?
    private(set) var mouthTrack: VRMMouthTrack?
    private(set) var userText = ""

    private var incomingAudioPlayer: AVAudioPlayer?
    private var voiceAudioPlayer: AVAudioPlayer?
    private var callTask: Task<Void, Never>?
    private var permissionContinuation: CheckedContinuation<Bool, Never>?
    private let isJapanese = Bundle.main.preferredLocalizations.first?.hasPrefix("ja") ?? false

    init(character: TutorialCharacter) {
        self.character = character
    }

    /// 結衣以外のサーバの声のキャラで、無料のとき、いつもの電話の声が変わることを電話の最後に伝える（結衣は自分の声で伝える）
    var showsVoiceNote: Bool {
        guard phase == .finished, character.id != TutorialCharacter.yuiID, character.supportsConversation,
              character.chara?.conversation?.voiceProvider == .gemini else { return false }
        return !UserDefaultsRepository().getEnablePremiumPlan()
    }

    private var language: ConversationLanguage {
        if character.id == TutorialCharacter.yuiID {
            return isJapanese ? .japanese : .english
        }
        let preferred = ConversationLanguage.deviceDefault
        return character.chara?.conversation?.language(preferred: preferred) ?? preferred
    }

    func onAppear() {
        guard phase == .incoming else { return }
        Self.usePlaybackSession()
        incomingAudioPlayer = Ringtone.makePlayer()
        incomingAudioPlayer?.volume = 0.3
        incomingAudioPlayer?.play()
        incomingAudioPlayer?.setVolume(1.0, fadeDuration: 0.5)
    }

    func answerButtonTapped() {
        guard phase == .incoming else { return }
        incomingAudioPlayer?.setVolume(0, fadeDuration: 0.4)
        phase = .speaking
        callTask = Task { [weak self] in
            await self?.runCall()
        }
    }

    func permissionChoiceMade(allow: Bool) {
        permissionContinuation?.resume(returning: allow)
        permissionContinuation = nil
    }

    func onDisappear() {
        callTask?.cancel()
        callTask = nil
        listener.stop()
        permissionChoiceMade(allow: false)
        incomingAudioPlayer?.stop()
        voiceAudioPlayer?.stop()
        mouthTrack = nil
    }

    private func runCall() async {
        try? await Task.sleep(for: .milliseconds(400))
        incomingAudioPlayer?.stop()
        guard !Task.isCancelled else { return }

        await playGreeting()
        guard !Task.isCancelled else { return }
        guard character.supportsConversation else {
            phase = .finished
            return
        }

        let allowed: Bool
        if TutorialSpeechListener.hasPermissions {
            allowed = true
        } else {
            phase = .askingPermission
            let wantsToTry = await withCheckedContinuation { continuation in
                permissionContinuation = continuation
            }
            guard !Task.isCancelled else { return }
            allowed = wantsToTry ? await TutorialSpeechListener.requestPermissions() : false
        }
        guard !Task.isCancelled, !Self.isAlarmCallAnswered else { return }

        if allowed {
            phase = .listening
            userText = await listener.listen(locale: language.locale)
            Self.usePlaybackSession()
        }
        guard !Task.isCancelled else { return }

        if character.id == TutorialCharacter.yuiID {
            phase = .speaking
            await playBundled(userText.isEmpty ? .notHeard : .heard)
        } else {
            let message = userText.isEmpty ? String(localized: "tutorial-call-reply-later") : String(localized: "tutorial-call-reply-heard")
            subtitle = .guidance(message)
        }
        guard !Task.isCancelled else { return }
        phase = .finished
    }

    private func playGreeting() async {
        if character.id == TutorialCharacter.yuiID {
            await playBundled(.greeting)
            return
        }
        guard let chara = character.chara else { return }
        let lines = TapLineSelector.lines(chara.tapLines, in: language)
        let calendar = Calendar.current
        let morning = calendar.date(bySettingHour: 7, minute: 0, second: 0, of: Date()).flatMap { date in
            lines.first { line in
                !line.isAnytime && line.when.dates.isEmpty && line.when.weekdays.isEmpty && line.when.matches(date, calendar: calendar)
            }
        }
        do {
            if character.supportsConversation, let line = morning ?? lines.first(where: \.isAnytime) {
                subtitle = .spoken(line.text)
                let data = try await TapLineRepository().voice(charaID: chara.charaID, line: line)
                await playAudio(data)
            } else if let call = chara.calls.first {
                subtitle = .spoken(call.message)
                let data = try await FileRepository().downloadFile(url: call.voiceFileURL)
                await playAudio(data)
            } else {
                subtitle = .guidance(String(localized: "tutorial-call-no-recording"))
            }
        } catch {
            guard !Task.isCancelled else { return }
            CharalarmLogger.error("お試し電話の録音ボイスを取得できませんでした", error: error)
        }
    }

    private func playBundled(_ line: Line) async {
        subtitle = .spoken(line.subtitle)
        let asset = "\(line.assetName)-\(isJapanese ? "ja" : "en")"
        if let data = NSDataAsset(name: asset)?.data {
            await playAudio(data)
        }
    }

    /// 再生用の音の設定にする。聞き取りの設定（playAndRecord・measurement）のまま鳴らすと、声がとても小さくなるので、
    /// 聞き終わったら必ず戻す。
    /// アラームの電話に出ていたら、CallKit に合わせた電話用の設定を上書きしない（マイクが使えなくなるため）
    private static func usePlaybackSession() {
        guard !isAlarmCallAnswered else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            CharalarmLogger.error("お試し電話の音の設定を再生用にできませんでした", error: error)
        }
    }

    /// 本物のアラームの電話に出ているか。画面が切り替わって片付くまでのあいだも、お試し電話から音に触らないために見る
    private static var isAlarmCallAnswered: Bool {
        AnsweredCallStore.shared.call != nil
    }

    private func playAudio(_ data: Data) async {
        guard !Task.isCancelled, !Self.isAlarmCallAnswered, let player = try? AVAudioPlayer(data: data) else { return }
        Self.usePlaybackSession()
        voiceAudioPlayer = player
        mouthTrack = VRMMouthTrack(audioData: data)
        player.play()
        try? await Task.sleep(for: .seconds(player.duration + 0.2))
        mouthTrack = nil
    }
}

extension TutorialSpeechListener {
    static var hasPermissions: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized
            && AVAudioApplication.shared.recordPermission == .granted
    }
}
