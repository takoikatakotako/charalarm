import SwiftUI

/// タップで流したセリフの枠
struct TopDialogueBox: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(.callout, design: .rounded).weight(.medium))
            .lineSpacing(4)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(.white.opacity(0.35), lineWidth: 1)
            }
    }
}

#Preview {
    TopDialogueBox(text: "朝の光って、なんだかほっとするね。")
        .padding()
        .background(.gray)
}
