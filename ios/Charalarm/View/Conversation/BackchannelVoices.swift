import Foundation

/// 相づち（「うんうん」「なるほど」）の声 (#324)。
/// ユーザーが話し終えてから返事の声が届くまで、だいたい 3〜4 秒かかる。そのあいだ黙っていると待たされた感じが強いので、
/// 話し終えたらすぐ短い相づちを流す。毎回合成すると待ちと費用がかかるので、キャラと言語ごとに一度だけ合成して端末に置く。
/// 声の設定が変わっても古い声を使い続けないよう、置いてから 7 日たったら合成し直す
@MainActor final class BackchannelVoices {
    static let phrases: [ConversationLanguage: [String]] = [
        .japanese: ["うんうん。", "なるほど。", "うん。", "へえ。"],
        .english: ["Mm-hmm.", "I see.", "Oh, okay."],
        .chineseSimplified: ["嗯嗯。", "原来如此。", "哦。"],
        .chineseTraditional: ["嗯嗯。", "原來如此。", "哦。"],
        .korean: ["응응.", "그렇구나.", "아하."],
        .spanish: ["Ajá.", "Ya veo.", "Mm."],
        .french: ["Mm-hmm.", "Je vois.", "Ah d'accord."],
        .german: ["Mhm.", "Verstehe.", "Ah, okay."]
    ]
    private static let maxAge: TimeInterval = 7 * 24 * 60 * 60

    private let directory: URL
    private let phrases: [String]
    private let synthesize: (String) async throws -> Data
    private(set) var voices: [Data] = []
    private var lastIndex: Int?

    init(charaID: String, language: ConversationLanguage, synthesize: @escaping (String) async throws -> Data) {
        self.phrases = Self.phrases[language] ?? []
        self.synthesize = synthesize
        directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("backchannel", isDirectory: true)
            .appendingPathComponent(charaID, isDirectory: true)
            .appendingPathComponent(language.rawValue, isDirectory: true)
    }

    /// 置いてある声を読み、無いものだけ合成して置く。失敗しても会話は続ける（相づちが出ないだけ）
    func prepare() async {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var loaded: [Data] = []
        for (index, phrase) in phrases.enumerated() {
            // 通話を終えたら、残りは合成しない（合成器はもう解放されている）
            guard !Task.isCancelled else { return }
            let file = directory.appendingPathComponent("\(index).wav")
            if let data = Self.freshData(at: file) {
                loaded.append(data)
                continue
            }
            guard let data = try? await synthesize(phrase), !Task.isCancelled else { continue }
            try? data.write(to: file, options: .atomic)
            loaded.append(data)
        }
        voices = loaded
    }

    /// 相づちの声を 1 つ選ぶ。続けて同じものにはしない
    func next() -> Data? {
        guard !voices.isEmpty else { return nil }
        var index = Int.random(in: 0..<voices.count)
        if voices.count > 1, index == lastIndex {
            index = (index + 1) % voices.count
        }
        lastIndex = index
        return voices[index]
    }

    private static func freshData(at file: URL) -> Data? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
              let modified = attributes[.modificationDate] as? Date,
              Date().timeIntervalSince(modified) < maxAge else {
            return nil
        }
        return try? Data(contentsOf: file)
    }
}
