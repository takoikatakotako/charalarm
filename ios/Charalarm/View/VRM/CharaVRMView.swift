import SwiftUI

/// キャラの VRM を表示する。モデルは同梱のものか、ダウンロードしてキャッシュしたものを使う。
struct CharaVRMView: View {
    let charaID: String
    /// サーバの modelFileURL。ファイル名が同梱のものと同じなら、ダウンロードしない
    let modelFileURL: URL
    var framing: VRMWebView.Framing = .bust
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
                VRMWebView(
                    modelFileURL: localModelFileURL,
                    framing: framing,
                    settingsJSON: VRMSettingsStore.json(for: modelFileURL),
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
                localModelFileURL = try await VRMModelRepository().modelFileURL(charaID: charaID, modelFileURL: modelFileURL)
            } catch {
                // 見た目を切り替えて取りやめたときは、読み込めなかったことにしない
                guard !Task.isCancelled else { return }
                CharalarmLogger.error("Failed to prepare VRM, file: \(#file), line: \(#line)", error: error)
                fail()
            }
        }
    }

    private func fail() {
        failed = true
        onFailed()
    }
}
