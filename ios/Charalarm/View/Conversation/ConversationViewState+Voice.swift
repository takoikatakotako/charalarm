import Foundation

extension ConversationViewState {
    func synthesizeVoice(from script: String) async throws -> Data {
        guard let textToSpeechRepository = textToSpeechRepository else {
            throw ConversationError.notConversationChara
        }
        status = .synthesizingVoice
        do {
            return try await textToSpeechRepository.synthesize(text: script)
        } catch {
            CharalarmLogger.breadcrumb("声: 合成に失敗 chars=\(script.count)")
            throw error
        }
    }

    /// サーバが返事と一緒に作った最初の文の声を、その返事を流すときに一度だけ使う。
    /// 返事の頭と合わなければ使わない（表情の印を外したあとの文で比べる）
    func takePrefetchedVoice(for text: String) -> ChatFirstVoice? {
        defer { prefetchedVoice = nil }
        guard let voice = prefetchedVoice, !voice.text.isEmpty, text.hasPrefix(voice.text) else { return nil }
        return voice
    }

    /// 返事の声を、サーバが作った最初の文と、残りのチャンクに分ける
    static func voiceChunks(for text: String, prefetched: ChatFirstVoice?) -> [String] {
        guard let prefetched else { return TextChunker.split(text) }
        let rest = String(text.dropFirst(prefetched.text.count))
        return [prefetched.text] + TextChunker.split(rest)
    }
}
