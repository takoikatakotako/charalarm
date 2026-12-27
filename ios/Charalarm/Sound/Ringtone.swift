import AVFoundation

/// 着信音と、電話に出たあとの待ち時間の音。どちらも止めるまで繰り返す。
enum Ringtone {
    /// CallKit に渡すので、アプリのバンドルの直下に置く（30 秒以内）
    static let fileName = "ringtone.caf"
    /// つながった合図のあと、静かな音が続く。着信音と違う音にして、出たことが耳でも分かるようにする
    private static let connectedFileName = "call-connected.m4a"

    /// アプリの中で鳴らす着信音。CallKit の着信と同じ音
    static func makePlayer() -> AVAudioPlayer? {
        makePlayer(fileName: fileName)
    }

    /// CallKit の電話に出てから、キャラが話し出すまでの音
    static func makeConnectedPlayer() -> AVAudioPlayer? {
        makePlayer(fileName: connectedFileName)
    }

    private static func makePlayer(fileName: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: fileName, withExtension: nil) else {
            CharalarmLogger.error("着信音のファイルが見つかりません: \(fileName)", error: ConversationError.ringtoneNotFound)
            return nil
        }
        let player = try? AVAudioPlayer(contentsOf: url)
        player?.numberOfLoops = -1
        return player
    }
}
