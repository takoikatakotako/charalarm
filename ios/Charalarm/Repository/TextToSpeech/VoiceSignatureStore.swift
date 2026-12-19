import Foundation

/// サーバが返事に付けた声の署名（voiceToken）を、読み上げのときまで置いておく。
/// 複製した声（ElevenLabs）で読むのはサーバが作った返事だけなので、/tts には読む文と一緒に、その文を含む返事と署名を送る。
/// 返事の頭の表情の印や、文ごとの区切りは端末で変わるので、空白を除いて含まれるかで探す
final class VoiceSignatureStore: @unchecked Sendable {
    static let shared = VoiceSignatureStore()

    struct Signature: Equatable {
        /// サーバが返した返事の全文（表情の印を含む）
        let reply: String
        let token: String
    }

    /// 道具を使うあいだのひとことと、その後の返事が重なることがあるので、新しいものをいくつか置く
    private static let capacity = 8
    private let lock = NSLock()
    private var entries: [(charaID: String, signature: Signature)] = []

    func register(charaID: String, reply: String, token: String?) {
        guard let token, !token.isEmpty, !reply.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        entries.append((charaID, Signature(reply: reply, token: token)))
        if entries.count > Self.capacity {
            entries.removeFirst(entries.count - Self.capacity)
        }
    }

    /// text を含む、いちばん新しい返事の署名。なければ nil（サーバはキャラの Gemini の声で読む）
    func signature(charaID: String, containing text: String) -> Signature? {
        let needle = Self.normalized(text)
        guard !needle.isEmpty else { return nil }
        lock.lock()
        defer { lock.unlock() }
        return entries.last { $0.charaID == charaID && Self.normalized($0.signature.reply).contains(needle) }?.signature
    }

    private static func normalized(_ text: String) -> String {
        text.filter { !$0.isWhitespace }
    }
}
