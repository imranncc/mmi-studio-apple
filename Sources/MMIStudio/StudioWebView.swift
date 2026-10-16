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
        if (window.top === window && location.hostname === 'auth.openai.com') {
          for (const kind of ['error', 'unhandledrejection']) window.addEventListener(kind, event => {
            const message = String(event.message || event.reason?.message || 'Sign-in script did not finish').slice(0,180);
            window.webkit.messageHandlers.mmi.postMessage({method:'signin-diagnostic', message});
          });
        }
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
        if message.frameInfo.isMainFrame, message.webView?.url?.host == "auth.openai.com",
           let body = message.body as? [String: Any], body["method"] as? String == "signin-diagnostic" {
            model.error = "Sign-in could not continue: " + String((body["message"] as? String ?? "Please use your browser.").prefix(180))
            replyHandler(["received": true], nil); return
        }
        guard message.frameInfo.isMainFrame, StudioConfiguration.trustedPage(message.frameInfo.request.url),
              StudioConfiguration.trustedPage(message.webView?.url), let body = message.body as? [String: Any],
              let method = body["method"] as? String else { replyHandler(nil, "This page cannot access the native tutor."); return }
        if method == "status" { replyHandler(model.status, nil); return }
        if method == "settings" { model.showConnection = true; replyHandler(["opened": true], nil); return }
        replyHandler(nil, "The studio now sends tutoring requests to your existing Codex host. Reload the studio.")
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.shouldPerformDownload { decisionHandler(.download); return }
        guard let url = action.request.url else { decisionHandler(.cancel); return }
        // Authentication frames create an empty document before loading their
        // HTTPS content. This grants no native bridge access and never replaces
        // the top-level studio with a blank page.
        if url.absoluteString == "about:blank", action.targetFrame?.isMainFrame == false {
            decisionHandler(.allow); return
        }
        if url.scheme == "blob" || StudioConfiguration.trustedPage(url) { decisionHandler(.allow); return }
        // Let the site's ordinary identity flow retain its own WKWebView cookies.
        let authHosts = ["auth.openai.com", "sentinel.openai.com", "chatgpt.com", "accounts.google.com", "login.microsoftonline.com", "appleid.apple.com"]
        if url.scheme == "https", let host = url.host, authHosts.contains(host) { decisionHandler(.allow); return }
        if action.navigationType == .linkActivated, url.scheme == "https" || url.scheme == "mailto" { model.openBrowser(url) }
        else { model.error = "The sign-in tried to open an unsupported destination (\(url.host ?? url.scheme ?? "unknown")). Open the studio in your browser if sign-in cannot continue." }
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
