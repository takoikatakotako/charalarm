import Foundation

@MainActor @Observable final class ResourceDownloadViewState {
    enum Phase: Equatable {
        case downloading(percent: Int)
        case finished
        case failed
    }

    enum Purpose {
        /// キャラ選びで決めたキャラに変える
        case switchCharacter
        /// 起動時に、ホームに出すキャラをそろえる。キャラと見た目の選択は変えない
        case launch
    }

    let character: TutorialCharacter
    /// 選んだ見た目。ダウンロードできたら保存する。見た目が一つだけのキャラでは nil
    let appearance: CharaAppearanceKind?
    let purpose: Purpose
    private(set) var phase = Phase.downloading(percent: 0)

    private let apiRepository = APIRepository()
    private let userDefaultsRepository = UserDefaultsRepository()
    private var task: Task<Void, Never>?

    #if DEBUG
    /// UI テスト用: 最初の 1 回だけ、少し待ってから失敗させる
    private var failsNextDownload = ProcessInfo.processInfo.arguments.contains("--ui-test-download-failure")
    #endif

    init(character: TutorialCharacter, appearance: CharaAppearanceKind?, purpose: Purpose = .switchCharacter) {
        self.character = character
        self.appearance = appearance
        self.purpose = purpose
    }

    /// ほかの画面でダウンロードが終わったもの。「完了」から見せる（チュートリアルの最後）
    static func finished(character: TutorialCharacter, appearance: CharaAppearanceKind?) -> ResourceDownloadViewState {
        let viewState = ResourceDownloadViewState(character: character, appearance: appearance, purpose: .launch)
        viewState.phase = .finished
        return viewState
    }

    /// 画面が出たとき。電話のあいだに進んでいたり、もう終わっていたりしたら、やり直さない
    func startIfNeeded() {
        guard task == nil, phase != .finished else { return }
        start()
    }

    func start() {
        task?.cancel()
        phase = .downloading(percent: 0)
        task = Task {
            do {
                try await download()
                phase = .finished
            } catch {
                // やめたときは画面を閉じるので、失敗とは出さない
                guard !Task.isCancelled else { return }
                CharalarmLogger.error("キャラのダウンロードに失敗", error: error)
                phase = .failed
            }
        }
    }

    /// 途中でやめる。ホームのキャラは変えない
    func cancel() {
        task?.cancel()
    }

    private func download() async throws {
        #if DEBUG
        if failsNextDownload {
            try await Task.sleep(for: .seconds(3))
            failsNextDownload = false
            throw CharalarmError.clientError
        }
        #endif

        let chara = try await apiRepository.fetchCharacter(charaID: character.id)
        try await CharaUseCase().prepareResources(for: chara, appearance: appearance) { [weak self] percent in
            guard !Task.isCancelled else { return }
            self?.phase = .downloading(percent: percent)
        }
        try Task.checkCancellation()

        guard purpose == .switchCharacter else { return }
        // ホームのキャラを変える
        if let appearance {
            userDefaultsRepository.setPreferredAppearance(charaID: character.id, kind: appearance)
        }
        userDefaultsRepository.setCharaDomain(charaDomain: character.id)
        NotificationCenter.default.post(
            name: NSNotification.setChara,
            object: self,
            userInfo: [NSNotification.setCharaUserInfoKeyCharaID: character.id]
        )
    }
}
