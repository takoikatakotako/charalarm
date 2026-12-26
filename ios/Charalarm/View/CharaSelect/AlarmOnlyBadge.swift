import SwiftUI

/// 電話でお話しできない「アラーム専用」のキャラに付ける印 (#252)
struct AlarmOnlyBadge: View {
    var body: some View {
        Label(String(localized: "chara-alarm-only"), systemImage: "alarm.fill")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color(.tertiarySystemFill), in: Capsule())
            .accessibilityIdentifier("chara-alarm-only")
    }
}

#Preview {
    AlarmOnlyBadge()
}
