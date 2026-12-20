import SwiftUI

struct LicenceView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        List {
            Section(header: Text(String(localized: "license-character"))) {
                Button {
                    if let url = URL(string: ZunZunProjectURLString) {
                        openURL(url)
                    }
                } label: {
                    Text("ずんだもん")
                }
                .buttonStyle(.plain)
            }

            Section(header: Text(String(localized: "license-software"))) {
                Button {
                    if let url = URL(string: VoiceVoxURLString) {
                        openURL(url)
                    }
                } label: {
                    Text("VOICEVOX:ずんだもん")
                }
                .buttonStyle(.plain)

                NavigationLink("chibi-tts / chibi-yomi") {
                    ChibiLicenceView()
                }
            }

            Section(header: Text(String(localized: "license-other"))) {
                Text(String(localized: "license-other-description"))
            }
        }
        .listStyle(.grouped)
    }
}

private struct ChibiLicenceView: View {
    private let licence = Bundle.main.url(forResource: "chibi-licenses", withExtension: "txt", subdirectory: "Resource")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    var body: some View {
        ScrollView {
            if let licence {
                Text(verbatim: licence)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
        }
        .navigationTitle("chibi-tts / chibi-yomi")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        LicenceView()
    }
}
