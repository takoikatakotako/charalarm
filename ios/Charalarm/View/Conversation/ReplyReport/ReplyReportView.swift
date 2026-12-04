import SwiftUI

/// キャラの返事を報告する画面（#378）。送る返事の文をそのまま見せてから送る
struct ReplyReportView: View {
    @State private var viewState: ReplyReportViewState
    @Environment(\.dismiss) private var dismiss

    init(target: ReplyReportTarget) {
        _viewState = State(initialValue: ReplyReportViewState(target: target))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(viewState.target.reply)
                        .font(.callout)
                        .textSelection(.enabled)
                } header: {
                    Text(viewState.target.charaName.isEmpty
                         ? String(localized: "report-reply-section-reply")
                         : viewState.target.charaName)
                } footer: {
                    Text(String(localized: "report-reply-footer"))
                }

                Section(String(localized: "report-reply-section-reason")) {
                    Picker(String(localized: "report-reply-section-reason"), selection: $viewState.reason) {
                        ForEach(ReplyReportViewState.Reason.allCases) { reason in
                            Text(reason.label).tag(reason)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section(String(localized: "report-reply-section-comment")) {
                    TextField(String(localized: "report-reply-comment-placeholder"), text: $viewState.comment, axis: .vertical)
                        .lineLimit(3...8)
                }
            }
            .navigationTitle(String(localized: "report-reply-title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "common-cancel")) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if viewState.sendState == .sending {
                        ProgressView()
                    } else {
                        Button(String(localized: "report-reply-send")) {
                            viewState.send()
                        }
                        .accessibilityIdentifier("report-reply-send")
                    }
                }
            }
            .disabled(viewState.sendState == .sending)
            .alert(String(localized: "report-reply-sent"), isPresented: .constant(viewState.sendState == .sent)) {
                Button(String(localized: "common-close")) {
                    dismiss()
                }
            }
            .alert(String(localized: "report-reply-failed"), isPresented: Binding(
                get: { viewState.sendState == .failed },
                set: { if !$0 { viewState.sendState = .editing } }
            )) {
                Button(String(localized: "common-close"), role: .cancel) {}
            }
        }
    }
}

#Preview {
    ReplyReportView(target: ReplyReportTarget(charaID: "com.charalarm.yui", charaName: "結衣", reply: "おはようございます。今日もいい天気ですね。"))
}
