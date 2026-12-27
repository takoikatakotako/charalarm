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

    /// 話し出すまでの時間を見張る。時間内に話し出せなければ、会話をやめて録音ボイスを流す。
    /// このタスクは録音ボイスのダウンロードと再生まで受け持つので、電話を切ったとき（teardown）に止められる
    func startFallbackTimeout() {
        guard usesFallbackVoice else { return }
        fallbackTimeoutTask?.cancel()
        fallbackTimeoutTask = Task { [weak self] in
            try? await Task.sleep(for: Constants.firstSpeechTimeout)
            guard let self, !Task.isCancelled, !self.hasStartedSpeaking, !self.isFinished, !self.isStopped else { return }
            // 最初の声はできていて、結衣の声の案内が終わるのを待っているだけなら、案内を切り上げて会話を流す。
            // 流し始められなかった（再生の準備に失敗したなど）ときは、そのまま録音ボイスに切り替える
            if self.isWaitingForPremiumInvitation {
                CharalarmLogger.breadcrumb("会話: 時間切れの前に案内を切り上げる")
                self.stopPremiumInvitation()
                try? await Task.sleep(for: Constants.premiumInvitationCutGrace)
                guard !Task.isCancelled, !self.hasStartedSpeaking, !self.isFinished, !self.isStopped else { return }
            }
            CharalarmLogger.breadcrumb("会話: 話し出せないまま時間切れ。録音ボイスを流す")
            // 会話のタスクを止める。終わるのは待たない
            // （許可のダイアログなど、キャンセルに反応しない待ちで止まっていることがあるため）。
            // 止めたタスクがあとから動いても録音ボイスを止めないよう、次のようにしてある:
            // - onAppear() の最後の stopRingtone() は、録音ボイスに切り替えたあと (didPlayFallbackVoice) は呼ばない
            // - 出たあとの音を流すタスクは、下の playFallbackVoiceIfNeeded の stopRingtone() で止める
            // - キャラの声は、録音ボイスに切り替えたあとは流さない（synthesizeAndPlayVoiceInChunks と playVoice で
            //   didPlayFallbackVoice を確かめる）。つなぎの一言のように、会話とは別のタスクで流すものも止まる
            self.mainTask?.cancel()
            self.mainTask = nil
            self.text = "ごめんなさい、うまくつながりませんでした。"
            await self.playFallbackVoiceIfNeeded(reason: "timeout", cancelsTimeout: false)
        }
    }

    /// 録音ボイスを流す。キャラを選んだときに保存したファイルがあればそれを、無ければダウンロードして使う。
    /// - Parameter cancelsTimeout: 時間切れの見張りを止めるか。見張りの中から呼ぶときは false（自分自身を止めない）
    func playFallbackVoiceIfNeeded(reason: String, cancelsTimeout: Bool = true) async {
        guard usesFallbackVoice, !didPlayFallbackVoice, let url = fallbackVoiceFileURL else { return }
        didPlayFallbackVoice = true
        stopPremiumInvitation()
        if cancelsTimeout {
            fallbackTimeoutTask?.cancel()
            fallbackTimeoutTask = nil
        }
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
        // 流せなかったときは記録せず、終話で「話す前に終了」になる
        if player.play() {
            CallTimeline.record(.fallbackVoice, callUUID: mode.callUUID)
        } else {
            CharalarmLogger.breadcrumb("会話: 録音ボイスを流せなかった reason=\(reason)")
        }
        mouthTrack = VRMMouthTrack(audioData: data)
        try? await Task.sleep(for: .seconds(player.duration))
        mouthTrack = nil
        status = .ended
    }
}
