import SwiftUI
import AVFoundation

@MainActor @Observable final class AlarmDetailVoiceListViewState {
    let chara: Chara
    var avPlayer: AVPlayer?
    var selectedCharaCall: CharaCall?

    init(chara: Chara) {
        self.chara = chara
    }

    func randomPlayAndSelecVoice() {
        selectedCharaCall = nil
        guard let randomCharaCall = chara.calls.randomElement() else {
            // ボイスの無いキャラでは何もしない
            return
        }
        playVoice(url: randomCharaCall.voiceFileURL)
    }

    func playVoice(charaCall: CharaCall) {
        playVoice(url: charaCall.voiceFileURL)
    }

    private func playVoice(url: URL) {
        AudioManagerSingleton.shared.playAudio(url: url)
    }
}
