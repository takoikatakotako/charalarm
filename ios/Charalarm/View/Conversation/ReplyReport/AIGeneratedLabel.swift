import SwiftUI

/// キャラの返事と声は AI が作ったものだと伝える小さな表示 (#378)
struct AIGeneratedLabel: View {
    var body: some View {
        Label(String(localized: "conversation-ai-generated"), systemImage: "sparkles")
            .font(.caption2)
            .accessibilityIdentifier("conversation-ai-generated")
    }
}

#Preview {
    AIGeneratedLabel()
}
