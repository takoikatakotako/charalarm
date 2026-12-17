import Foundation

// MARK: - キャラの名前

extension TopViewState {
    /// キャラの名前を出す。名前の記録がない古いリソースなら、API から取って記録しておく
    func loadCharaName(charaID: String, resource: LocalCharaResource) {
        charaName = resource.name
        guard resource.name == nil else { return }
        Task {
            do {
                let name = try await APIRepository().fetchCharacter(charaID: charaID).name
                let useCase = LocalCharaResourceUseCase()
                var latest = try useCase.loadCharaResource(charaID: charaID)
                latest.name = name
                try useCase.saveCharaResource(charaID: charaID, localCharaResource: latest)
                // 取っているあいだにキャラを変えていたら出さない
                guard UserDefaultsRepository().getCharaID() == charaID else { return }
                charaName = name
            } catch {
                // 名前が出ないだけなので、知らせずにおく。次にトップを開いたときに取り直す
                CharalarmLogger.error("キャラの名前を取れませんでした", error: error)
            }
        }
    }
}
