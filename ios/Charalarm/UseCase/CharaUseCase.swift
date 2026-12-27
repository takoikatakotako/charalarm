import Foundation

protocol CharaUseCaseProtcol {
    func getSelfIntroductionUrlString(charaID: String) -> String
    func getCharaThumbnailUrlString(charaID: String) -> String
}

struct CharaUseCase: CharaUseCaseProtcol {
    private let apiRepository = APIRepository()
    private let fileRepository = FileRepository()
    private let userDefaultsRepository = UserDefaultsRepository()

    private let defaultsCharaID = "com.charalarm.yui"
    /// 同梱した 3D モデルのファイル名。サーバと同じ名前にして、ダウンロードせずに同梱のものを使う（VRMModelRepository）
    private let defaultsCharaVRMFileName = "yui.vrm"
    private let legacyDefaultsCharaID = "jp.zunko.zundamon"

    func getSelfIntroductionUrlString(charaID: String) -> String {
        return "\(Variables.resourceEndpoint)/\(charaID)/self-introduction.caf"
    }

    func getCharaThumbnailUrlString(charaID: String) -> String {
        return "\(Variables.resourceEndpoint)/\(charaID)/thumbnail.png"
    }

    /// 前の最初のキャラ（ずんだもん）のまま使っていた人は、キャラを保存していない（registerDefaults の初期値で動いていた）。
    /// 最初のキャラを結衣に変えても切り替わらないよう、前のバージョンが置いたずんだもんのファイルがあれば、ずんだもんを保存する
    func keepLegacyDefaultCharaForExistingUser() {
        guard !userDefaultsRepository.hasSavedCharaDomain(),
              (try? fileRepository.isExistFile(directoryName: legacyDefaultsCharaID, fileName: "resource.json")) == true else {
            return
        }
        userDefaultsRepository.setCharaDomain(charaDomain: legacyDefaultsCharaID)
        userDefaultsRepository.setCharaName(charaName: "ずんだもん")
    }

    func isExistDefaultCharaResources() -> Bool {
        do {
            let resourceData = try fileRepository.loadData(directoryName: defaultsCharaID, fileName: "resource.json")
            let localCharaResource: LocalCharaResource = try JSONDecoder().decode(LocalCharaResource.self, from: resourceData)

            for expression in localCharaResource.expressions {
                for imageFileName in expression.value.imageFileNames {
                    guard try fileRepository.isExistFile(directoryName: defaultsCharaID, fileName: imageFileName) else {
                        return false
                    }
                }
                for voiceFileName in expression.value.voiceFileNames {
                    guard try fileRepository.isExistFile(directoryName: defaultsCharaID, fileName: voiceFileName) else {
                        return false
                    }
                }
            }
            return true
        } catch {
            return false
        }
    }

    func copyToDefaultCharaDirectory() throws {
        guard let resourceFileURL = Bundle.main.url(forResource: "resource", withExtension: "json", subdirectory: "Resource/\(defaultsCharaID)"),
              let resourceData = try? Data(contentsOf: resourceFileURL),
              var localCharaResource: LocalCharaResource = try? JSONDecoder().decode(LocalCharaResource.self, from: resourceData) else {
            // 同梱のリソースが無いのはビルドの不具合。起動は止めず、Crashlytics に残す
            CharalarmLogger.error("同梱のキャラの resource.json を読めませんでした", attributes: ["charaID": defaultsCharaID])
            return
        }

        // 保存する
        for expression in localCharaResource.expressions {
            for imageFileName in expression.value.imageFileNames {
                guard let imageFileURL = Bundle.main.url(forResource: imageFileName, withExtension: "", subdirectory: "Resource/\(defaultsCharaID)"),
                      let imageData = try? Data(contentsOf: imageFileURL) else {
                    CharalarmLogger.error("同梱のキャラの画像を読めませんでした", attributes: ["fileName": imageFileName])
                    return
                }
                try fileRepository.saveFile(directoryName: defaultsCharaID, fileName: imageFileName, data: imageData)
            }

            for voiceFileName in expression.value.voiceFileNames {
                guard let voiceFileURL = Bundle.main.url(forResource: voiceFileName, withExtension: "", subdirectory: "Resource/\(defaultsCharaID)"),
                      let voiceData = try? Data(contentsOf: voiceFileURL) else {
                    CharalarmLogger.error("同梱のキャラのボイスを読めませんでした", attributes: ["fileName": voiceFileName])
                    return
                }
                try fileRepository.saveFile(directoryName: defaultsCharaID, fileName: voiceFileName, data: voiceData)
            }
        }

        // モデルの URL は環境で変わるので、resource.json に書かずにここで入れる
        localCharaResource.modelFileURL = URL(string: "\(Variables.resourceEndpoint)/\(defaultsCharaID)/\(defaultsCharaVRMFileName)")
        try LocalCharaResourceUseCase().saveCharaResource(charaID: defaultsCharaID, localCharaResource: localCharaResource)
    }

