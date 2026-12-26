import SwiftUI

/// 3D・Live2D のプレビュー動画を見せる。取得・再生できない場合は、代わりに failure を出す。
struct CharaModelPreviewView<Placeholder: View, Failure: View>: View {
    let model: CharaModel
    /// false なら動かさず、最初のコマを見せる
    var isPlaying = true
    /// 届くまで見せるもの
    @ViewBuilder let placeholder: () -> Placeholder
    /// 取得・再生できないときに見せるもの
    @ViewBuilder let failure: () -> Failure

    private enum PreviewState {
        case loading
        case video(URL, isReady: Bool)
        case failed
    }

    @State private var state = PreviewState.loading

    var body: some View {
        Group {
            switch state {
            case .loading:
                placeholder()
            case .video(let fileURL, let isReady):
                ZStack {
                    LoopingVideoView(fileURL: fileURL, isPlaying: isPlaying, onReady: {
                        guard case .video = state else { return }
                        state = .video(fileURL, isReady: true)
                    }, onFailed: {
                        state = .failed
                    })
                    .opacity(isReady ? 1 : 0)
                    if !isReady {
                        placeholder()
                    }
                }
            case .failed:
                failure()
            }
        }
        .task(id: model) {
            let fileURL = try? await ModelPreviewRepository().previewFileURL(for: model)
            guard !Task.isCancelled else { return }
            state = fileURL.map { .video($0, isReady: false) } ?? .failed
        }
    }
}
