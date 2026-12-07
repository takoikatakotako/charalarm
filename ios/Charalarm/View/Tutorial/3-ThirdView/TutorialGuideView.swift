import SwiftUI

struct TutorialGuideView: View {
    let character: TutorialCharacter
    @Binding var weatherRegion: WeatherRegion?
    @Binding var mentionNews: Bool
    let onBack: () -> Void
    let onContinue: () -> Void

    var body: some View {
        TutorialPage(step: 5, onBack: onBack, contentAlignment: .top) {
            VStack(alignment: .leading, spacing: 14) {
                TutorialCharacterLabel(character: character)
                Text(String(localized: "tutorial-alarm-title"))
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(String(localized: "tutorial-alarm-message"))
                    .foregroundStyle(.secondary)
                AlarmListRow(delegate: ExampleAlarm(), alarm: exampleAlarm)
                    .allowsHitTesting(false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(String(localized: "tutorial-alarm-example-accessibility"))

                Text(String(localized: "tutorial-topics-title"))
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                topics
                Text(String(localized: "tutorial-topics-footer"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        } footer: {
            Button(String(localized: "common-next"), action: onContinue)
                .buttonStyle(.primary)
                .accessibilityIdentifier("tutorial-guide-next")
        }
    }

    private var exampleAlarm: Alarm {
        var alarm = AlarmListViewState().createNewAlarm()
        alarm.name = String(localized: "tutorial-alarm-example")
        alarm.hour = 7
        alarm.minute = 0
        alarm.saturday = false
        alarm.sunday = false
        return alarm
    }

    private var topics: some View {
        VStack(alignment: .leading, spacing: 0) {
            topic(icon: "cloud.sun", title: String(localized: "tutorial-topic-weather"), detail: String(localized: "tutorial-topic-weather-detail")) {
                if character.supportsConversation {
                    Picker(String(localized: "config-weather-region"), selection: $weatherRegion) {
                        Text(String(localized: "config-weather-region-none")).tag(WeatherRegion?.none)
                        ForEach(WeatherRegion.all) { region in
                            Text(region.displayName).tag(WeatherRegion?.some(region))
                        }
                    }
                    .labelsHidden()
                    .accessibilityIdentifier("tutorial-weather-region")
                }
            }
            Divider()
            topic(icon: "calendar", title: String(localized: "tutorial-topic-calendar"), detail: String(localized: "tutorial-topic-calendar-detail")) {
                EmptyView()
            }
            Divider()
            topic(icon: "newspaper", title: String(localized: "tutorial-topic-news"), detail: String(localized: "tutorial-topic-news-detail")) {
                if character.supportsConversation {
                    Toggle(String(localized: "config-mention-news-on-call"), isOn: $mentionNews)
                        .labelsHidden()
                        .tint(.brand)
                        .accessibilityIdentifier("tutorial-mention-news")
                }
            }
        }
        .padding(.horizontal, 12)
        .background(TutorialPalette.surface, in: RoundedRectangle(cornerRadius: 16))
    }

    private func topic<Accessory: View>(icon: String, title: String, detail: String, @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(.brand)
                .frame(width: 28, height: 28)
                .background(Color.brand.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.bold())
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            accessory()
        }
        .padding(.vertical, 10)
    }

    private struct ExampleAlarm: AlarmListRowDelegate {
        func updateAlarmEnable(alarmId: UUID, isEnable: Bool) {}
    }
}
