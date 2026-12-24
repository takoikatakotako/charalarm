import SwiftUI

/// 「今日の予定」の画面。今日の時間割を大きく出し、右下でキャラが読み上げる
struct TodayScheduleView: View {
    let viewState: ConversationViewState
    @State private var showingCalendarSelection = false
    /// 読み込めなかった 3D・Live2D。そのあいだは立ち絵を出す
    @State private var failedModel: CharaModel?
    /// 報告するキャラの返事（#378）
    @State private var reportTarget: ReplyReportTarget?

    var body: some View {
        VStack(spacing: 0) {
            header

            if let events = viewState.todayEvents {
                TodayTimelineView(events: events)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color(.systemBackground))
        // キャラは画面の下の端まで。話していることとボタンは、キャラの左に（キャラは動かさない）
        .overlay(alignment: .bottomTrailing) {
            charaView
                .frame(width: 150, height: 230)
                .allowsHitTesting(false)
                .ignoresSafeArea(edges: .bottom)
        }
        .overlay(alignment: .bottomLeading) {
            speechPanel
        }
        .onAppear {
            // キャラの準備を待たずに、予定は先に出す
            if viewState.todayEvents == nil {
                viewState.reloadTodayEvents()
            }
        }
        .sheet(item: $reportTarget) { target in
            ReplyReportView(target: target)
        }
        .sheet(isPresented: $showingCalendarSelection, onDismiss: {
            viewState.reloadTodayEvents()
        }) {
            NavigationStack {
                CalendarSelectionView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(String(localized: "common-close")) {
                                showingCalendarSelection = false
                            }
                        }
                    }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "today-schedule-title"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.brand)
                Text(Date.now.formatted(.dateTime.month().day().weekday(.wide)))
                    .font(.title2.bold())
                AIGeneratedLabel()
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                showingCalendarSelection = true
            } label: {
                Image(systemName: "calendar.badge.checkmark")
                    .font(.title3)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(String(localized: "calendar-selection-title"))
            if let target = viewState.reportTarget {
                Button {
                    reportTarget = target
                } label: {
                    Image(systemName: "flag")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(String(localized: "conversation-report"))
            }
            Button {
                viewState.endButtonTapped()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
                    .background(Color(.secondarySystemBackground), in: Circle())
            }
            .accessibilityLabel(String(localized: "common-close"))
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    /// キャラの左に出す、話していることと再生・停止ボタン
    private var speechPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !viewState.text.isEmpty {
                // 予定を読み上げるセリフは長く、キャラの左の狭い幅では何行にもなる。最後まで読めるよう行数で切らず、
                // 予定の一覧を隠しすぎないよう高さを抑えて、入りきらなければ中をスクロールする
                ViewThatFits(in: .vertical) {
                    speechText
                    ScrollView {
                        speechText
                    }
                }
                .frame(maxHeight: Self.speechMaxHeight)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
            }
            HStack(spacing: 10) {
                playStopButton
                if !viewState.isStopped {
                    Text(ConversationView.statusLabel(viewState.status))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.regularMaterial, in: Capsule())
                }
            }
        }
        .padding(.leading, 16)
        // キャラの幅だけ右を空ける
        .padding(.trailing, 150)
        .padding(.bottom, 8)
    }

    /// セリフの吹き出しの高さの上限。これより長いセリフは中をスクロールする
    private static let speechMaxHeight: CGFloat = 220

    private var speechText: some View {
        Text(viewState.text)
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 話しているあいだは停止、止まっていれば再生（もう一度読んでもらう）
    private var playStopButton: some View {
        Button {
            if viewState.isStopped {
                viewState.replayTodaySchedule()
            } else {
                viewState.stopSpeaking()
            }
        } label: {
            Image(systemName: viewState.isStopped ? "play.fill" : "stop.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(Color.brand, in: Circle())
                .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
        }
        .accessibilityLabel(viewState.isStopped ? String(localized: "today-schedule-replay") : String(localized: "today-schedule-stop"))
    }

    @ViewBuilder
    private var charaView: some View {
        if let charaModel = viewState.charaModel, charaModel != failedModel {
            CharaModelView(charaID: viewState.charaID, model: charaModel, framing: .bust, expression: viewState.expression, mouthTrack: viewState.mouthTrack,
                           onFailed: { failedModel = charaModel })
        } else if let charaImage = viewState.charaImage {
            // 立ち絵は全身なので、上のほう（顔から胸）を出す
            Image(uiImage: charaImage)
                .resizable()
                .scaledToFill()
                .frame(width: 150, height: 230 * 2, alignment: .top)
                .frame(width: 150, height: 230, alignment: .top)
                .clipped()
        }
    }
}

/// 1日の時間割。時刻の目盛りに予定を並べ、今の時刻に線を引く
struct TodayTimelineView: View {
    let events: [TodayEvent]

    private let hourHeight: CGFloat = 56
    private let labelWidth: CGFloat = 48
    /// 短い予定でも、名前が 2 行は入るよう縦に伸ばす高さ
    private let minEventHeight: CGFloat = 44
    /// これより高い予定は、名前の下に時刻も出す
    private let timeVisibleHeight: CGFloat = 56
    /// 押した予定。名前の全文・時刻・カレンダーを見せる
    @State private var selectedEvent: TodayEvent?
    /// 右下のキャラに最後の予定が隠れないよう、下に空けておく
    private let bottomSpace: CGFloat = 200

    var body: some View {
        let allDayEvents = events.filter(\.isAllDay)
        let timedEvents = events.filter { !$0.isAllDay }

        VStack(spacing: 0) {
            if !allDayEvents.isEmpty {
                allDaySection(allDayEvents)
            }
            if events.isEmpty {
                Text(String(localized: "today-schedule-empty"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
            }
            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    TimelineView(.everyMinute) { context in
                        grid(timedEvents: timedEvents, now: context.date)
                    }
                    .padding(.bottom, bottomSpace)
                }
                .onAppear {
                    proxy.scrollTo(firstVisibleHour(timedEvents: timedEvents), anchor: .top)
                }
            }
        }
        .sheet(item: $selectedEvent) { event in
            EventDetailView(event: event)
                .presentationDetents([.medium])
        }
    }

    private func allDaySection(_ allDayEvents: [TodayEvent]) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(String(localized: "today-schedule-all-day"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: labelWidth, alignment: .trailing)
                .padding(.top, 6)
            VStack(spacing: 4) {
                ForEach(allDayEvents) { event in
                    // 名前が長ければ 3 行まで縦に伸ばす
                    Button {
                        selectedEvent = event
                    } label: {
                        EventBlock(event: event, showsTime: false, titleLineLimit: 3)
                            .frame(minHeight: 26)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func grid(timedEvents: [TodayEvent], now: Date) -> some View {
        let dayStart = Calendar.current.startOfDay(for: now)
        return ZStack(alignment: .topLeading) {
            // 時刻の目盛り
            VStack(spacing: 0) {
                ForEach(0..<24, id: \.self) { hour in
                    HStack(alignment: .top, spacing: 8) {
                        Text(hourLabel(hour, dayStart: dayStart))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: labelWidth, alignment: .trailing)
                            .offset(y: -6)
                        Rectangle()
                            .fill(Color(.separator))
                            .frame(height: 0.5)
                    }
                    .frame(height: hourHeight, alignment: .top)
                    .id(hour)
                }
            }

            // 予定
            GeometryReader { geometry in
                let columnsWidth = geometry.size.width - labelWidth - 8
                ForEach(layout(timedEvents, dayStart: dayStart)) { item in
                    let width = columnsWidth / CGFloat(item.columnCount)
                    Button {
                        selectedEvent = item.event
                    } label: {
                        // 名前は枠に入るだけ何行でも出す
                        EventBlock(event: item.event, showsTime: item.height >= timeVisibleHeight, titleLineLimit: nil)
                            .frame(width: width - 2, height: item.height)
                    }
                    .buttonStyle(.plain)
                    .offset(x: labelWidth + 8 + width * CGFloat(item.column), y: item.top)
                }
            }

            // 今の時刻
            nowLine(now: now, dayStart: dayStart)
        }
        .frame(height: hourHeight * 24)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private func nowLine(now: Date, dayStart: Date) -> some View {
        HStack(spacing: 0) {
            Circle()
                .fill(Color.red)
                .frame(width: 8, height: 8)
            Rectangle()
                .fill(Color.red)
                .frame(height: 1.5)
        }
        .padding(.leading, labelWidth + 4)
        .offset(y: y(of: now, dayStart: dayStart) - 4)
        .accessibilityHidden(true)
    }

    private func hourLabel(_ hour: Int, dayStart: Date) -> String {
        let date = Calendar.current.date(byAdding: .hour, value: hour, to: dayStart) ?? dayStart
        return date.formatted(.dateTime.hour())
    }

    private func y(of date: Date, dayStart: Date) -> CGFloat {
        let minutes = min(max(date.timeIntervalSince(dayStart) / 60, 0), 24 * 60)
        return CGFloat(minutes / 60) * hourHeight
    }

    /// はじめに見せる時刻。最初の予定か今の少し前
    private func firstVisibleHour(timedEvents: [TodayEvent]) -> Int {
        let calendar = Calendar.current
        let nowHour = calendar.component(.hour, from: .now)
        let firstEventHour = timedEvents.first.map { calendar.component(.hour, from: $0.start) } ?? nowHour
        return max(min(firstEventHour, nowHour) - 1, 0)
    }

    /// 重なる予定を横に並べる。短い予定は名前が入るよう縦に伸ばし、伸ばした分も重なりとして扱う（上に重ねて隠さない）
    private func layout(_ events: [TodayEvent], dayStart: Date) -> [TimelineItem] {
        var items: [TimelineItem] = []
        var cluster: [TimelineItem] = []
        var clusterEnd = Date.distantPast
        var columnEnds: [Date] = []

        func flush() {
            let count = max(columnEnds.count, 1)
            items += cluster.map { item in
                var item = item
                item.columnCount = count
                return item
            }
            cluster = []
            columnEnds = []
        }

        for event in events.sorted(by: { $0.start < $1.start }) {
            if event.start >= clusterEnd {
                flush()
            }
            let top = y(of: event.start, dayStart: dayStart)
            let height = max(y(of: event.end, dayStart: dayStart) - top, minEventHeight)
            // 画面の上で終わる時刻（縦に伸ばした分を含む）
            let visibleEnd = max(event.end, event.start.addingTimeInterval(TimeInterval(height / hourHeight * 3600)))
            let column = columnEnds.firstIndex { $0 <= event.start } ?? columnEnds.count
            if column == columnEnds.count {
                columnEnds.append(visibleEnd)
            } else {
                columnEnds[column] = visibleEnd
            }
            clusterEnd = max(clusterEnd, visibleEnd)
            cluster.append(TimelineItem(event: event, top: top, height: height, column: column, columnCount: 1))
        }
        flush()
        return items
    }
}

private struct TimelineItem: Identifiable {
    let event: TodayEvent
    let top: CGFloat
    let height: CGFloat
    let column: Int
    var columnCount: Int

    var id: String { event.id }
}

/// 時間割の予定ひとつ。カレンダーの色で塗る
private struct EventBlock: View {
    let event: TodayEvent
    let showsTime: Bool
    /// 名前の行数の上限。nil なら枠に入るだけ出す
    let titleLineLimit: Int?

    var body: some View {
        // 長い予定でも、タイトルと時刻は上に出す（Google カレンダーと同じ）
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(event.calendarColor)
                .frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(titleLineLimit)
                if showsTime {
                    Text(timeText)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(event.calendarColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(timeText) \(event.title)")
    }

    private var timeText: String {
        event.timeText
    }
}

/// 押した予定の詳しい中身。枠に入りきらない長い名前も、ここで全部読める
private struct EventDetailView: View {
    let event: TodayEvent
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(event.title)
                        .font(.title3.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                    Label(event.timeText, systemImage: "clock")
                        .foregroundStyle(.secondary)
                    if !event.calendarTitle.isEmpty {
                        Label {
                            Text(event.calendarTitle)
                        } icon: {
                            Circle()
                                .fill(event.calendarColor)
                                .frame(width: 10, height: 10)
                        }
                        .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "common-close")) {
                        dismiss()
                    }
                }
            }
        }
    }
}

private extension TodayEvent {
    /// 予定の時刻（終日なら「終日」）
    var timeText: String {
        if isAllDay {
            return String(localized: "today-schedule-all-day")
        }
        let format = Date.FormatStyle(date: .omitted, time: .shortened)
        return "\(start.formatted(format))–\(end.formatted(format))"
    }
}

#Preview {
    let start = Calendar.current.startOfDay(for: .now)
    TodayTimelineView(events: [
        TodayEvent(id: "a", title: "誕生日", start: start, end: start, isAllDay: true, calendarTitle: "家族", calendarColor: .orange),
        TodayEvent(id: "b", title: "定例ミーティング", start: start.addingTimeInterval(9 * 3600), end: start.addingTimeInterval(10 * 3600),
                   isAllDay: false, calendarTitle: "仕事", calendarColor: .blue),
        TodayEvent(id: "c", title: "1on1", start: start.addingTimeInterval(9.5 * 3600), end: start.addingTimeInterval(10.5 * 3600),
                   isAllDay: false, calendarTitle: "仕事", calendarColor: .green),
        TodayEvent(id: "e", title: "とても長い名前の予定（プロジェクトの振り返りと来期の計画のすり合わせ）", start: start.addingTimeInterval(11 * 3600),
                   end: start.addingTimeInterval(11.5 * 3600), isAllDay: false, calendarTitle: "仕事", calendarColor: .purple),
        TodayEvent(id: "d", title: "ランチ", start: start.addingTimeInterval(12 * 3600), end: start.addingTimeInterval(13 * 3600),
                   isAllDay: false, calendarTitle: "家族", calendarColor: .orange)
    ])
}
