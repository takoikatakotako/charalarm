import AVFoundation
import UIKit

/// 声の聞きくらべで、見本の声を流す。どちらも同じ文を話す（お試し電話の結衣のあいさつ）
@MainActor @Observable final class VoiceComparisonPlayer {
    enum Voice: String {
        /// 無料の声。電話と同じく、端末で作る
        case everyday
        /// 結衣の声の録音
        case character
    }

    /// 流している（用意している）声
    private(set) var active: Voice?
    private(set) var isPreparing = false

    private var audioPlayer: AVAudioPlayer?
    private var task: Task<Void, Never>?
    private var textToSpeechRepository: TextToSpeechRepository?
    /// 作った無料の声。もう一度押したときに作り直さない
    private var everydayVoice: Data?
    /// 見本の言語。電話で話す言語に合わせる。録音は日本語と英語だけなので、ほかの言語では英語にする
    private let language: ConversationLanguage
    /// 電話で話す言語の見本がなく、代わりに英語を流すか
    let usesSubstituteLanguage: Bool

    init(conversationLanguage: ConversationLanguage = UserDefaultsRepository().getConversationLanguage()) {
        language = conversationLanguage == .japanese ? .japanese : .english
        usesSubstituteLanguage = language != conversationLanguage
    }

    /// 押した声を流す。流している声をもう一度押したら止める
    func toggle(_ voice: Voice) {
        let wasActive = active == voice
        stop()
        guard !wasActive else { return }
        active = voice
        isPreparing = true
        task = Task {
            do {
                let data = try await sample(voice)
                try Task.checkCancellation()
                try await play(data)
            } catch {
                // 止めたときは、次に押した声の状態を消さない
                guard !Task.isCancelled else { return }
                CharalarmLogger.error("声の見本を流せませんでした", error: error)
            }
            guard !Task.isCancelled else { return }
            stop()
        }
    }

    /// 画面を閉じた。声を止めて、合成器を片付ける
    func close() {
        stop()
        textToSpeechRepository?.cleanupSynthesizer()
        textToSpeechRepository = nil
    }

    private func stop() {
        task?.cancel()
        task = nil
        audioPlayer?.stop()
        audioPlayer = nil
        active = nil
        isPreparing = false
    }

    private func play(_ data: Data) async throws {
        // 電話のあいだは、電話の音声の設定を変えない
        guard AnsweredCallStore.shared.call == nil else { return }
        // 自分で押して聞くので、マナーモードでも鳴らす
        try AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
        let player = try AVAudioPlayer(data: data)
        audioPlayer = player
        guard player.play() else { throw ConversationError.audioPlaybackFailed }
        // 実際に流れ始めてから「再生中」にする
        isPreparing = false
        try await Task.sleep(for: .seconds(player.duration))
    }

    private func sample(_ voice: Voice) async throws -> Data {
        switch voice {
        case .character:
            guard let data = NSDataAsset(name: "tutorial-yui-greeting-\(language.rawValue)")?.data else {
                throw ConversationError.audioPlaybackFailed
            }
            return data
        case .everyday:
            if let everydayVoice { return everydayVoice }
            let repository = textToSpeechRepository ?? makeRepository()
            textToSpeechRepository = repository
            let data = try await repository.synthesize(text: greeting)
            everydayVoice = data
            return data
        }
    }

    /// 録音と同じ文。アプリの表示の言語ではなく、見本の言語で読む
    private var greeting: String {
        let bundle = Bundle.main.path(forResource: language.rawValue, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
        return bundle.localizedString(forKey: "tutorial-yui-greeting", value: nil, table: nil)
    }

    private func makeRepository() -> TextToSpeechRepository {
        language == .japanese ? ChibiTextToSpeechRepository() : SystemTextToSpeechRepository(language: language)
    }
}
