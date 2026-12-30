import UIKit

struct Chara: Identifiable, Hashable, Equatable {
    init(charaResponse: CharaResponse) {
        charaID = charaResponse.charaID
        enable = charaResponse.enable
        createdAt = charaResponse.createdAt
        updatedAt = charaResponse.updatedAt
        name = charaResponse.name
        description = charaResponse.description
        portraitImageURL = charaResponse.portraitImageURL
        profiles = charaResponse.profiles.map { CharaProfile(title: $0.title, name: $0.name, url: $0.url) }
        resources = charaResponse.resources.map { CharaResource(fileURL: $0.fileURL) }
        expressions = charaResponse.expressions.mapValues { CharaExpression(imageFileURLs: $0.imageFileURLs, voiceFileURLs: $0.voiceFileURLs) }
        calls = charaResponse.calls.map { CharaCall(message: $0.message, voiceFileURL: $0.voiceFileURL)}
        appearance = CharaAppearance(response: charaResponse.appearance)
        let appearances = (charaResponse.appearances ?? []).compactMap(CharaAppearance.init(listItem:))
        self.appearances = appearances.isEmpty ? [appearance] : appearances
        tapLines = (charaResponse.tapLines ?? []).map {
            TapLine(language: $0.language, text: $0.text, voiceFileName: $0.voiceFileURL.lastPathComponent, voiceFileURL: $0.voiceFileURL, when: $0.when)
        }
        conversation = charaResponse.conversation.flatMap(CharaConversation.init(response:))
    }

    var id: String {
        return charaID
    }

    var thumbnailUrlString: String {
        return "\(Variables.resourceEndpoint)/\(charaID)/thumbnail.png"
    }

    var selfIntroductionUrlString: String {
        return "\(Variables.resourceEndpoint)/\(charaID)/self-introduction.caf"
    }

    static func charaDomainToThmbnailUrlString(charaDomain: String) -> String {
        return "\(String(describing: Variables.resourceEndpoint))/\(charaDomain)/thumbnail.png"
    }

    let charaID: String
    let enable: Bool
    let createdAt: String
    let updatedAt: String
    let name: String
    let description: String
    /// キャラ選びのカードに出す絵（背景が透けた上半身か顔）。無ければ立ち絵を使う。
    let portraitImageURL: URL?
    let profiles: [CharaProfile]
    let resources: [CharaResource]
    let expressions: [String: CharaExpression]
    let calls: [CharaCall]
    /// 既定の見た目（立ち絵か 3D モデルか）。
    let appearance: CharaAppearance
    /// 選べる見た目。先頭が既定。3D と立ち絵の両方があれば、ユーザーが選べる。
    let appearances: [CharaAppearance]
    /// トップでタップしたときのセリフ（ボイスは流すときにダウンロードする）
    let tapLines: [TapLine]

    /// ユーザーが選んだ見た目。選んでいないか、選んだものがなければ既定。
    func appearance(preferred: CharaAppearanceKind?) -> CharaAppearance {
        appearances.first { $0.kind == preferred } ?? appearances.first ?? appearance
    }

    /// 3D モデルの URL（3D の見た目があれば）。
    var modelFileURL: URL? {
        for appearance in appearances {
            if case .vrm(let modelFileURL) = appearance {
                return modelFileURL
            }
        }
        return nil
    }

    /// Live2D のモデルの入口（model3.json）の URL（Live2D の見た目があれば）。
    var live2DModelFileURL: URL? {
        for appearance in appearances {
            if case .live2D(let modelFileURL) = appearance {
                return modelFileURL
            }
        }
        return nil
    }
    /// 会話の設定。会話に対応しないキャラは nil。
    let conversation: CharaConversation?

    /// 電話でお話しできるか。できないキャラは「アラーム専用」として出す (#252)
    var supportsConversation: Bool {
        conversation != nil
    }
}

/// 見た目の種類。ユーザーが選んだものを端末に保存する。
enum CharaAppearanceKind: String {
    case illustration
    case live2D = "live2d"
    case vrm

    /// 見た目を並べて見せるときの順番（イラストが左）。API の appearances の順番は「先頭が既定」の意味なので使わない。
    static let displayOrder: [CharaAppearanceKind] = [.illustration, .live2D, .vrm]

    var displayName: String {
        switch self {
        case .illustration: String(localized: "profile-appearance-illustration")
        case .live2D: String(localized: "profile-appearance-live2d")
        case .vrm: String(localized: "profile-appearance-3d")
        }
    }
}

/// キャラの動くモデル。3D（VRM）か Live2D。
enum CharaModel: Hashable {
    case vrm(URL)
    /// URL はモデルの入口（model3.json）
    case live2D(URL)

    var fileURL: URL {
        switch self {
        case .vrm(let fileURL), .live2D(let fileURL): fileURL
        }
    }

