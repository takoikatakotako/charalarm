import Foundation

/// backend `/tts`（Gemini TTS・ElevenLabs）で合成する。声はサーバがキャラ情報から決める。
/// キャラの声はプレミアムの人だけ。購入・復元の直後は、サーバにプレミアムが届くまで `403` が返ることがあるので、
/// そのときはこの通話の残りを iPhone の読み上げで続ける
final class BackendTextToSpeechRepository: TextToSpeechRepository, @unchecked Sendable {
    let charaID: String

    private let apiRepository = APIRepository()
    private let keychainRepository = KeychainRepository()
    private let fallback: SystemTextToSpeechRepository
    private let lock = NSLock()
    private var usesFallback = false

    init(charaID: String, language: ConversationLanguage) {
        self.charaID = charaID
        self.fallback = SystemTextToSpeechRepository(language: language)
    }

    /// サーバに断られて、iPhone の読み上げに切り替えたか
    var isUsingSystemVoice: Bool {
        lock.withLock { usesFallback }
    }

    func setupSynthesizer() throws {}

    func synthesize(text: String) async throws -> Data {
        if isUsingSystemVoice {
            return try await fallback.synthesize(text: text)
        }
        guard let userID = keychainRepository.getUserID(),
              let authToken = keychainRepository.getAuthToken() else {
            throw ConversationError.notAuthenticated
        }
        let signature = VoiceSignatureStore.shared.signature(charaID: charaID, containing: text)
        do {
            return try await apiRepository.postTextToSpeech(userID: userID, authToken: authToken, charaID: charaID, text: text, signature: signature)
        } catch CharalarmError.httpStatus(_, let statusCode) where statusCode == 403 {
            CharalarmLogger.breadcrumb("声: サーバに断られたので iPhone の読み上げにする")
            lock.withLock { usesFallback = true }
            return try await fallback.synthesize(text: text)
        }
    }

    func cleanupSynthesizer() {
        fallback.cleanupSynthesizer()
    }
}
