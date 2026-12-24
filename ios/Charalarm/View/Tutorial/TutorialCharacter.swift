import SDWebImageSwiftUI
import SwiftUI

struct TutorialCharacter: Identifiable {
    static let yuiID = "com.charalarm.yui"
    static let shioriID = "com.charalarm.shiori"
    static let zundamonID = "jp.zunko.zundamon"
    static let yui = Self(chara: nil)

    let chara: Chara?

    var id: String { chara?.charaID ?? Self.yuiID }
    var name: String { chara?.name ?? String(localized: "tutorial-yui-name") }
    var supportsConversation: Bool { chara?.supportsConversation ?? true }

    var offersAppearanceChoice: Bool {
        guard id == Self.yuiID, let chara, chara.modelFileURL != nil else { return false }
        return chara.appearances.contains { $0.kind == .illustration }
            && chara.expressions.values.contains { !$0.imageFileURLs.isEmpty }
    }

    /// チュートリアルで選べる見た目。お試しの電話は立ち絵か 3D で出すので、Live2D は選ばせない
    var appearanceChoices: [CharaAppearanceKind] {
        guard let chara else { return [] }
        return CharaAppearanceKind.displayOrder.filter { kind in
            kind != .live2D && chara.appearances.contains { $0.kind == kind }
        }
    }

    func modelFileURL(appearance: CharaAppearanceKind?) -> URL? {
        if appearance == .illustration, offersAppearanceChoice { return nil }
        if let chara { return chara.modelFileURL }
        return URL(string: "\(Variables.resourceEndpoint)/\(Self.yuiID)/yui.vrm")
    }

    var thumbnailURL: URL? {
        chara.flatMap { URL(string: $0.thumbnailUrlString) }
    }

    var illustrationURL: URL? {
        chara?.expressions["normal"]?.imageFileURLs.first ?? thumbnailURL
    }

    static func fetchChoices() async throws -> [Self] {
        let characters = try await APIRepository().getCharaList().filter(\.enable)
        return (characters.filter { $0.charaID == yuiID } + characters.filter { $0.charaID != yuiID })
            .map { Self(chara: $0) }
    }
}

struct TutorialPortrait: View {
    let character: TutorialCharacter
    var useIllustration = false
    var appearance: CharaAppearanceKind?
    /// キャラ選びのカード用の絵（サーバの portraitImageURL）を出す。見た目を選んだときはその見た目の絵を出す。
    var usePortrait = false

    private var localImage: Image? {
        Self.bundledArt(charaID: character.id, appearance: appearance)
    }

    static func bundledArt(charaID: String, appearance: CharaAppearanceKind? = nil) -> Image? {
        switch charaID {
        case TutorialCharacter.yuiID: return appearance == .vrm ? Image(.tutorialYuiVrm) : Image(.yuiNormal)
        case TutorialCharacter.shioriID: return Image(.tutorialShiori)
        case TutorialCharacter.zundamonID: return zundamonArt.map { Image(uiImage: $0) }
        default: return nil
        }
    }

    private static let zundamonArt: UIImage? = {
        guard let url = Bundle.main.url(forResource: "normal", withExtension: "png", subdirectory: "Resource/\(TutorialCharacter.zundamonID)") else {
            return nil
        }
        return UIImage(contentsOfFile: url.path)
    }()

    /// カードの絵が読めなかったら、立ち絵に切り替える。
    @State private var portraitFailed = false

    var body: some View {
        if usePortrait, appearance == nil, !portraitFailed, let portraitURL = character.chara?.portraitImageURL {
            WebImage(url: portraitURL) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                (localImage ?? Image(.characterPlaceholder)).resizable().scaledToFit()
            }
            .onFailure { _ in portraitFailed = true }
        } else if useIllustration || appearance != nil, let localImage {
            localImage.resizable().scaledToFit()
        } else {
            WebImage(url: useIllustration ? character.illustrationURL : character.thumbnailURL) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                (localImage ?? Image(.characterPlaceholder)).resizable().scaledToFit()
            }
        }
    }
}
