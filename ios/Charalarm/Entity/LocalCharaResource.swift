import Foundation

struct LocalCharaResource: Codable {
    let charaID: String
    let updatedAt: String
    /// キャラの名前。これより前に保存したものと同梱のものは nil
    var name: String?
    var expressions: [String: CharaLocalExpression]
    /// 3D の見た目があるキャラの 3D モデル。立ち絵だけのキャラと、これより前に保存したものは nil
    var modelFileURL: URL?
    /// Live2D の見た目があるキャラの、モデルの入口（model3.json）。これより前に保存したものは nil
    var live2DModelFileURL: URL?
    /// 既定の見た目。これより前に保存したものは nil
    var defaultAppearance: String?
    /// トップでタップしたときのセリフ。これより前に保存したものは nil
    var tapLines: [TapLine]?
    /// 会話できるキャラか（電話で録音ボイスではなく会話画面を出す）。これより前に保存したものは nil
    var supportsConversation: Bool?
    /// プレミアムで声が変わるキャラか。これより前に保存したものは nil
    var hasPremiumVoice: Bool?

    init(chara: Chara) {
        self.charaID = chara.charaID
        self.updatedAt = chara.updatedAt
        self.name = chara.name
        self.modelFileURL = chara.modelFileURL
        self.live2DModelFileURL = chara.live2DModelFileURL
        self.defaultAppearance = chara.appearances.first?.kind.rawValue
        self.tapLines = chara.tapLines
        self.supportsConversation = chara.conversation != nil
        self.hasPremiumVoice = chara.hasPremiumVoice

        var expressions: [String: CharaLocalExpression] = [:]
        chara.expressions.forEach { touple in
            expressions[touple.key] = CharaLocalExpression(charaExpression: touple.value)
        }
        self.expressions = expressions
    }

    /// ホームに出すモデル。イラストで出すなら nil。
    /// ユーザーが選んだ見た目（なければ既定）で決める。イラストを選んでも画像がなければモデルにし、
    /// 選んだモデルがなければ、ある方のモデルにする（Live2D を先に）
    func model(preferred: CharaAppearanceKind?) -> CharaModel? {
        let models: [CharaAppearanceKind: CharaModel] = [
            .live2D: live2DModelFileURL.map(CharaModel.live2D),
            .vrm: modelFileURL.map(CharaModel.vrm)
        ].compactMapValues { $0 }
        let preferred = preferred ?? defaultAppearance.flatMap(CharaAppearanceKind.init(rawValue:))
        let hasImage = expressions.values.contains { !$0.imageFileNames.isEmpty }
        if preferred == .illustration && hasImage {
            return nil
        }
        return preferred.flatMap { models[$0] } ?? models[.live2D] ?? models[.vrm]
    }

    /// ホームに出ている見た目
    func shownAppearance(preferred: CharaAppearanceKind?) -> CharaAppearanceKind {
        switch model(preferred: preferred) {
        case .vrm: .vrm
        case .live2D: .live2D
        case nil: .illustration
        }
    }
}

struct CharaLocalExpression: Codable {
    let imageFileNames: [String]
    let voiceFileNames: [String]

    init(charaExpression: CharaExpression) {
        self.imageFileNames = charaExpression.imageFileURLs.map({ url in
            url.lastPathComponent
        })
        self.voiceFileNames = charaExpression.voiceFileURLs.map({ url in
            url.lastPathComponent
        })
    }
}
