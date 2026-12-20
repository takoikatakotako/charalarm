import Foundation

@main
struct VoiceSynthesisQueueTest {
    private enum Failure: Error {
        case returnedCancelledAudio
    }

    @MainActor
    static func main() async throws {
        let started = AsyncStream<Void>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        let queue = VoiceSynthesisQueue(chunks: ["今日の予定"]) { _ in
            started.continuation.yield(())
            var completion = release.stream.makeAsyncIterator()
            _ = await completion.next()
            // A synthesizer can finish and return bytes after the parent is cancelled.
            return Data([1])
        }

        let playback = Task { try await queue.audio(at: 0) }
        var start = started.stream.makeAsyncIterator()
        _ = await start.next()
        playback.cancel()
        release.continuation.yield(())

        do {
            _ = try await playback.value
            throw Failure.returnedCancelledAudio
        } catch is CancellationError {
            print("The cancelled playback discarded the WAV")
        }
    }
}
