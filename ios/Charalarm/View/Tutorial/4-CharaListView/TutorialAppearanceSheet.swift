import SwiftUI

/// キャラの見た目（イラスト・Live2D・3D）を選ぶシート。動く見た目は、軽いプレビューの動画で見せる。
struct TutorialAppearanceSheet: View {
    let character: TutorialCharacter
    let onChoose: (CharaAppearanceKind) -> Void

    @State private var appearance: CharaAppearanceKind
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 選び直すときは前に選んだ見た目から、はじめてなら左端から見せる
    init(character: TutorialCharacter, initialAppearance: CharaAppearanceKind?, onChoose: @escaping (CharaAppearanceKind) -> Void) {
        self.character = character
        self.onChoose = onChoose
        _appearance = State(initialValue: initialAppearance ?? character.appearanceChoices.first ?? .illustration)
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text(String(localized: "tutorial-appearance-title \(character.name)"))
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .background(.primary.opacity(0.07), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "common-close"))
            }

            // 残りの高さいっぱいに出す。絵の大きさで高さが決まらないよう、重ねて置く
            Color.brand.opacity(0.14)
                .overlay(alignment: .bottom) {
                    picture(appearance, isPlaying: true)
                        .id(appearance)
                        .padding(.top, 12)
                }
                .clipShape(.rect(cornerRadius: 22))
                .accessibilityHidden(true)

            HStack(spacing: 10) {
                ForEach(character.appearanceChoices, id: \.self) { kind in
                    option(kind)
                }
            }

            Button(String(localized: "tutorial-confirm-appearance")) {
                onChoose(appearance)
                dismiss()
            }
            .buttonStyle(.primary)
            .accessibilityIdentifier("tutorial-confirm-appearance")
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 12)
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.fraction(0.82)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(32)
        .presentationBackground(TutorialPalette.surface)
    }

    private func option(_ kind: CharaAppearanceKind) -> some View {
        let isSelected = appearance == kind
        return Button {
            appearance = kind
        } label: {
            VStack(spacing: 8) {
                picture(kind, isPlaying: false)
                    .frame(maxWidth: .infinity)
                    .frame(height: 76)
                    .accessibilityHidden(true)
                Text(kind.displayName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isSelected ? Color.brand : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .padding(.top, 6)
            .padding(.bottom, 10)
            .background(isSelected ? Color.brand.opacity(0.14) : Color.primary.opacity(0.05))
            .clipShape(.rect(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(isSelected ? Color.brand : .primary.opacity(0.1), lineWidth: isSelected ? 2.5 : 1)
            }
            .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("tutorial-appearance-card-\(kind.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func picture(_ kind: CharaAppearanceKind, isPlaying: Bool) -> some View {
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
