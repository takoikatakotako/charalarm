import AVFoundation

/// 着信音。アプリの中で鳴らすときも、CallKit の着信でも同じ音を使う。
enum Ringtone {
    /// CallKit に渡すので、アプリのバンドルの直下に置く（30 秒以内）
    static let fileName = "ringtone.caf"

    /// 止めるまで繰り返すプレーヤー
    static func makePlayer() -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: fileName, withExtension: nil) else {
            CharalarmLogger.error("着信音のファイルが見つかりません", error: ConversationError.ringtoneNotFound)
            return nil
        }
        let player = try? AVAudioPlayer(contentsOf: url)
        player?.numberOfLoops = -1
        return player
    }
}
