import AVFoundation

/// iPhone の読み上げ（AVSpeechSynthesizer）で合成する。無料の人の声。
/// 端末の中で作るので費用はかからない。キャラの声はプレミアムで、サーバ（/tts）が作る
final class SystemTextToSpeechRepository: TextToSpeechRepository, @unchecked Sendable {
    private let language: ConversationLanguage
    private let synthesizer = AVSpeechSynthesizer()
    private let queue = SerialQueue()

    init(language: ConversationLanguage) {
        self.language = language
    }

    func setupSynthesizer() throws {}

    func synthesize(text: String) async throws -> Data {
        // 合成は 1 つずつ（同じ合成器に重ねて頼まない）
        try await queue.run { [self] in
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = Self.voice(for: language)
            return try await withCheckedThrowingContinuation { continuation in
                let writer = SpeechFileWriter()
                self.synthesizer.write(utterance) { buffer in
                    guard let pcm = buffer as? AVAudioPCMBuffer else { return }
                    if pcm.frameLength == 0 {
                        // 長さ 0 のバッファで書き終わり
                        continuation.resume(with: writer.finish())
                    } else {
                        writer.append(pcm)
                    }
                }
            }
        }
    }

    func cleanupSynthesizer() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    /// 言語の声のうち、いちばん質のよいもの（端末に入っていれば拡張・プレミアムの声）
    static func voice(for language: ConversationLanguage) -> AVSpeechSynthesisVoice? {
        let code = language.locale.identifier.replacingOccurrences(of: "_", with: "-")
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == code }
        return voices.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: code)
    }
}

/// 合成した PCM を WAV のファイルに書き、Data にする
private final class SpeechFileWriter {
    private let url = FileManager.default.temporaryDirectory.appendingPathComponent("system-voice-\(UUID().uuidString).wav")
    private var file: AVAudioFile?
    private var error: Error?

    func append(_ buffer: AVAudioPCMBuffer) {
        guard error == nil else { return }
        do {
            if file == nil {
                let settings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatLinearPCM,
                    AVSampleRateKey: buffer.format.sampleRate,
                    AVNumberOfChannelsKey: buffer.format.channelCount,
                    AVLinearPCMBitDepthKey: 16,
                    AVLinearPCMIsFloatKey: false
                ]
                file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: buffer.format.commonFormat, interleaved: buffer.format.isInterleaved)
            }
            try file?.write(from: buffer)
        } catch {
            self.error = error
        }
    }

    func finish() -> Result<Data, Error> {
        defer { try? FileManager.default.removeItem(at: url) }
        if let error { return .failure(error) }
        guard file != nil else { return .failure(ConversationError.audioPlaybackFailed) }
        file = nil  // 閉じて書き切る
        return Result { try Data(contentsOf: url) }
    }
}

/// 頼まれた順に 1 つずつ実行する
private actor SerialQueue {
    private var last: Task<Void, Never>?

    func run<T: Sendable>(_ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        let previous = last
        let task = Task<T, Error> {
            await previous?.value
            return try await operation()
        }
        last = Task { _ = try? await task.value }
        return try await task.value
    }
}
