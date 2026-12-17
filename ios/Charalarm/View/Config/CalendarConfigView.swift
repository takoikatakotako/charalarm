import SwiftUI

/// 設定の「カレンダー」。今日の予定を会話や電話で使うかと、使うカレンダー
struct CalendarConfigView: View {
    var viewState: ConfigViewState

    var body: some View {
        Form {
            Section {
                Toggle(String(localized: "config-use-calendar"), isOn: Binding(
                    get: { viewState.useCalendarInConversation },
                    set: { viewState.setUseCalendarInConversation($0) }
                ))
            } footer: {
                Text(String(localized: "config-use-calendar-footer"))
            }

            Section {
                Toggle(String(localized: "config-mention-schedule-on-call"), isOn: Binding(
                    get: { viewState.mentionScheduleOnCall },
                    set: { viewState.setMentionScheduleOnCall($0) }
                ))
            } footer: {
                Text(String(localized: "config-mention-schedule-on-call-footer"))
            }

            Section {
                NavigationLink(String(localized: "calendar-selection-title")) {
                    CalendarSelectionView()
                }
            }
        }
        .navigationTitle(String(localized: "config-calendar"))
        .navigationBarTitleDisplayMode(.inline)
        // 使うカレンダーの画面で同意して戻ってきたとき、スイッチを出し直す
        .onAppear {
            viewState.reloadCalendarSettings()
        }
    }
}

#Preview {
    NavigationStack {
        CalendarConfigView(viewState: ConfigViewState())
    }
}
