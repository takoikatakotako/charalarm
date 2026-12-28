import SwiftUI

/// キャラの Live2D のモデルを表示する。モデルはダウンロードしてキャッシュしたものを使う。
struct CharaLive2DView: View {
    let charaID: String
    /// サーバの model3.json の URL
    let modelFileURL: URL
    var framing: VRMWebView.Framing = .bust
    /// ビューの下のほうで画面の外にはみ出している高さ。絵の下の端が、画面の中に見えないようにする
    var hiddenBottom: CGFloat = 0
    var expression: VRMExpression = .neutral
    /// 口パク。声を流しているあいだだけ入れる
    var mouthTrack: VRMMouthTrack?
    /// 初回読み込み中や読み込めなかったときに表示する立ち絵。
    var fallbackImage: Image?
    /// 読み込めて、画面に出たとき
    var onLoaded: () -> Void = {}
    /// 読み込めなかったとき。画面が立ち絵に切り替えるのに使う
    var onFailed: () -> Void = {}

    @State private var localModelFileURL: URL?
    @State private var isLoaded = false
    @State private var failed = false

    var body: some View {
        ZStack {
            if let localModelFileURL {
                Live2DWebView(
                    modelFileURL: localModelFileURL,
                    framing: framing,
                    hiddenBottom: hiddenBottom,
                    expression: expression,
                    mouthTrack: mouthTrack,
                    onLoaded: {
                        isLoaded = true
                        onLoaded()
                    },
                    onError: { _ in fail() }
                )
                .opacity(isLoaded ? 1 : 0)
            }

            if !isLoaded, let fallbackImage {
                fallbackImage.resizable().scaledToFit()
            } else if failed {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(Color.secondary)
            } else if !isLoaded {
                ProgressView()
            }
        }
        .task(id: modelFileURL) {
            do {
                localModelFileURL = try await Live2DModelRepository().modelFileURL(charaID: charaID, modelFileURL: modelFileURL)
            } catch {
                // 見た目を切り替えて取りやめたときは、読み込めなかったことにしない
                guard !Task.isCancelled else { return }
                CharalarmLogger.error("Failed to prepare Live2D, file: \(#file), line: \(#line)", error: error)
                fail()
            }
        }
    }

    private func fail() {
        failed = true
        onFailed()
    }
}

/// キャラの動くモデル（3D か Live2D）を表示する。
struct CharaModelView: View {
    let charaID: String
    let model: CharaModel
    var framing: VRMWebView.Framing = .bust
    /// ビューの下のほうで画面の外にはみ出している高さ。Live2D で、絵の下の端が、画面の中に見えないようにする
    var hiddenBottom: CGFloat = 0
    var expression: VRMExpression = .neutral
    var mouthTrack: VRMMouthTrack?
    var fallbackImage: Image?
    /// 読み込めて、画面に出たとき
    var onLoaded: () -> Void = {}
    /// 読み込めなかったとき。画面が立ち絵に切り替えるのに使う
    var onFailed: () -> Void = {}

    var body: some View {
        switch model {
        case .vrm(let modelFileURL):
            CharaVRMView(charaID: charaID, modelFileURL: modelFileURL, framing: framing, expression: expression,
                         mouthTrack: mouthTrack, fallbackImage: fallbackImage, onLoaded: onLoaded, onFailed: onFailed)
        case .live2D(let modelFileURL):
            CharaLive2DView(charaID: charaID, modelFileURL: modelFileURL, framing: framing, hiddenBottom: hiddenBottom, expression: expression,
                            mouthTrack: mouthTrack, fallbackImage: fallbackImage, onLoaded: onLoaded, onFailed: onFailed)
        }
    }
}
