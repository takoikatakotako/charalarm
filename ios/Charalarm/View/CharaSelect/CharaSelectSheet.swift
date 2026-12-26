import StoreKit
import SwiftUI

/// キャラの紹介と見た目（イラスト・Live2D・3D）を見て、選ぶシート。動く見た目は、軽いプレビューの動画で見せる。
struct CharaSelectSheet: View {
    /// どこから開いたか
    enum Usage {
        case tutorial
        /// ホームのキャラ選び。今ホームに出ているキャラなら、その見た目も渡す
        case home(isCurrent: Bool, currentAppearance: CharaAppearanceKind?)
    }

    let character: TutorialCharacter
    let usage: Usage
    /// 選べる見た目が一つだけのキャラでは nil を渡す
    let onChoose: (CharaAppearanceKind?) -> Void

    @State private var appearance: CharaAppearanceKind
    @State private var showsIntroductionCall = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 選び直すときは前に選んだ見た目から、はじめてなら左端から見せる
    init(character: TutorialCharacter, initialAppearance: CharaAppearanceKind?, usage: Usage, onChoose: @escaping (CharaAppearanceKind?) -> Void) {
        self.character = character
        self.usage = usage
        self.onChoose = onChoose
        _appearance = State(initialValue: initialAppearance ?? character.appearanceChoices.first ?? .illustration)
    }

    private var chosenAppearance: CharaAppearanceKind? {
        character.offersAppearanceChoice ? appearance : nil
    }

    private var isOnHome: Bool {
        guard case .home(isCurrent: true, let currentAppearance) = usage else { return false }
        return chosenAppearance == currentAppearance
    }

    private var confirmTitle: String {
        if isOnHome { return String(localized: "chara-select-current") }
        if case .home(isCurrent: true, _) = usage { return String(localized: "chara-select-use-look") }
        return String(localized: "profile-select")
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text(character.name)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                CharaSelectCloseButton { dismiss() }
            }
            .padding(.horizontal, 20)

            ScrollView {
                VStack(spacing: 14) {
                    Color.brand.opacity(0.14)
                        .frame(height: 232)
                        .overlay(alignment: .bottom) {
                            picture(appearance, isPlaying: true)
                                .id(appearance)
                                .padding(.top, 12)
                        }
                        .clipShape(.rect(cornerRadius: 22))
                        .accessibilityHidden(true)

                    if character.offersAppearanceChoice {
                        HStack(spacing: 10) {
                            ForEach(character.appearanceChoices, id: \.self) { kind in
                                option(kind)
                            }
                        }
                    }

                    if let chara = character.chara {
                        profile(chara)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 4)
            }
            .scrollBounceBehavior(.basedOnSize)

            actions
                .padding(.horizontal, 20)
        }
        .padding(.top, 24)
        .padding(.bottom, 12)
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.fraction(0.92)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(32)
        .presentationBackground(TutorialPalette.surface)
        .sheet(isPresented: $showsIntroductionCall, onDismiss: { requestReview() }) {
            CallView(viewState: CallViewState(charaDomain: character.id, charaName: character.name))
        }
    }

    private var actions: some View {
        // 文字を大きくしていて横に並ばないときは、縦に積む
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            // オンボーディングではこのあとお試しの電話があるので、紹介の電話は出さない
            if case .home = usage {
                Button {
                    showsIntroductionCall = true
                } label: {
                    Label(String(localized: "profile-listen-call"), systemImage: "phone.fill")
                        .font(.headline)
                        .foregroundStyle(.brand)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 52)
                        .background(Color.brand.opacity(0.14), in: Capsule())
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
            }

            Button(confirmTitle) {
                onChoose(chosenAppearance)
                dismiss()
            }
            .buttonStyle(.primary)
            .disabled(isOnHome)
            .accessibilityIdentifier("chara-select-confirm")
        }
    }

    private func profile(_ chara: Chara) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // アラーム専用のキャラは、電話でお話しできないことを先に伝える (#252)
            if !chara.supportsConversation {
                VStack(alignment: .leading, spacing: 6) {
                    AlarmOnlyBadge()
                    Text(String(localized: "chara-alarm-only-description"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Text(chara.description)
                .font(.subheadline)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 0) {
                ForEach(chara.profiles, id: \.self) { profile in
                    HStack(spacing: 12) {
                        Text(profile.title)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        Link(destination: profile.url) {
                            HStack(spacing: 4) {
                                Text(profile.name)
                                    .multilineTextAlignment(.trailing)
                                Image(systemName: "arrow.up.right")
                                    .font(.caption)
                            }
                            .fontWeight(.semibold)
                            .foregroundStyle(.brand)
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                        }
                    }
                    .font(.subheadline)
                    .overlay(alignment: .top) { Divider() }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        .accessibilityIdentifier("chara-appearance-\(kind.rawValue)")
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

/// 丸い閉じるボタン
struct CharaSelectCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(.primary.opacity(0.07), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "common-close"))
    }
}
