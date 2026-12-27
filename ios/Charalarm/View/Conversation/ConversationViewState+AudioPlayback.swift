import Foundation
import AVFoundation
import UIKit

// MARK: - Audio Playback

/// 着信音とキャラの声の再生。
/// キャラの声は音声認識と同じ AVAudioEngine から流し、エコーキャンセル (voice processing) を効かせる。
/// こうすると、再生中もマイクを開いておいても、キャラ自身の声を拾わない (話しかけたら止められる)。
extension ConversationViewState {

    /// キャラの声の形 (Gemini TTS も VOICEVOX も 24kHz・モノラル)。違う形の音声は変換する
    static let voiceFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24_000, channels: 1, interleaved: false)!

    func playRingtone() {
        audioPlayer = Ringtone.makePlayer()
        audioPlayer?.prepareToPlay()
        audioPlayer?.play()
    }

    /// CallKit の電話に出たあと、最初のひとことまでの音（合図を 1 回と、繰り返す待機音）を流す。着信音はもう CallKit が鳴らしたので、別の音にする。
    /// CallKit が電話の音声を使えるようにするより前に流しても聞こえないので、それを待つ
    func playConnectedSoundWhenCallAudioIsActive() {
        ringtoneTask?.cancel()
        ringtoneTask = Task { [weak self] in
            if !AnsweredCallStore.shared.isAudioActive {
                for await _ in NotificationCenter.default.notifications(named: NSNotification.callAudioDidActivate) {
                    break
                }
            }
            guard let self, !Task.isCancelled else { return }
            self.audioPlayer = Ringtone.makeConnectedPlayer()
            self.audioPlayer?.play()
            try? await Task.sleep(for: .seconds(self.audioPlayer?.duration ?? 0))
            // 合図のあいだに話し出したら（stopRingtone で止めたら）、待機音は鳴らさない
            guard !Task.isCancelled else { return }
            self.audioPlayer = Ringtone.makeWaitingPlayer()
            self.audioPlayer?.play()
        }
    }

    /// 着信音と、電話に出たあとの音を止める
    func stopRingtone() {
        ringtoneTask?.cancel()
        ringtoneTask = nil
        audioPlayer?.stop()
    }

    /// 会話のあいだ動かし続けるオーディオエンジンを用意する。音声セッションも会話のあいだは切り替えない
    func prepareAudioEngine() throws {
        guard !isAudioEngineReady else {
            // 音声の経路が変わるなどしてエンジンが止まっていたら、起動し直す
            try startAudioEngineIfNeeded()
            return
        }
        let audioSession = AVAudioSession.sharedInstance()
        if listensToUser {
            try audioSession.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
            // エコーキャンセル。エンジンを動かす前に有効にする
            try engine.inputNode.setVoiceProcessingEnabled(true)
        } else {
            // 読み上げるだけなのでマイクは使わない
            try audioSession.setCategory(.playback, mode: .spokenAudio)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        }
        engine.attach(voicePlayerNode)
        engine.connect(voicePlayerNode, to: engine.mainMixerNode, format: Self.voiceFormat)
        engine.prepare()
        try engine.start()
        isAudioEngineReady = true

        // エンジンは音声の経路や設定が変わると自分で止まる (エコーキャンセルを有効にした直後など)。止まったら起動し直す
        engineConfigurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.restartAudioEngineAfterConfigurationChange()
            }
        }
    }

    func startAudioEngineIfNeeded() throws {
        guard !engine.isRunning else { return }
        engine.prepare()
        try engine.start()
    }

    private func restartAudioEngineAfterConfigurationChange() {
        guard isAudioEngineReady, !shouldDismiss else { return }
        // 流している途中で止まると、終わったという知らせが来ないことがある。待ったままにならないよう終わったことにする
        finishPlayback()
        // 聞いている途中なら、マイクの受け取りも付け直す
        if request != nil {
            installInputTap()
        }
        do {
            try startAudioEngineIfNeeded()
        } catch {
            CharalarmLogger.error("オーディオエンジンを起動し直せませんでした", error: error)
        }
    }

    /// - Parameter countsAsSpeech: 会話の声として流すか。結衣の声の案内は false にし、
    ///   最初の返事が話し出せなかったときに録音ボイスへ切り替えられるようにする
    func playVoice(_ audioData: Data, countsAsSpeech: Bool = true) async throws {
        try Task.checkCancellation()
        // 録音ボイスに切り替えたあとは、どのタスク（つなぎの一言など、会話とは別のタスクも）からもキャラの声を流さない
        guard !didPlayFallbackVoice else { return }
        status = .playingVoice
        try prepareAudioEngine()
        let buffer = try Self.makeVoiceBuffer(from: audioData)
        // 合成を待っているあいだにエンジンが止まっていることがあるので、流す直前にも確かめる
        try startAudioEngineIfNeeded()

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let playbackID = UUID()
            self.playbackID = playbackID
            playbackContinuation = continuation
            voicePlayerNode.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
                Task { @MainActor in
                    // 停止したバッファの通知で、再生し直した声を終了させない。
                    guard let self, self.playbackID == playbackID else { return }
                    self.finishPlayback()
                }
            }
            voicePlayerNode.play()
            // 準備がすべて通って、実際に流し始めたところで「話し出した」とする（準備で失敗したら録音ボイスに切り替えられるように）
            guard countsAsSpeech else {
                mouthTrack = VRMMouthTrack(buffer: buffer)
                return
            }
            if !hasStartedSpeaking, mode.callUUID != nil, textToSpeechRepository is ChibiTextToSpeechRepository {
                let app = UIApplication.shared
                CharalarmLogger.breadcrumb("声: 最初の再生 appState=\(app.applicationState.rawValue) protectedDataAvailable=\(app.isProtectedDataAvailable)")
            }
            hasStartedSpeaking = true
            CallTimeline.record(.firstVoice, callUUID: mode.callUUID)
            mouthTrack = VRMMouthTrack(buffer: buffer)
        }
    }

    /// 再生中に話しかけられたら止める。残りのチャンクも流さない
    func interruptPlayback() {
        guard isListeningForBargeIn, !isBargedIn else { return }
        isBargedIn = true
        voicePlayerNode.stop()
        finishPlayback()
    }

    func finishPlayback() {
        playbackID = nil
        mouthTrack = nil
        playbackContinuation?.resume()
        playbackContinuation = nil
    }

    /// WAV などの音声データを、キャラの声の形の PCM バッファにする
    static func makeVoiceBuffer(from audioData: Data) throws -> AVAudioPCMBuffer {
        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("voice-\(UUID().uuidString).wav")
        try audioData.write(to: fileURL)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let file = try AVAudioFile(forReading: fileURL)
        guard let source = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else {
            throw ConversationError.audioPlaybackFailed
        }
        try file.read(into: source)
        if source.format == voiceFormat {
            return source
        }

        guard let converter = AVAudioConverter(from: source.format, to: voiceFormat) else {
            throw ConversationError.audioPlaybackFailed
        }
        let ratio = voiceFormat.sampleRate / source.format.sampleRate
        let capacity = AVAudioFrameCount(Double(source.frameLength) * ratio) + 1024
        guard let converted = AVAudioPCMBuffer(pcmFormat: voiceFormat, frameCapacity: capacity) else {
            throw ConversationError.audioPlaybackFailed
        }
        var consumed = false
        var conversionError: NSError?
        converter.convert(to: converted, error: &conversionError) { _, inputStatus in
            if consumed {
                inputStatus.pointee = .endOfStream
                return nil
            }
            consumed = true
            inputStatus.pointee = .haveData
            return source
        }
        if let conversionError {
            throw conversionError
        }
        return converted
    }
}
