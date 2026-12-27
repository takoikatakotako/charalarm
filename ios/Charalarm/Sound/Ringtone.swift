import AVFoundation

/// 着信音と、電話に出たあとの音。
enum Ringtone {
    /// CallKit に渡すので、アプリのバンドルの直下に置く（30 秒以内）
    static let fileName = "ringtone.caf"

    /// アプリの中で鳴らす着信音。CallKit の着信と同じ音を、止めるまで繰り返す
    static func makePlayer() -> AVAudioPlayer? {
        makePlayer(fileName: fileName, loops: true)
    }

    /// CallKit の電話に出たとき、つながったことを耳でも分かるようにする合図。1 回だけ鳴らす
    static func makeConnectedPlayer() -> AVAudioPlayer? {
        makePlayer(fileName: "call-connected.m4a", loops: false)
    }

    /// 合図のあと、キャラが話し出すまでの静かな音。止めるまで繰り返す
    static func makeWaitingPlayer() -> AVAudioPlayer? {
        makePlayer(fileName: "call-waiting.m4a", loops: true)
    }

    private static func makePlayer(fileName: String, loops: Bool) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: fileName, withExtension: nil) else {
            CharalarmLogger.error("着信音のファイルが見つかりません: \(fileName)", error: ConversationError.ringtoneNotFound)
            return nil
        }
        let player = try? AVAudioPlayer(contentsOf: url)
        player?.numberOfLoops = loops ? -1 : 0
        return player
    }
}
