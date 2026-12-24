import Foundation

struct CharaResponse: Response {
    let charaID: String
    let enable: Bool
    let createdAt: String
    let updatedAt: String
    let name: String
    let description: String
    /// キャラ選びのカードに出す絵（背景が透けた上半身か顔）。登録していないキャラと古いサーバは返さない。
    let portraitImageURL: URL?
    let profiles: [CharaProfileResponse]
    let resources: [CharaResourceResponse]
    let expressions: [String: CharaExpressionResponse]
    let calls: [CharaCallResponse]
    /// 見た目。古いサーバは返さないので省略できる。
    let appearance: CharaAppearanceResponse?
    /// 選べる見た目。先頭が既定。古いサーバは返さないので省略できる。
    let appearances: [CharaAppearanceResponse]?
    /// トップでタップしたときのセリフ。古いサーバは返さないので省略できる。
    let tapLines: [CharaTapLineResponse]?
    /// 会話に対応するキャラだけが持つ。
    let conversation: CharaConversationResponse?
}

struct CharaTapLineResponse: Response {
    let language: String?
    let text: String
    let voiceFileURL: URL
    let when: TapLineWhen
}

/// 見た目。type が "vrm" のときは modelFileURL に 3D モデル、"live2d" のときは Live2D のモデルの入口（model3.json）がある。
struct CharaAppearanceResponse: Response {
    let type: String
    let modelFileURL: URL?
    /// 3D モデルの口パク・表情の動き方 (#366)。無ければビューアがモデルを見て決める
    let vrmSettings: VRMSettings?
}

/// 会話の設定。キャラの人格プロンプトと Gemini の声はサーバだけが持つ。
struct CharaConversationResponse: Response {
    let voiceProvider: String
    let voicevoxStyleID: Int
    /// 会話できる言語。古いサーバは返さないので省略できる（日本語だけ）。
    let languages: [String]?
    let openingPrompt: String
    let endingPrompt: String
    let noInputEndingPrompt: String
}

struct CharaProfileResponse: Response {
    let title: String
    let name: String
    let url: URL
}

struct CharaResourceResponse: Response {
    let fileURL: URL
}

struct CharaExpressionResponse: Response {
    let imageFileURLs: [URL]
    let voiceFileURLs: [URL]
}

struct CharaCallResponse: Response {
    let message: String
    let voiceFileName: String
    let voiceFileURL: URL
}
