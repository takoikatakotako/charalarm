import SwiftUI

/// 設定の 1 行の見た目（アイコンと名前、右に今の値）
struct ConfigRow: View {
    /// 行を押したときの動きに合わせた、右端の印
    enum Accessory {
        /// 印なし（NavigationLink は自分で印を出す）
        case none
        /// シートや全画面で開く
        case disclosure
        /// アプリの外で開く
        case external
    }

    let systemImageName: String
    let title: String
    var value: String?
    var accessory: Accessory = .none

    var body: some View {
        HStack(spacing: 8) {
            Label {
                Text(title)
                    .foregroundStyle(Color.primary)
            } icon: {
                Image(systemName: systemImageName)
                    .foregroundStyle(Color.brand)
            }
            Spacer(minLength: 8)
            if let value {
                Text(value)
                    .foregroundStyle(Color(.secondaryLabel))
                    .lineLimit(1)
            }
            switch accessory {
            case .none:
                EmptyView()
            case .disclosure:
                accessoryImage("chevron.right")
            case .external:
                accessoryImage("arrow.up.right")
            }
        }
        .contentShape(Rectangle())
    }

    private func accessoryImage(_ name: String) -> some View {
        Image(systemName: name)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color(.tertiaryLabel))
            .accessibilityHidden(true)
    }
}
