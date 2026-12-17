import SwiftUI

/// トップの下に並べる大きなボタン（アラーム・電話）の見た目
struct TopMainButtonLabel: View {
    let systemImageName: String
    let title: String
    /// 右上に出す短い文字（おしゃべりの残り）
    var badge: String?
    /// いちばん使ってほしいボタン（電話）に色を付ける
    var isProminent = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImageName)
                .font(.system(size: 20, weight: .bold))
            Text(title)
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(isProminent ? Color.white : Color.black.opacity(0.8))
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .frame(height: 62)
        .background(isProminent ? Color.brand : Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.white.opacity(0.7), lineWidth: 2)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
        .overlay(alignment: .topTrailing) {
            if let badge {
                Text(badge)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color(red: 0.8, green: 0.36, blue: 0), in: Capsule())
                    .offset(x: 2, y: -12)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(badge ?? "")
    }
}

#Preview {
    HStack(spacing: 12) {
        TopMainButtonLabel(systemImageName: "alarm.fill", title: "アラーム")
        TopMainButtonLabel(systemImageName: "phone.fill", title: "電話", badge: "あと3回", isProminent: true)
    }
    .padding()
    .background(.gray)
}
