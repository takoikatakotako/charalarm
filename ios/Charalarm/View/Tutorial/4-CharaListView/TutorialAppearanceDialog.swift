import SwiftUI

struct TutorialAppearanceDialog: View {
    let character: TutorialCharacter
    let onCancel: () -> Void
    let onConfirm: (CharaAppearanceKind) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AccessibilityFocusState private var titleFocused: Bool
    @State private var draft: CharaAppearanceKind

    init(character: TutorialCharacter, selection: CharaAppearanceKind, onCancel: @escaping () -> Void, onConfirm: @escaping (CharaAppearanceKind) -> Void) {
        self.character = character
        self.onCancel = onCancel
        self.onConfirm = onConfirm
        _draft = State(initialValue: selection)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.44)
                .ignoresSafeArea()
                .accessibilityHidden(true)

            ViewThatFits(in: .vertical) {
                panel
                ScrollView { panel }
            }
            .frame(maxWidth: 310)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onCancel)
        .onAppear { titleFocused = true }
    }

    private var panel: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return VStack(spacing: 12) {
            Text(String(localized: "tutorial-appearance-title \(character.name)"))
                .font(.headline)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("tutorial-appearance-dialog-title")
                .accessibilityFocused($titleFocused)

            layout {
                appearanceCard(.vrm)
                appearanceCard(.illustration)
            }

            Button(String(localized: "tutorial-confirm-appearance")) { onConfirm(draft) }
                .buttonStyle(.primary)
                .accessibilityIdentifier("tutorial-confirm-appearance")

            Button(String(localized: "common-cancel"), role: .cancel, action: onCancel)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(minHeight: 44)
                .accessibilityIdentifier("tutorial-cancel-appearance")
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .background(TutorialPalette.surface, in: RoundedRectangle(cornerRadius: 22))
        .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
    }

    private func appearanceCard(_ kind: CharaAppearanceKind) -> some View {
        let isSelected = kind == draft
        return Button {
            draft = kind
        } label: {
            VStack(spacing: 0) {
                TutorialPortrait(character: character, appearance: kind)
                    .frame(maxWidth: .infinity)
                    .frame(height: 112)
                    .background((kind == .vrm ? Color.brand : Color.orange).opacity(0.13))
                    .overlay(alignment: .topTrailing) {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(Color.brand, TutorialPalette.surface)
                                .padding(6)
                        }
                    }
                    .accessibilityHidden(true)

                Text(kind.displayName)
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 34)
            }
            .background(isSelected ? Color.brand.opacity(0.12) : Color.clear)
            .clipShape(.rect(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(isSelected ? Color.brand : .secondary.opacity(0.25), lineWidth: isSelected ? 2 : 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tutorial-appearance-card-\(kind.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
