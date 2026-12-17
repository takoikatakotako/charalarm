import SwiftUI

/// トップの右上に出す今日の天気（天気の絵と、降りそうな日は降水確率）。押すと地域を選べる。
/// WeatherKit の利用条件にしたがい、Apple Weather の表記を出し、メニューにデータ提供元のページを置く
struct TopWeatherMenu: View {
    let weather: TodayWeather?
    let region: WeatherRegion?
    let onSelectRegion: (WeatherRegion?) -> Void

    private static let legalAttributionURL = URL(string: "https://weatherkit.apple.com/legal-attribution.html")!

    var body: some View {
        Menu {
            Picker(String(localized: "config-weather-region"), selection: Binding(get: { region }, set: onSelectRegion)) {
                Text(String(localized: "config-weather-region-none")).tag(WeatherRegion?.none)
                ForEach(WeatherRegion.all) { region in
                    Text(region.displayName).tag(WeatherRegion?.some(region))
                }
            }
            .pickerStyle(.menu)
            if weather != nil {
                Link(String(localized: "config-weather-data-sources"), destination: Self.legalAttributionURL)
            }
        } label: {
            if let weather {
                weatherLabel(weather)
            } else {
                TopIconLabel(systemImageName: "cloud.sun.fill", title: region?.displayName ?? String(localized: "top-weather"))
            }
        }
    }

    private func weatherLabel(_ weather: TodayWeather) -> some View {
        TopIconLabel {
            VStack(spacing: 0) {
                Image(systemName: weather.symbolName)
                    .symbolRenderingMode(.multicolor)
                if let percent = weather.notablePrecipitationPercent {
                    Text(verbatim: "\(percent)%")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
            }
        } caption: {
            Text(verbatim: "\u{F8FF} Weather")
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(region?.displayName ?? "") \(weather.notablePrecipitationPercent.map { "☂ \($0)%" } ?? ""), Apple Weather"))
    }
}
