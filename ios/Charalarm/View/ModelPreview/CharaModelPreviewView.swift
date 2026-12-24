import SwiftUI

/// 動くモデル（3D か Live2D）を、軽いプレビューの動画で見せる。モデル本体はキャラを選んだときにダウンロードする。
/// プレビューを置いていないモデルや、プレビューがなかなか届かず端末内にモデルがあるときは、モデル本体を読み込んで見せる。
struct CharaModelPreviewView<Placeholder: View>: View {
    let charaID: String
    let model: CharaModel
    /// 本体も読み込めなかったとき
    var onFailed: () -> Void = {}
    /// 動画が出るまで見せる絵
    @ViewBuilder let placeholder: () -> Placeholder

    @State private var previewFileURL: URL?
    @State private var isReady = false
    @State private var hasNoPreview = false

    var body: some View {
        if hasNoPreview {
            CharaModelView(charaID: charaID, model: model, onFailed: onFailed)
        } else {
            ZStack {
                if let previewFileURL {
                    LoopingVideoView(fileURL: previewFileURL, onReady: { isReady = true }, onFailed: { hasNoPreview = true })
                        .opacity(isReady ? 1 : 0)
                }
                if !isReady {
                    placeholder()
                }
            }
            .task(id: model) {
                do {
                    previewFileURL = try await ModelPreviewRepository().previewFileURL(for: model)
                } catch {
                    guard !Task.isCancelled else { return }
                    hasNoPreview = true
                }
            }
            .task(id: model) {
                // 端末内にモデルがなければ、同じサーバから大きい本体を取ることになるので、プレビューを待ち続ける
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, previewFileURL == nil, isModelOnDevice else { return }
                hasNoPreview = true
            }
        }
    }

    private var isModelOnDevice: Bool {
        switch model {
        case .vrm(let fileURL):
            VRMModelRepository().localModelFileURL(charaID: charaID, modelFileURL: fileURL) != nil
        case .live2D(let fileURL):
            Live2DModelRepository().localModelFileURL(charaID: charaID, modelFileURL: fileURL) != nil
        }
    }
}
