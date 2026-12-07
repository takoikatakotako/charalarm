import SwiftUI

struct TutorialIntroductionView: View {
    let onContinue: () -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var headlineSize = 38.0

    var body: some View {
        TutorialPage {
            VStack(spacing: 16) {
                Text(String(localized: "tutorial-introduction-headline"))
                    .font(.system(size: headlineSize, weight: .black))
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 10)

                Text(String(localized: "tutorial-introduction-message"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                TutorialWelcomeArtwork()
                    .padding(.top, 6)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .padding(.bottom, 4)
        } footer: {
            Button(String(localized: "tutorial-choose-character"), action: onContinue)
                .buttonStyle(.primary)
                .accessibilityIdentifier("tutorial-start")
        }
    }
}

private struct TutorialWelcomeArtwork: View {
    private enum Speaker: String, CaseIterable {
        case shiori = "com.charalarm.shiori"
        case yui = "com.charalarm.yui"
        case zundamon = "jp.zunko.zundamon"

        var name: String {
            switch self {
            case .shiori: String(localized: "app-icon-shiori-name")
            case .yui: String(localized: "tutorial-yui-name")
            case .zundamon: String(localized: "tutorial-character-zundamon")
            }
        }

        var line: String {
            switch self {
            case .shiori: String(localized: "tutorial-introduction-shiori")
            case .yui: String(localized: "tutorial-introduction-yui")
            case .zundamon: String(localized: "tutorial-introduction-zundamon")
            }
        }

        var x: CGFloat {
            switch self {
            case .shiori: 0.18
            case .yui: 0.50
            case .zundamon: 0.84
            }
        }

        var bubbleHeight: CGFloat { self == .yui ? 0.10 : 0.23 }
        var tilt: Double {
            switch self {
            case .shiori: -6
            case .yui: -2
            case .zundamon: 6
            }
        }
    }

    private let ink = Color(red: 0.14, green: 0.23, blue: 0.16)

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geometry in
                let size = geometry.size
                ZStack {
                    LinearGradient(
                        stops: [
                            .init(color: Color(red: 0.80, green: 0.75, blue: 0.91), location: 0),
                            .init(color: Color(red: 0.66, green: 0.85, blue: 0.77), location: 0.48),
                            .init(color: Color(red: 0.78, green: 0.90, blue: 0.53), location: 1)
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )

                    Canvas { context, canvas in
                        for x in stride(from: 4.0, to: canvas.width, by: 6.5) {
                            for y in stride(from: 4.0, to: canvas.height, by: 6.5) {
                                let dot = CGRect(x: x, y: y, width: 1.8, height: 1.8)
                                context.fill(Path(ellipseIn: dot), with: .color(ink.opacity(0.18)))
                            }
                        }
                    }

                    portrait(.shiori, width: size.width * 0.61, height: size.height * 0.71, bottom: size.height, x: size.width * 0.20)
                    portrait(.zundamon, width: size.width * 0.54, height: size.height * 0.72, bottom: size.height + 7, x: size.width * 0.86)
                    portrait(.yui, width: size.width * 0.65, height: size.height * 0.77, bottom: size.height + 13, x: size.width * 0.50)

                    ForEach(Speaker.allCases, id: \.self) { speaker in
                        bubble(speaker)
                            .frame(maxWidth: size.width * (speaker == .yui ? 0.50 : 0.33))
                            .rotationEffect(.degrees(speaker.tilt))
                            .position(x: size.width * speaker.x, y: size.height * speaker.bubbleHeight)
                    }
                }
                .clipShape(.rect(cornerRadius: 16))
                .overlay {
                    RoundedRectangle(cornerRadius: 16).strokeBorder(ink, lineWidth: 2)
                }
                .shadow(color: ink, radius: 0, x: 3, y: 4)
            }
            .aspectRatio(0.87, contentMode: .fit)

            HStack(spacing: 4) {
                ForEach(Speaker.allCases, id: \.self) { speaker in
                    Text(speaker.name)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Speaker.allCases.map { "\($0.name): \($0.line.replacingOccurrences(of: "\n", with: " "))" }.joined(separator: " "))
    }

    private func portrait(_ speaker: Speaker, width: CGFloat, height: CGFloat, bottom: CGFloat, x: CGFloat) -> some View {
        TutorialPortrait.bundledArt(charaID: speaker.rawValue)?
            .resizable()
            .scaledToFit()
            .frame(width: width, height: height, alignment: .bottom)
            .position(x: x, y: bottom - height / 2)
    }

    private func bubble(_ speaker: Speaker) -> some View {
        let fill = Color(red: 0.98, green: 1, blue: 0.93)
        return Text(speaker.line)
            .font(.system(.caption, weight: .heavy))
            .foregroundStyle(ink)
            .lineLimit(3)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background {
                RoundedRectangle(cornerRadius: 12).fill(fill)
                    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(ink, lineWidth: 1.5) }
                    .shadow(color: ink, radius: 0, x: 2, y: 2)
            }
            .background(alignment: .bottom) {
                Rectangle()
                    .fill(fill)
                    .overlay { Rectangle().strokeBorder(ink, lineWidth: 1.5) }
                    .frame(width: 9, height: 9)
                    .rotationEffect(.degrees(45))
                    .offset(y: 3)
            }
    }
}
