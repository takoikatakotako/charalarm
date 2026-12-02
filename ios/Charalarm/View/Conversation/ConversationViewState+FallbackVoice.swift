import Foundation
import AVFoundation

// MARK: - Fallback Voice

/// アラームの電話で会話がうまくいかなかったときに、代わりに録音ボイスを流す。
/// 会話キャラの着信では録音ボイスを流さずに会話画面で出るので、
/// キャラ情報の取得・声の準備・返事の生成に失敗したり時間がかかったりすると、一言も話さないまま終わってしまう。
/// 起こすことがいちばん大事なので、そのときは録音ボイスで起こす。
extension ConversationViewState {

    /// アラームの電話（CallKit の着信）のときだけ、録音ボイスに切り替える
    private var usesFallbackVoice: Bool {
        guard case .callKit = mode, topic.isCall else { return false }
        return fallbackVoiceFileURL != nil
    }

    /// 話し出すまでの時間を見張る。時間内に話し出せなければ、会話をやめて録音ボイスを流す
    func startFallbackTimeout() {
        guard usesFallbackVoice else { return }
        fallbackTimeoutTask?.cancel()
        fallbackTimeoutTask = Task { [weak self] in
            try? await Task.sleep(for: Constants.firstSpeechTimeout)
            guard let self, !Task.isCancelled, !self.hasStartedSpeaking, !self.isFinished, !self.isStopped else { return }
            CharalarmLogger.breadcrumb("会話: 話し出せないまま時間切れ。録音ボイスを流す")
            // このタスクの中から流すので、参照を先に外す（playFallbackVoiceIfNeeded が自分自身をキャンセルしないように）
            self.fallbackTimeoutTask = nil
            self.mainTask?.cancel()
            self.mainTask = nil
            self.text = "ごめんなさい、うまくつながりませんでした。"
            await self.playFallbackVoiceIfNeeded(reason: "timeout")
        }
    }

    /// 録音ボイスを流す。キャラを選んだときに保存したファイルがあればそれを、無ければダウンロードして使う
    func playFallbackVoiceIfNeeded(reason: String) async {
        guard usesFallbackVoice, !didPlayFallbackVoice, let url = fallbackVoiceFileURL else { return }
        didPlayFallbackVoice = true
        // 見張りを止める。時間切れから呼ばれたときは、上で参照を外してあるので自分自身は止めない
        fallbackTimeoutTask?.cancel()
        fallbackTimeoutTask = nil
        stopRingtone()

        let fileRepository = FileRepository()
        let data: Data
        if let local = try? fileRepository.loadData(directoryName: charaID, fileName: url.lastPathComponent) {
            data = local
        } else if let downloaded = try? await fileRepository.downloadFile(url: url) {
            data = downloaded
        } else {
            CharalarmLogger.breadcrumb("会話: 録音ボイスも取れなかった reason=\(reason)")
            return
        }
        guard !isFinished, let player = try? AVAudioPlayer(data: data) else { return }

        CharalarmLogger.breadcrumb("会話: 録音ボイスを流す reason=\(reason)")
        audioPlayer = player
        player.prepareToPlay()
        player.play()
        mouthTrack = VRMMouthTrack(audioData: data)
        try? await Task.sleep(for: .seconds(player.duration))
        mouthTrack = nil
        status = .ended
    }
}
