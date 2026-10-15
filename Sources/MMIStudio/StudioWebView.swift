import SwiftUI
import WebKit
import MMICore

#if os(macOS)
struct StudioWebView: NSViewRepresentable {
    @ObservedObject var model: StudioModel
    func makeCoordinator() -> StudioWebCoordinator { StudioWebCoordinator(model: model) }
    func makeNSView(context: Context) -> WKWebView { context.coordinator.makeWebView() }
    func updateNSView(_ view: WKWebView, context: Context) {}
}
#else
struct StudioWebView: UIViewRepresentable {
    @ObservedObject var model: StudioModel
    func makeCoordinator() -> StudioWebCoordinator { StudioWebCoordinator(model: model) }
    func makeUIView(context: Context) -> WKWebView { context.coordinator.makeWebView() }
    func updateUIView(_ view: WKWebView, context: Context) {}
}
#endif

@MainActor final class StudioWebCoordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandlerWithReply, WKDownloadDelegate {
    let model: StudioModel
    private var work: Task<Any, Error>?
    private var destinations: [ObjectIdentifier: URL] = [:]
    init(model: StudioModel) { self.model = model }
    func makeWebView() -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        #if os(iOS)
        config.allowsInlineMediaPlayback = true
        #endif
        config.mediaTypesRequiringUserActionForPlayback = []
        config.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "mmi")
        let origin = StudioConfiguration.origin.absoluteString
        let script = """
        if (window.top === window && location.origin === '\(origin)') {
          Object.defineProperty(window, 'mmiNative', {value: Object.freeze({
            call: body => window.webkit.messageHandlers.mmi.postMessage(body)
          }), writable: false, configurable: false});
          document.addEventListener('visibilitychange', () => {
            if (document.hidden) window.dispatchEvent(new Event('mmi-native-background'));
          });
        }
        """
        config.userContentController.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = self; view.uiDelegate = self
        view.allowsBackForwardNavigationGestures = false
        view.customUserAgent = nil
        #if os(iOS)
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.isOpaque = false; view.backgroundColor = UIColor(Color.studioCream)
        #endif
        model.webView = view; view.load(URLRequest(url: StudioConfiguration.origin))
        return view
    }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame, StudioConfiguration.trustedPage(message.frameInfo.request.url),
              StudioConfiguration.trustedPage(message.webView?.url), let body = message.body as? [String: Any],
              let method = body["method"] as? String else { replyHandler(nil, "This page cannot access the native tutor."); return }
        if method == "status" { replyHandler(model.status, nil); return }
        if method == "settings" { model.showConnection = true; replyHandler(["opened": true], nil); return }
        guard ["respond", "transcribe"].contains(method), work == nil, !model.working else { replyHandler(nil, "Wait for the current connection or tutoring request to finish."); return }
        guard model.client?.active?.connected == true else { replyHandler(nil, "Connect your ChatGPT plan in the app's connection settings first."); return }
        model.working = true
        let task = Task<Any, Error> { [self] in
            if method == "respond" {
                guard let instructions = body["instructions"] as? String, let input = body["input"] as? [[String: Any]], let client = model.client else { throw StudioError.message("The tutor request was incomplete.") }
                let text = try await client.respond(instructions: instructions, input: input)
                return ["text": text, "source": "chatgpt-plan"]
            }
            guard let path = body["audioPath"] as? String, let view = message.webView else { throw StudioError.message("The recording request was incomplete.") }
            let url = try StudioConfiguration.recordingURL(path)
            let cookies = await view.configuration.websiteDataStore.httpCookieStore.allCookies()
            let allowed = cookies.filter { cookie in
                let domain = cookie.domain.hasPrefix(".") ? String(cookie.domain.dropFirst()) : cookie.domain
                return (url.host == domain || url.host!.hasSuffix("." + domain)) && url.path.hasPrefix(cookie.path) && (cookie.expiresDate ?? .distantFuture) > Date()
            }
            var request = URLRequest(url: url); request.timeoutInterval = 90
            for (key, value) in HTTPCookie.requestHeaderFields(with: allowed) { request.setValue(value, forHTTPHeaderField: key) }
            let config = URLSessionConfiguration.ephemeral; config.httpShouldSetCookies = false
            let session = URLSession(configuration: config, delegate: RecordingRedirects(), delegateQueue: nil)
            defer { session.invalidateAndCancel() }
            let (file, response) = try await session.download(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, StudioConfiguration.trustedPage(http.url),
                  let mime = http.mimeType, mime.hasPrefix("audio/") || mime.hasPrefix("video/"),
                  (try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 26_214_400 else { throw StudioError.message("The saved recording could not be downloaded. Check your studio sign-in.") }
            let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + (mime.contains("webm") ? ".webm" : ".mp4"))
            try FileManager.default.moveItem(at: file, to: copy); defer {try? FileManager.default.removeItem(at: copy)}
            let text = try await model.transcriber.transcribe(copy)
            return ["text": text, "source": "apple-on-device"]
        }
        work = task
        Task {
            defer { work = nil; model.working = false }
            do { replyHandler(try await task.value, nil) }
            catch { replyHandler(nil, error.localizedDescription) }
        }
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.shouldPerformDownload { decisionHandler(.download); return }
        guard let url = action.request.url else { decisionHandler(.cancel); return }
        if url.scheme == "blob" || StudioConfiguration.trustedPage(url) { decisionHandler(.allow); return }
        // Let the site's ordinary identity flow retain its own WKWebView cookies.
        let authHosts = ["auth.openai.com", "chatgpt.com", "accounts.google.com", "login.microsoftonline.com", "appleid.apple.com"]
        if url.scheme == "https", let host = url.host, authHosts.contains(host) { decisionHandler(.allow); return }
        if action.navigationType == .linkActivated, url.scheme == "https" || url.scheme == "mailto" { model.openBrowser(url) }
        decisionHandler(.cancel)
    }
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { model.loading = true; model.error = nil }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { model.loading = false; model.webTitle = webView.title ?? "MMI Studio" }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { model.loading = false; model.error = "The studio could not load. Check your connection, then retry." }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { model.loading = false; model.error = "The page did not finish loading. Your previously saved progress is safe." }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { model.loading = false; model.error = "The app's page was interrupted. Reopen the studio and check any recording recovery offered; the original timer is retained." }
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(origin.protocol == "https" && origin.host == StudioConfiguration.origin.host && frame.isMainFrame ? .prompt : .deny)
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url, url.scheme == "https" { model.openBrowser(url) }; return nil
    }
    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { download.delegate = self }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { download.delegate = self }
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let filename = URL(fileURLWithPath: suggestedFilename).lastPathComponent
        #if os(macOS)
        let panel = NSSavePanel(); panel.nameFieldStringValue = filename
        panel.begin { result in
            let url = result == .OK ? panel.url : nil
            if let url { self.destinations[ObjectIdentifier(download)] = url }
            completionHandler(url)
        }
        #else
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("mmi-export-" + UUID().uuidString)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(filename); destinations[ObjectIdentifier(download)] = url; completionHandler(url)
        } catch { completionHandler(nil); model.error = "The device export could not be created." }
        #endif
    }
    func downloadDidFinish(_ download: WKDownload) {
        let url = destinations.removeValue(forKey: ObjectIdentifier(download))
        #if os(iOS)
        model.shareURL = url
        #endif
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) { destinations.removeValue(forKey: ObjectIdentifier(download)); model.error = "The export did not finish. Retry from the original recording or progress page." }
    #if os(macOS)
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = parameters.allowsMultipleSelection; panel.canChooseDirectories = false
        panel.begin { completionHandler($0 == .OK ? panel.urls : nil) }
    }
    #endif
}

private final class RecordingRedirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
