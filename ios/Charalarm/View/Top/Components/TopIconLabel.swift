import SwiftUI

/// トップの右上に並べる丸いボタンの見た目（丸の中のアイコンと、下の短い名前）
struct TopIconLabel<Icon: View, Caption: View>: View {
    @ViewBuilder let icon: Icon
    @ViewBuilder let caption: Caption

    var body: some View {
        VStack(spacing: 3) {
            icon
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(.black.opacity(0.4), in: Circle())
            caption
                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .shadow(color: .black.opacity(0.8), radius: 1.5)
                .shadow(color: .black.opacity(0.5), radius: 4)
        }
        .frame(width: 58)
        .contentShape(Rectangle())
    }
}

extension TopIconLabel where Icon == Image, Caption == Text {
    init(systemImageName: String, title: String) {
        self.init {
            Image(systemName: systemImageName)
        } caption: {
            Text(title)
        }
    }
}

#Preview {
    TopIconLabel(systemImageName: "calendar", title: "予定")
        .padding()
        .background(.gray)
}
