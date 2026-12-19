import Foundation

extension ConversationViewState {
    /// 相づちの声を用意する。最初のひとことを話し終えてから、裏で（最初の声の合成とぶつからないように）
    func prepareBackchannel() {
        guard backchannelVoices == nil, let repository = textToSpeechRepository else { return }
        // 相づちは合成器ごとに置く。プランや無料プランの声が変わったら作り直す。
        let chibi = repository as? ChibiTextToSpeechRepository
        let usesSystemVoice = repository is SystemTextToSpeechRepository
            || (repository as? BackendTextToSpeechRepository)?.isUsingSystemVoice == true
        let cacheKey: String
        if chibi != nil {
            cacheKey = "\(charaID).chibi.\(ChibiTextToSpeechRepository.voiceName)"
        } else {
            cacheKey = usesSystemVoice ? "\(charaID).system" : charaID
        }
        let voices = BackchannelVoices(charaID: cacheKey, language: language) { text in
            if let chibi { return try await chibi.synthesizeChibi(text: text) }
            return try await repository.synthesize(text: text)
        }
        backchannelVoices = voices
        // 通話を終えたら止められるよう持っておく（cleanupResources で止めてから合成器を解放する）
        backchannelPrepareTask = Task { await voices.prepare() }
    }

    /// ユーザーが話し終えたら、返事を待つあいだに相づちを流す。返事の声を流す前に終わるのを待つこと
    func playBackchannel() {
        guard let voice = backchannelVoices?.next() else { return }
        backchannelTask = Task { [weak self] in
            guard let self else { return }
            try? await self.playVoice(voice)
            // 相づちのあとは、まだ返事を考えている
            if self.status == .playingVoice {
                self.status = .generatingScript
            }
        }
    }

    /// 流している相づちが終わるまで待つ（声が重ならないように）
    func waitForBackchannel() async {
        await backchannelTask?.value
        backchannelTask = nil
    }
}
