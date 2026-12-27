import SwiftUI

/// キャラの見た目の絵。動く見た目は、軽いプレビューの動画で見せる。
struct CharaAppearancePicture: View {
    let character: TutorialCharacter
    let kind: CharaAppearanceKind
    /// false なら最初のコマで止めておく（小さい選択肢の絵）
    let isPlaying: Bool

    var body: some View {
        if let model = character.model(appearance: kind) {
            // 同梱の絵は 3D のものだけ。違う見た目の絵は代わりに見せない
            let bundledArt = kind == .vrm ? TutorialPortrait.bundledArt(charaID: character.id, appearance: .vrm) : nil
            // 中身の縦横比に左右されないよう、先に正方形の枠を決めて下端にそろえる
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay(alignment: .bottom) {
                    CharaModelPreviewView(model: model, isPlaying: isPlaying) {
                        if let bundledArt {
                            bundledArt.resizable().scaledToFit()
                        } else {
                            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    } failure: {
                        if let bundledArt {
                            bundledArt.resizable().scaledToFit()
                        } else {
                            ModelPreviewErrorView(isCompact: !isPlaying)
                        }
                    }
                }
        } else {
            TutorialPortrait(character: character, useIllustration: true, usePortrait: true)
        }
    }
}
