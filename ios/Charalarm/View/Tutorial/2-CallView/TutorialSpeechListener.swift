import Foundation
import Speech
import AVFoundation

/// チュートリアルの電話で、ユーザーの返事を 1 回だけ聞く。
/// 会話画面の音声認識より簡単にしてある（話し終わったら止める・時間で切る、だけ）。
@MainActor @Observable final class TutorialSpeechListener {
    /// 今の声の大きさ (0〜1)。マイクの表示に使う
    private(set) var level: Float = 0
    /// 聞き取れた途中の文。字幕に出す
    private(set) var heardText = ""

    private let engine = AVAudioEngine()
    private var hasInputTap = false
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var continuation: CheckedContinuation<String, Never>?
    private var silenceTask: Task<Void, Never>?
    private var timeoutTask: Task<Void, Never>?

    /// 話し終わったとみなすまでの無音の時間
    private static let silenceDuration: Duration = .seconds(1.2)
    /// 何も聞こえなくても、この時間で聞くのをやめる
    private static let timeout: Duration = .seconds(8)

    /// マイクと音声認識の許可を求める。どちらも許可されたら true
    static func requestPermissions() async -> Bool {
        let speechAuthorized: Bool
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized:
            speechAuthorized = true
        case .notDetermined:
            speechAuthorized = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { status in
                    continuation.resume(returning: status == .authorized)
                }
            }
        default:
            speechAuthorized = false
        }
        guard speechAuthorized else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    /// 返事を聞く。聞き取れなかったら空文字を返す
    func listen(locale: Locale) async -> String {
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            return ""
        }
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            self.request = request

            // マイクの準備ができるまで少し待つ（電話の音声に切り替えた直後は 0Hz・0ch のことがある）。
            // 準備ができていない形のまま installTap すると、catch できない例外で落ちる
            guard await installInputTap(request: request), !Task.isCancelled else {
                CharalarmLogger.breadcrumb("チュートリアルの聞き取り: マイクの準備ができなかった")
                stop()
                return ""
            }
            engine.prepare()
            try engine.start()

            return await withCheckedContinuation { continuation in
                self.continuation = continuation
                task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                    Task { @MainActor in
                        guard let self else { return }
                        if let result {
                            self.heardText = result.bestTranscription.formattedString
                            self.restartSilenceTimer()
                            if result.isFinal {
                                self.finish()
                            }
                        } else if error != nil {
                            self.finish()
                        }
                    }
                }
                timeoutTask = Task { [weak self] in
                    try? await Task.sleep(for: Self.timeout)
                    guard !Task.isCancelled else { return }
                    self?.finish()
                }
            }
        } catch {
            CharalarmLogger.error("チュートリアルの聞き取りを始められませんでした", error: error)
            stop()
            return ""
        }
    }

    /// マイクの入力に tap を付ける。入力の形が有効になるまで 3 回まで試す
    private func installInputTap(request: SFSpeechAudioBufferRecognitionRequest) async -> Bool {
        let inputNode = engine.inputNode
        for attempt in 1...3 {
            guard !Task.isCancelled else { return false }
            let format = inputNode.outputFormat(forBus: 0)
            if format.sampleRate > 0, format.channelCount > 0 {
                inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                    request.append(buffer)
                    let level = Self.level(of: buffer)
                    Task { @MainActor in self?.level = level }
                }
                hasInputTap = true
                return true
            }
            CharalarmLogger.breadcrumb("チュートリアルの聞き取り: マイクの準備待ち（\(attempt)回目）rate=\(format.sampleRate) ch=\(format.channelCount)")
            try? await Task.sleep(for: .milliseconds(300))
        }
        return false
    }

    /// 聞くのをやめる（画面を離れたときなど）
    func stop() {
        finish()
    }

    private func restartSilenceTimer() {
        silenceTask?.cancel()
        silenceTask = Task { [weak self] in
            try? await Task.sleep(for: Self.silenceDuration)
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    private func finish() {
        silenceTask?.cancel()
        silenceTask = nil
        timeoutTask?.cancel()
        timeoutTask = nil
        if engine.isRunning {
            engine.stop()
        }
        if hasInputTap {
            engine.inputNode.removeTap(onBus: 0)
            hasInputTap = false
        }
        request?.endAudio()
        request = nil
        task?.cancel()
        task = nil
        level = 0
        if let continuation {
            self.continuation = nil
            continuation.resume(returning: heardText.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// 声の大きさ (0〜1)。おおまかで良いので RMS を dB にして丸める
    private nonisolated static func level(of buffer: AVAudioPCMBuffer) -> Float {
        guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        let count = Int(buffer.frameLength)
        var sum: Float = 0
        for index in 0..<count {
            sum += channel[index] * channel[index]
        }
        let rms = (sum / Float(count)).squareRoot()
        let decibels = 20 * log10(max(rms, 0.000_001))
        // -50dB〜-10dB を 0〜1 にする
        return min(max((decibels + 50) / 40, 0), 1)
    }
}
