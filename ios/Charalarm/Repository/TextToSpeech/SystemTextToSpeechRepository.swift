import AVFoundation

/// iPhone の読み上げ（AVSpeechSynthesizer）で合成する。無料の人の声。
/// 端末の中で作るので費用はかからない。キャラの声はプレミアムで、サーバ（/tts）が作る
final class SystemTextToSpeechRepository: TextToSpeechRepository, @unchecked Sendable {
    private let language: ConversationLanguage
    private let gate = AsyncGate()
    private let lock = NSLock()
    private var current: AVSpeechSynthesizer?

    init(language: ConversationLanguage) {
        self.language = language
    }

    func setupSynthesizer() throws {}

    /// 合成は 1 つずつ。キャンセルされたら、待っているものは始めず、作っているものはすぐやめる
    func synthesize(text: String) async throws -> Data {
        try await gate.acquire()
        defer { Task { await gate.release() } }
        try Task.checkCancellation()

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.voice(for: language)
        // 合成器は 1 回ごとに作る（止めた合成器が、後の合成を待たせないように）
        let synthesizer = AVSpeechSynthesizer()
        lock.withLock { current = synthesizer }
        defer { lock.withLock { current = nil } }
        let writer = SpeechFileWriter()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                writer.start(continuation)
                synthesizer.write(utterance) { buffer in
                    guard let pcm = buffer as? AVAudioPCMBuffer else { return }
                    // 長さ 0 のバッファで書き終わり
                    if pcm.frameLength == 0 {
                        writer.finish()
                    } else {
                        writer.append(pcm)
                    }
                }
            }
        } onCancel: {
            synthesizer.stopSpeaking(at: .immediate)
            writer.cancel()
        }
    }

    func cleanupSynthesizer() {
        lock.withLock { current }?.stopSpeaking(at: .immediate)
    }

    /// 入っていれば先に使う声（キャラに合う声）。日本語は O-ren（設定からダウンロードしたときだけ入る）
    static let preferredVoiceNames: [String: [String]] = [
        "ja-JP": ["O-ren"]
    ]

    /// 使う声。先に使う声が入っていればそれ（質のよいもの）、なければ、その言語でいちばん質のよい声（拡張・プレミアムが入っていればそれ）。
    /// 効果音のような声（Trinoids など）と、本人の声（パーソナルボイス）は使わない。同じ質なら、その言語の既定の声
    static func voice(for language: ConversationLanguage) -> AVSpeechSynthesisVoice? {
        let code = language.locale.identifier.replacingOccurrences(of: "_", with: "-")
        let defaultVoice = AVSpeechSynthesisVoice(language: code)
        let voices = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language == code && !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice)
        }
        let preferred = preferredVoiceNames[code] ?? []
        // 先に使う声 > 質 > 既定の声 の順に比べる
        let rank: (AVSpeechSynthesisVoice) -> Int = { voice in
            (preferred.contains(voice.name) ? 100 : 0) + voice.quality.rawValue * 10 + (voice.identifier == defaultVoice?.identifier ? 1 : 0)
        }
        return voices.max { rank($0) < rank($1) } ?? defaultVoice
    }
}

/// 合成した PCM を WAV のファイルに書き、Data にして返す。返すのは 1 回だけ
private final class SpeechFileWriter: @unchecked Sendable {
    private let url = FileManager.default.temporaryDirectory.appendingPathComponent("system-voice-\(UUID().uuidString).wav")
    private let lock = NSLock()
    private var file: AVAudioFile?
    private var error: Error?
    private var continuation: CheckedContinuation<Data, Error>?
    private var isCancelled = false

    func start(_ continuation: CheckedContinuation<Data, Error>) {
        lock.lock()
        if isCancelled {
            lock.unlock()
            continuation.resume(throwing: CancellationError())
            return
        }
        self.continuation = continuation
        lock.unlock()
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.withLock {
            guard error == nil, !isCancelled else { return }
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
    }

    func finish() {
        let result: Result<Data, Error>
        lock.lock()
        if let error {
            result = .failure(error)
        } else if file == nil {
            result = .failure(ConversationError.audioPlaybackFailed)
        } else {
            file = nil  // 閉じて書き切る
            result = Result { try Data(contentsOf: url) }
        }
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()
        try? FileManager.default.removeItem(at: url)
        continuation?.resume(with: result)
    }

    func cancel() {
        lock.lock()
        isCancelled = true
        file = nil
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()
        try? FileManager.default.removeItem(at: url)
        continuation?.resume(throwing: CancellationError())
    }
}

/// 1 つずつ通す門。待っているあいだにキャンセルされたら、通らずに CancellationError
private actor AsyncGate {
    private var isBusy = false
    private var waiters: [(id: UUID, continuation: CheckedContinuation<Void, Error>)] = []

    func acquire() async throws {
        try Task.checkCancellation()
        guard isBusy else {
            isBusy = true
            return
        }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                waiters.append((id, continuation))
            }
        } onCancel: {
            Task { await self.cancelWaiter(id) }
        }
    }

    func release() {
        if waiters.isEmpty {
            isBusy = false
        } else {
            waiters.removeFirst().continuation.resume()
        }
    }

    private func cancelWaiter(_ id: UUID) {
        guard let index = waiters.firstIndex(where: { $0.id == id }) else { return }
        waiters.remove(at: index).continuation.resume(throwing: CancellationError())
    }
}
