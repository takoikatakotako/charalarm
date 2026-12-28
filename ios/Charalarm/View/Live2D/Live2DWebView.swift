import SwiftUI
import WebKit

/// Live2D のモデルを Cubism SDK for Web で描く WKWebView。ビューア（Live2DViewer フォルダ）はアプリに同梱する。
/// 表情と口パクは 3D（VRMWebView）と同じものを受け取り、ビューアがモデルの表情に読み替える。
struct Live2DWebView: UIViewRepresentable {
    /// 端末内の model3.json（同じフォルダにモデルのほかのファイルがある）
    let modelFileURL: URL
    var framing: VRMWebView.Framing = .bust
    /// ビューの下のほうで画面の外にはみ出している高さ。絵の下の端が、画面の中に見えないようにする
    var hiddenBottom: CGFloat = 0
    var expression: VRMExpression = .neutral
    /// 口パク。声を流しているあいだだけ入れる
    var mouthTrack: VRMMouthTrack?
    var onLoaded: () -> Void = {}
    var onError: (String) -> Void = { _ in }

    func makeCoordinator() -> Coordinator {
        Coordinator(onLoaded: onLoaded, onError: onError)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        let schemeHandler = Live2DSchemeHandler(modelDirectoryURL: modelFileURL.deletingLastPathComponent())
        configuration.setURLSchemeHandler(schemeHandler, forURLScheme: Live2DSchemeHandler.scheme)
        configuration.userContentController.add(context.coordinator, name: Coordinator.messageName)

        let webView = WKWebView(frame: .zero, configuration: configuration)
        context.coordinator.webView = webView
        context.coordinator.show(expression)
        context.coordinator.speak(mouthTrack)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        #if DEBUG
        webView.isInspectable = true
        #endif

        var components = URLComponents()
        components.scheme = Live2DSchemeHandler.scheme
        components.host = Live2DSchemeHandler.host
        components.path = "/index.html"
        components.queryItems = [
            URLQueryItem(name: "model", value: Live2DSchemeHandler.modelPathPrefix + modelFileURL.lastPathComponent),
            URLQueryItem(name: "framing", value: framing.rawValue),
            URLQueryItem(name: "hiddenBottom", value: "\(hiddenBottom)")
        ]
        if let url = components.url {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.show(expression)
        context.coordinator.speak(mouthTrack)
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: Coordinator.messageName)
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        static let messageName = "live2d"

        weak var webView: WKWebView?
        private let onLoaded: () -> Void
        private let onError: (String) -> Void
        private var isLoaded = false
        /// 出す表情。モデルを読み込む前に決まったら、読み込み終えてから出す
        private var expression: VRMExpression = .neutral
        private var mouthTrack: VRMMouthTrack?

        init(onLoaded: @escaping () -> Void, onError: @escaping (String) -> Void) {
            self.onLoaded = onLoaded
            self.onError = onError
        }

        func show(_ expression: VRMExpression) {
            guard expression != self.expression else { return }
            self.expression = expression
            applyExpression()
        }

        /// 口パクを始める・止める。読み込む前の声は、口を動かさずに流す
        func speak(_ mouthTrack: VRMMouthTrack?) {
            guard mouthTrack?.id != self.mouthTrack?.id else { return }
            self.mouthTrack = mouthTrack
            guard isLoaded else { return }
            webView?.evaluateJavaScript(mouthTrack?.script ?? "stopSpeaking()")
        }

        private func applyExpression() {
            guard isLoaded else { return }
            webView?.evaluateJavaScript("setExpression('\(expression.rawValue)')")
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let type = body["type"] as? String else {
                return
            }
            switch type {
            case "loaded":
                isLoaded = true
                if expression != .neutral {
                    applyExpression()
                }
                onLoaded()
            case "error":
                let detail = body["message"] as? String ?? ""
                CharalarmLogger.error("Failed to load Live2D: \(detail)")
                onError(detail)
            default:
                break
            }
        }
    }
}

/// charalarm-live2d://app/ 以下で、同梱のビューアと、/model/ 以下にモデルのフォルダを返す。
final class Live2DSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "charalarm-live2d"
    static let host = "app"
    static let modelPathPrefix = "/model/"

    private let modelDirectoryURL: URL
    private let viewerDirectoryURL: URL?

    init(modelDirectoryURL: URL) {
        self.modelDirectoryURL = modelDirectoryURL
        self.viewerDirectoryURL = Bundle.main.url(forResource: "Live2DViewer", withExtension: nil)
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url, let fileURL = fileURL(for: url.path),
              let data = try? Data(contentsOf: fileURL) else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": Self.mimeType(for: fileURL), "Content-Length": "\(data.count)"]
        )
        if let response {
            urlSchemeTask.didReceive(response)
        }
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}

    private func fileURL(for path: String) -> URL? {
        if path.hasPrefix(Self.modelPathPrefix) {
            return Self.contained(String(path.dropFirst(Self.modelPathPrefix.count)), in: modelDirectoryURL)
        }
        guard let viewerDirectoryURL else {
            return nil
        }
        return Self.contained(path, in: viewerDirectoryURL)
    }

    /// directory の中のファイルだけを返す（フォルダの外は返さない）
    private static func contained(_ path: String, in directory: URL) -> URL? {
        let fileURL = directory.appendingPathComponent(path).standardizedFileURL
        guard fileURL.path.hasPrefix(directory.standardizedFileURL.path + "/") else {
            return nil
        }
        return fileURL
    }

    private static func mimeType(for fileURL: URL) -> String {
        switch fileURL.pathExtension.lowercased() {
        case "html": return "text/html; charset=utf-8"
        case "js": return "text/javascript; charset=utf-8"
        case "json": return "application/json"
        case "png": return "image/png"
        default: return "application/octet-stream"
        }
    }
}
