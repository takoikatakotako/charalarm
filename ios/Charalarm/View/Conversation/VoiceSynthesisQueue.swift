import Foundation

/// キャラの返事の声を、チャンクごとに先回りして合成する。
/// 最初の声は短く切ってあるので、1 つずつ順に合成すると、最初の声のあと続きの合成を待つ間が文の途中に空く。
/// 流しているあいだに、先のチャンクの合成も始めておく
@MainActor final class VoiceSynthesisQueue {
    private let chunks: [String]
    private let synthesize: (String) async throws -> Data
    private var tasks: [Task<Data, Error>] = []

    /// firstAudio は、サーバが返事と一緒に作った最初のチャンクの声（あれば合成しない）
    init(chunks: [String], firstAudio: Data? = nil, synthesize: @escaping (String) async throws -> Data) {
        self.chunks = chunks
        self.synthesize = synthesize
        if let firstAudio, !chunks.isEmpty {
            tasks.append(Task { firstAudio })
        }
    }

    /// index 番目のチャンクまで、まだなら合成を始める
    func start(through index: Int) {
        while tasks.count <= min(index, chunks.count - 1) {
            let chunk = chunks[tasks.count]
            let synthesize = synthesize
            tasks.append(Task { try await synthesize(chunk) })
        }
    }

    /// index 番目のチャンクの声。合成が終わるまで待つ
    func audio(at index: Int) async throws -> Data {
        try Task.checkCancellation()
        start(through: index)
        let pending = tasks
        return try await withTaskCancellationHandler {
            let data = try await pending[index].value
            try Task.checkCancellation()
            return data
        } onCancel: {
            pending.forEach { $0.cancel() }
        }
    }

    /// 途中でやめたとき、まだ終わっていない合成を止める
    func cancelAll() {
        tasks.forEach { $0.cancel() }
    }
}
