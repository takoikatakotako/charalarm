import SwiftUI

/// 3D・Live2D のプレビュー動画を見せる。取得・再生できない場合はプレビュー枠にエラーを表示する。
struct CharaModelPreviewView<Placeholder: View>: View {
    let model: CharaModel
    @ViewBuilder let placeholder: () -> Placeholder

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
                    LoopingVideoView(fileURL: fileURL, onReady: {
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
                ContentUnavailableView("profile-preview-unavailable", systemImage: "exclamationmark.triangle")
            }
        }
        .task(id: model) {
            let fileURL = try? await ModelPreviewRepository().previewFileURL(for: model)
            guard !Task.isCancelled else { return }
            state = fileURL.map { .video($0, isReady: false) } ?? .failed
        }
    }
}
