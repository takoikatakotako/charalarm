import Foundation

/// キャラの Live2D のモデルのファイルを用意する。
/// 入口（model3.json）を読み、書いてあるファイル（moc3・テクスチャ・物理演算・表情・モーション）を同じフォルダの形で Caches に置く。
/// モデルはフォルダごとキャッシュするので、モデルを更新するときはサーバでフォルダの名前を変える。
struct Live2DModelRepository {
    private let fileManager = FileManager.default

    /// 端末内の model3.json の場所。そろっていなければダウンロードする
    func modelFileURL(charaID: String, modelFileURL remoteURL: URL) async throws -> URL {
        if let cached = localModelFileURL(charaID: charaID, modelFileURL: remoteURL) {
            return cached
        }

        let directory = try cacheDirectoryURL(charaID: charaID, remoteURL: remoteURL)
        let local = directory.appendingPathComponent(remoteURL.lastPathComponent)
        let apiClient = APIClient()
        let modelData = try await apiClient.downloadFile(url: remoteURL)
        let paths = try Self.referencedPaths(modelData: modelData)
        let remoteDirectory = remoteURL.deletingLastPathComponent()
        for path in paths {
            let data = try await apiClient.downloadFile(url: remoteDirectory.appendingPathComponent(path))
            let fileURL = directory.appendingPathComponent(path)
            try fileManager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
        }
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try modelData.write(to: local, options: .atomic)
        return local
    }

    /// 端末内にあるモデルの model3.json の場所。なければ nil
    func localModelFileURL(charaID: String, modelFileURL remoteURL: URL) -> URL? {
        guard let directory = try? cacheDirectoryURL(charaID: charaID, remoteURL: remoteURL) else { return nil }
        let local = directory.appendingPathComponent(remoteURL.lastPathComponent)
        // model3.json はほかのファイルをそろえてから最後に書くので、あればそろっている
        return fileManager.fileExists(atPath: local.path) ? local : nil
    }

    /// model3.json に書いてあるファイルのパス（model3.json からの相対パス）。フォルダの外を指すものは受け付けない
    static func referencedPaths(modelData: Data) throws -> [String] {
        let model = try JSONDecoder().decode(Live2DModelSetting.self, from: modelData)
        let references = model.fileReferences
        var paths: [String] = [references.moc]
        paths += references.textures
        paths += [references.physics, references.pose, references.displayInfo, references.userData].compactMap { $0 }
        paths += (references.expressions ?? []).map(\.file)
        paths += (references.motions ?? [:]).values.flatMap { motions in
            motions.flatMap { [$0.file, $0.sound].compactMap { $0 } }
        }
        var seen = Set<String>()
        let unique = paths.filter { seen.insert($0).inserted }
        for path in unique where !isSafeRelativePath(path) {
            throw Live2DModelError.invalidPath(path)
        }
        return unique
    }

    private static func isSafeRelativePath(_ path: String) -> Bool {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        return !path.isEmpty && !path.hasPrefix("/") && !components.contains { $0.isEmpty || $0 == "." || $0 == ".." }
    }

    /// Caches/live2d/{charaID}/{サーバのフォルダ名}
    private func cacheDirectoryURL(charaID: String, remoteURL: URL) throws -> URL {
        guard let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            throw FileHandlerError.directoryNotFound
        }
        return caches
            .appendingPathComponent("live2d", isDirectory: true)
            .appendingPathComponent(charaID, isDirectory: true)
            .appendingPathComponent(remoteURL.deletingLastPathComponent().lastPathComponent, isDirectory: true)
    }
}

enum Live2DModelError: Error {
    /// model3.json のパスがフォルダの外を指している
    case invalidPath(String)
}

/// model3.json のうち、ダウンロードに要るところ
struct Live2DModelSetting: Decodable {
    let fileReferences: FileReferences

    enum CodingKeys: String, CodingKey {
        case fileReferences = "FileReferences"
    }

    struct FileReferences: Decodable {
        let moc: String
        let textures: [String]
        let physics: String?
        let pose: String?
        let displayInfo: String?
        let userData: String?
        let expressions: [Expression]?
        let motions: [String: [Motion]]?

        enum CodingKeys: String, CodingKey {
            case moc = "Moc"
            case textures = "Textures"
            case physics = "Physics"
            case pose = "Pose"
            case displayInfo = "DisplayInfo"
            case userData = "UserData"
            case expressions = "Expressions"
            case motions = "Motions"
        }
    }

    struct Expression: Decodable {
        let file: String

        enum CodingKeys: String, CodingKey {
            case file = "File"
        }
    }

    struct Motion: Decodable {
        let file: String
        let sound: String?

        enum CodingKeys: String, CodingKey {
            case file = "File"
            case sound = "Sound"
        }
    }
}
