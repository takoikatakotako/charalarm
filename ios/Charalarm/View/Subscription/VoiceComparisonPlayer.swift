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
    private var everydayVoice: (language: ConversationLanguage, data: Data)?
    /// ユーザーが選んだ会話の言語
    private let preferredLanguage = UserDefaultsRepository().getConversationLanguage()
    /// 見本の言語。結衣が電話で実際に話す言語に合わせる。読み込むまで nil
    private var language: ConversationLanguage?
    /// 結衣が話せる言語を読めたか。読めなかったら、次に押したときに読み直す
    private var hasLoadedLanguage = false
    /// 進行中の読み込み。画面を出したときと再生を押したときが重なっても、1 つの結果を使う
    private var languageTask: Task<ConversationLanguage, Never>?

    /// 選んだ会話の言語と違う言語の見本になるとき、その言語
    var substituteLanguage: ConversationLanguage? {
        language == preferredLanguage ? nil : language
    }

    /// 結衣が話せる言語を読み、電話と同じ決め方で見本の言語を選ぶ
    @discardableResult
    func loadLanguage() async -> ConversationLanguage {
        if let language, hasLoadedLanguage { return language }
        if let languageTask { return await languageTask.value }
        let task = Task {
            let language = await fetchLanguage()
            languageTask = nil
            return language
        }
        languageTask = task
        return await task.value
    }

    private func fetchLanguage() async -> ConversationLanguage {
        var callLanguage = await yuiConversation()?.language(preferred: preferredLanguage)
        #if DEBUG
        // UI テスト: 結衣が日本語のほかも話せるときを試す（開発環境の結衣は日本語だけ）
        if ProcessInfo.processInfo.arguments.contains("--ui-test-yui-speaks-all") { callLanguage = preferredLanguage }
        #endif
        hasLoadedLanguage = callLanguage != nil
        // 読めなければ、結衣の第一言語の日本語にする。録音は日本語と英語だけなので、ほかの言語では英語にする
        let sampleLanguage: ConversationLanguage = (callLanguage ?? .japanese) == .japanese ? .japanese : .english
        language = sampleLanguage
        return sampleLanguage
    }

    private func yuiConversation() async -> CharaConversation? {
        do {
            return try await APIRepository().fetchCharacter(charaID: "com.charalarm.yui").conversation
        } catch {
            CharalarmLogger.breadcrumb("声の見本: 結衣の話せる言語を読めませんでした \(error)")
            return nil
        }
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
        let language = await loadLanguage()
        try Task.checkCancellation()
        switch voice {
        case .character:
            guard let data = NSDataAsset(name: "tutorial-yui-greeting-\(language.rawValue)")?.data else {
                throw ConversationError.audioPlaybackFailed
            }
            return data
        case .everyday:
            if let everydayVoice, everydayVoice.language == language { return everydayVoice.data }
            textToSpeechRepository?.cleanupSynthesizer()
            let repository: TextToSpeechRepository = language == .japanese
                ? ChibiTextToSpeechRepository() : SystemTextToSpeechRepository(language: language)
            textToSpeechRepository = repository
            let data = try await repository.synthesize(text: Self.greeting(in: language))
            everydayVoice = (language, data)
            return data
        }
    }

    /// 録音と同じ文。アプリの表示の言語ではなく、見本の言語で読む
    private static func greeting(in language: ConversationLanguage) -> String {
        let bundle = Bundle.main.path(forResource: language.rawValue, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
        return bundle.localizedString(forKey: "tutorial-yui-greeting", value: nil, table: nil)
    }
}