    /// キャラのファイルを用意してから、ホームで読み込む情報を保存する。
    func prepareResources(for chara: Chara, onProgress: @MainActor (Int) -> Void = { _ in }) async throws {
        // モデルは大きいので進み具合にも数える。数えないと、100% のまま長く待たせる
        let modelCount = [chara.modelFileURL, chara.live2DModelFileURL].compactMap { $0 }.count
        let modelShare = modelCount * 30
        try await downloadFiles(for: chara) { onProgress($0 * (100 - modelShare) / 100) }
        if let modelFileURL = chara.modelFileURL {
            _ = try await VRMModelRepository().modelFileURL(charaID: chara.charaID, modelFileURL: modelFileURL)
            await onProgress(100 - modelShare + 30)
        }
        // Live2D は先に取っておくだけ。取れなくても表示するときにもう一度取るので、キャラの設定は止めない
        if let live2DModelFileURL = chara.live2DModelFileURL {
            do {
                _ = try await Live2DModelRepository().modelFileURL(charaID: chara.charaID, modelFileURL: live2DModelFileURL)
            } catch {
                try Task.checkCancellation()
                CharalarmLogger.error("Live2D のモデルを先に取れませんでした", error: error)
            }
        }
        try LocalCharaResourceUseCase().saveCharaResource(charaID: chara.charaID, localCharaResource: LocalCharaResource(chara: chara))
    }

    /// 画像と音声のファイルを端末に保存する
    private func downloadFiles(for chara: Chara, onProgress: @MainActor (Int) -> Void = { _ in }) async throws {
        for (index, resource) in chara.resources.enumerated() {
            let fileData = try await fileRepository.downloadFile(url: resource.fileURL)
            try fileRepository.saveFile(directoryName: chara.charaID, fileName: resource.fileURL.lastPathComponent, data: fileData)
            let percent = Int(round(Double(index + 1) / Double(chara.resources.count) * 100))
            await onProgress(percent)
        }
    }

    func loadLocalCharaResource() throws -> LocalCharaResource {
        guard let charaID = userDefaultsRepository.getCharaID() else {
            throw CharalarmError.clientError
        }

        let resourceData = try fileRepository.loadData(directoryName: charaID, fileName: "resource.json")
        let localCharaResource: LocalCharaResource = try JSONDecoder().decode(LocalCharaResource.self, from: resourceData)
        return localCharaResource
    }

    func fetchAndDownloadCharaResource() async throws {
        let charaID = userDefaultsRepository.getCharaID() ?? defaultsCharaID
        let chara = try await apiRepository.fetchCharacter(charaID: charaID)
        try await downloadFiles(for: chara)
        let localCharaResource: LocalCharaResource = LocalCharaResource(chara: chara)
        let data = try JSONEncoder().encode(localCharaResource)
        try fileRepository.saveFile(directoryName: charaID, fileName: "resource.json", data: data)
    }

    func checkUpdateCharaResource(charaID: String, updatedAt: String) async throws {
        let chara = try await apiRepository.fetchCharacter(charaID: charaID)
        let localCharaResource: LocalCharaResource = LocalCharaResource(chara: chara)

        // 新しい場合は保存
        guard localCharaResource.updatedAt > updatedAt else {
            return
        }
        // 情報だけ新しくすると、端末にない画像や音声を読もうとして失敗する。ファイルをそろえてから保存する
        try await downloadFiles(for: chara)
        let data = try JSONEncoder().encode(localCharaResource)
        try fileRepository.saveFile(directoryName: charaID, fileName: "resource.json", data: data)
    }
}
