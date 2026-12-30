import Foundation

// MARK: - キャラの名前と、プレミアムで声が変わるか

extension TopViewState {
    /// キャラの名前を出し、プレミアムで声が変わるかを読む。これらの記録がない古いリソースなら、API から取って記録しておく
    func loadCharaName(charaID: String, resource: LocalCharaResource) {
        charaName = resource.name
        hasPremiumVoice = resource.hasPremiumVoice ?? false
        guard resource.name == nil || resource.hasPremiumVoice == nil else { return }
        Task {
            do {
                let chara = try await APIRepository().fetchCharacter(charaID: charaID)
                let useCase = LocalCharaResourceUseCase()
                var latest = try useCase.loadCharaResource(charaID: charaID)
                latest.name = chara.name
                latest.hasPremiumVoice = chara.hasPremiumVoice
                try useCase.saveCharaResource(charaID: charaID, localCharaResource: latest)
                // 取っているあいだにキャラを変えていたら出さない
                guard UserDefaultsRepository().getCharaID() == charaID else { return }
                charaName = chara.name
                hasPremiumVoice = chara.hasPremiumVoice
            } catch {
                // 名前が出ないだけなので、知らせずにおく。次にトップを開いたときに取り直す
                CharalarmLogger.error("キャラの名前を取れませんでした", error: error)
            }
        }
    }
}
