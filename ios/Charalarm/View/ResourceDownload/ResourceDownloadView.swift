import SwiftUI

/// キャラのファイルをダウンロードする画面。
/// キャラ選びから開いたときは、終わるとホームのキャラが変わる。起動時は、終わると後ろでホームを用意し、「次へ」でホームに移る。
struct ResourceDownloadView: View {
    @State var viewState: ResourceDownloadViewState
    /// 起動時だけ: ホームの準備ができて「次へ」を押せるか
    var isNextReady = false
    /// 起動時だけ: 「次へ」を押したとき
    var onNext: () -> Void = {}
    /// 終わって「閉じる」を押したとき。起動時は、終わったときと、失敗してあとにするとき
    let onFinish: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        CharaDownloadPage(character: viewState.character, appearance: viewState.appearance, phase: viewState.phase) {
            actions
        }
        .onAppear {
            viewState.startIfNeeded()
        }
        .onChange(of: viewState.phase, initial: true) { _, phase in
            if phase == .finished, viewState.purpose == .launch {
                onFinish()
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch viewState.phase {
        case .downloading, .finished:
            if viewState.purpose == .launch {
                DownloadNextButton(isReady: viewState.phase == .finished && isNextReady, action: onNext)
            } else if viewState.phase == .finished {
                Button(String(localized: "common-close"), action: onFinish)
                    .buttonStyle(.primary)
            } else {
                secondaryButton(String(localized: "download-cancel")) {
                    viewState.cancel()
                    dismiss()
                }
            }
        case .failed:
            VStack(spacing: 6) {
                Button(String(localized: "download-retry")) {
                    viewState.start()
                }
                .buttonStyle(.primary)
                switch viewState.purpose {
                case .switchCharacter:
                    secondaryButton(String(localized: "download-back")) {
                        dismiss()
                    }
                case .launch:
                    secondaryButton(String(localized: "download-later"), action: onFinish)
                }
            }
        }
    }

    private func secondaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.secondary)
                .frame(minHeight: 52)
                .padding(.horizontal, 24)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
