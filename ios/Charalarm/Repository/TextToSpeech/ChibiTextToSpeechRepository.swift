import CharalarmChibi
import Darwin
import Foundation

/// 無料の日本語の声。合成はバックグラウンドで順番に行う。
final class ChibiTextToSpeechRepository: TextToSpeechRepository, Sendable {
    static let voiceName = "mio"

    private let engine = ChibiSpeechEngine()
    private let fallback = SystemTextToSpeechRepository(language: .japanese)

    func setupSynthesizer() throws {}

    func synthesize(text: String) async throws -> Data {
        do {
            return try await synthesizeChibi(text: text)
        } catch {
            // 通話終了や割り込みで止めた合成を、別の合成器でやり直さない。
            try Task.checkCancellation()
            if error is CancellationError { throw error }
            CharalarmLogger.breadcrumb("声: chibi の合成に失敗したので iPhone の読み上げにする")
            return try await fallback.synthesize(text: text)
        }
    }

    /// 相づちのキャッシュには、この声で合成できた音声だけを入れる。
    func synthesizeChibi(text: String) async throws -> Data {
        try await engine.synthesize(text: text, voice: Self.voiceName)
    }

    func cleanupSynthesizer() {
        Task { await engine.close() }
        fallback.cleanupSynthesizer()
    }
}

private actor ChibiSpeechEngine {
    private enum State {
        case idle
        case ready(NativeChibiEngine)
        case unavailable
        case closed
    }

    private var state = State.idle

    func synthesize(text: String, voice: String) throws -> Data {
        try Task.checkCancellation()
        let start = ContinuousClock.now
        let before = Self.footprint()
        if case .idle = state {
            state = NativeChibiEngine().map(State.ready) ?? .unavailable
        }
        if case .closed = state { throw CancellationError() }
        guard case .ready(let engine) = state else { throw ConversationError.audioPlaybackFailed }

        // chibi-yomi の入力は NFKC。C の文字列に渡す前に埋め込みの NUL を除く。
        let normalized = text.precomposedStringWithCompatibilityMapping.replacingOccurrences(of: "\0", with: "")
        let result = chibi_engine_synthesize(engine.pointer, normalized, voice) {
            Task.isCancelled
        }
        defer { chibi_audio_destroy(result) }
        try Task.checkCancellation()
        guard let result, let bytes = chibi_audio_bytes(result) else {
            throw ConversationError.audioPlaybackFailed
        }
        let size = chibi_audio_size(result)
        let elapsed = (ContinuousClock.now - start).components
        let ms = elapsed.seconds * 1_000 + elapsed.attoseconds / 1_000_000_000_000_000
        CharalarmLogger.breadcrumb("声: chibi voice=\(voice) 合成=\(ms)ms WAV=\(size)B footprint=\(before)→\(Self.footprint())MiB")
        return Data(bytes: bytes, count: size)
    }

    private static func footprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return status == KERN_SUCCESS ? info.phys_footprint / (1024 * 1024) : 0
    }

    func close() {
        state = .closed
    }
}

/// ポインタの読み書きは、このインスタンスを持つアクターの中だけで行う。
private final class NativeChibiEngine {
    let pointer: OpaquePointer

    init?() {
        guard let pointer = chibi_engine_create() else { return nil }
        self.pointer = pointer
    }

    deinit {
        chibi_engine_destroy(pointer)
    }
}