    /// 軽いプレビューの動画の URL。モデルの隣に決まった名前で置く（ios/scripts/make-model-preview.mjs と同じ名前）。置いていないモデルもある
    var previewURL: URL {
        switch self {
        case .vrm(let fileURL): fileURL.deletingPathExtension().appendingPathExtension("preview.mov")
        case .live2D(let fileURL): fileURL.deletingLastPathComponent().appendingPathComponent("preview.mov")
        }
    }
}

/// キャラの見た目。
enum CharaAppearance: Hashable, Equatable {
    /// 表情ごとの立ち絵（expressions の画像）。
    case illustration
    /// 3D モデル（VRM）。
    case vrm(modelFileURL: URL)
    /// Live2D のモデル。URL はモデルの入口（model3.json）
    case live2D(modelFileURL: URL)

    var kind: CharaAppearanceKind {
        switch self {
        case .illustration: return .illustration
        case .vrm: return .vrm
        case .live2D: return .live2D
        }
    }

    /// 動くモデル（3D か Live2D）。立ち絵なら nil
    var model: CharaModel? {
        switch self {
        case .illustration: return nil
        case .vrm(let modelFileURL): return .vrm(modelFileURL)
        case .live2D(let modelFileURL): return .live2D(modelFileURL)
        }
    }

    /// 知らないタイプや、VRM・Live2D なのにモデルがないときは立ち絵として扱う。
    init(response: CharaAppearanceResponse?) {
        if response?.type == "vrm", let modelFileURL = response?.modelFileURL {
            VRMSettingsStore.save(response?.vrmSettings, for: modelFileURL)
            self = .vrm(modelFileURL: modelFileURL)
        } else if response?.type == "live2d", let modelFileURL = response?.modelFileURL {
            self = .live2D(modelFileURL: modelFileURL)
        } else {
            self = .illustration
        }
    }

    /// 選べる見た目の一覧の1つ。知らないタイプは選べないので nil。
    init?(listItem response: CharaAppearanceResponse) {
        switch response.type {
        case "vrm":
            guard let modelFileURL = response.modelFileURL else { return nil }
            // 口パク・表情の動き方は、どの画面で出しても同じになるよう端末に置く (#366)
            VRMSettingsStore.save(response.vrmSettings, for: modelFileURL)
            self = .vrm(modelFileURL: modelFileURL)
        case "live2d":
            guard let modelFileURL = response.modelFileURL else { return nil }
            self = .live2D(modelFileURL: modelFileURL)
        case "illustration":
            self = .illustration
        default:
            return nil
        }
    }
}

/// キャラとの通話（会話）の設定。
struct CharaConversation: Hashable, Equatable {
    enum VoiceProvider: String {
        /// 端末内の VOICEVOX で合成する。
        case voicevox
        /// サーバの /tts（Gemini TTS）で合成する。
        case gemini
    }

    let voiceProvider: VoiceProvider
    let voicevoxStyleID: Int
    /// 会話できる言語。先頭が第一言語。
    let languages: [ConversationLanguage]
    /// 通話の場面の指示。/chat に system として送る。
    let openingPrompt: String
    let endingPrompt: String
    let noInputEndingPrompt: String

    /// ユーザーが選んだ言語で話せればその言語、話せなければキャラの第一言語。
    func language(preferred: ConversationLanguage) -> ConversationLanguage {
        Self.language(preferred: preferred, from: languages)
    }

    static func language(preferred: ConversationLanguage, from languages: [ConversationLanguage]) -> ConversationLanguage {
        languages.contains(preferred) ? preferred : (languages.first ?? .japanese)
    }

    /// 知らない声の出し方なら nil（古いアプリでは会話しない）。
    init?(response: CharaConversationResponse) {
        guard let voiceProvider = VoiceProvider(rawValue: response.voiceProvider) else {
            return nil
        }
        self.voiceProvider = voiceProvider
        voicevoxStyleID = response.voicevoxStyleID
        let languages = (response.languages ?? []).compactMap(ConversationLanguage.init(rawValue:))
        self.languages = languages.isEmpty ? [.japanese] : languages
        openingPrompt = response.openingPrompt
        endingPrompt = response.endingPrompt
        noInputEndingPrompt = response.noInputEndingPrompt
    }
}

struct CharaProfile: Hashable, Equatable {
    let title: String
    let name: String
    let url: URL
}

struct CharaResource: Hashable, Equatable {
    let fileURL: URL
}

struct CharaExpression: Hashable, Equatable {
    let imageFileURLs: [URL]
    let voiceFileURLs: [URL]
}

struct CharaCall: Hashable, Equatable {
    let message: String
    let voiceFileURL: URL
}

extension Chara {
    /// プレミアムで声が変わるか。サーバで作るキャラの声は、プレミアムの人だけ
    var hasPremiumVoice: Bool {
        conversation?.voiceProvider == .gemini
    }
}
