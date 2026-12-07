import SwiftUI

struct TutorialPage<Content: View, Footer: View>: View {
    var step: Int?
    var onBack: (() -> Void)?
    var contentAlignment: Alignment = .center
    @ViewBuilder var content: () -> Content
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        VStack(spacing: 0) {
            if let step {
                TutorialProgressHeader(step: step, onBack: onBack)
            }

            GeometryReader { geometry in
                ScrollView {
                    content()
                        .frame(maxWidth: 480)
                        .frame(minHeight: geometry.size.height, alignment: contentAlignment)
                        .frame(maxWidth: .infinity)
                }
                .defaultScrollAnchor(.top)
            }

            footer()
                .frame(maxWidth: 480)
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
        }
        .background(TutorialPalette.background.ignoresSafeArea())
    }
}

struct TutorialProgressHeader: View {
    let step: Int
    let onBack: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            if let onBack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .background(.primary.opacity(0.07), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "tutorial-back"))
            } else {
                Color.clear.frame(width: 44, height: 44)
            }

            HStack(spacing: 5) {
                ForEach(1...7, id: \.self) { index in
                    Capsule()
                        .fill(index <= step ? Color.brand : Color.primary.opacity(0.15))
                        .frame(maxWidth: 22)
                        .frame(height: 3)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)

            Color.clear.frame(width: 44, height: 1)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 4)
    }
}

struct TutorialCharacterLabel: View {
    let character: TutorialCharacter

    var body: some View {
        HStack(spacing: 8) {
            TutorialPortrait(character: character)
                .frame(width: 34, height: 34)
                .background(Color.brand.opacity(0.13))
                .clipShape(Circle())
                .accessibilityHidden(true)

            Text(character.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.brand)
        }
    }
}

struct TutorialInformation<Accessory: View>: View {
    let character: TutorialCharacter
    let icon: String
    let title: String
    let message: String
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        VStack(spacing: 18) {
            TutorialCharacterLabel(character: character)
            Image(systemName: icon)
                .font(.title)
                .foregroundStyle(.brand)
                .frame(width: 68, height: 68)
                .background(Color.brand.opacity(0.12), in: RoundedRectangle(cornerRadius: 22))
                .accessibilityHidden(true)
            Text(title)
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
            accessory()
        }
        .multilineTextAlignment(.center)
        .padding(24)
    }
}

enum TutorialPalette {
    static let background = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor(red: 0.18, green: 0.16, blue: 0.14, alpha: 1)
        }
        return UIColor(red: 0.97, green: 0.94, blue: 0.89, alpha: 1)
    })

    static let surface = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor(red: 0.22, green: 0.20, blue: 0.17, alpha: 1)
        }
        return UIColor(red: 1, green: 0.98, blue: 0.95, alpha: 1)
    })
}
