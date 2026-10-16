import SwiftUI
import WebKit
import MMICore

@MainActor final class StudioModel: ObservableObject {
    @Published var showConnection = false
    @Published var loading = true
    @Published var error: String?
    @Published var working = false
    @Published var webTitle = "MMI Studio"
    @Published var shareURL: URL?
    weak var webView: WKWebView?
    func reloadStudio() {
        guard let webView else { return }
        if StudioConfiguration.trustedPage(webView.url) { webView.reload() }
        else { webView.load(URLRequest(url: StudioConfiguration.origin)) }
    }
    func openBrowser(_ url: URL = StudioConfiguration.origin) {
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #else
        UIApplication.shared.open(url)
        #endif
    }
    var status: [String: Any] { ["mode": "codex-host", "platform": {
        #if os(macOS)
        return "macOS"
        #else
        return "iOS"
        #endif
    }()] }
}
struct ConnectionView: View {
    @ObservedObject var model: StudioModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Image(systemName: "leaf.fill").font(.system(size: 34)).foregroundStyle(Color.studioGreen)
                    Text("Your original tutor. Connected.").font(.largeTitle.bold())
                    Text("This app uses your existing 24-hour MMI tutor through Codex on your Mac. The studio shows its live connection status in Settings.").foregroundStyle(.secondary)
                    Label("Phone and Mac share one studio", systemImage: "laptopcomputer.and.iphone").font(.headline)
                    Text("Sign into the same private studio account on each device. Lessons, recordings, tutor messages and progress sync. Keep your Mac awake and connected to the internet for tutoring and transcription.")
                    Label("No additional subscription or API key", systemImage: "checkmark.shield").font(.headline)
                    Text("The Mac uses the ChatGPT account already signed into Codex. Tutoring pauses if included usage is unavailable. It does not switch to a paid API. No separate tutor sign-in is needed on your phone.")
                    Label("Local transcription", systemImage: "waveform").font(.headline)
                    Text("Requested recordings are transcribed locally on your Mac. Only the transcript and permitted lesson context go to the tutor. Always check machine transcripts against your recording.")
                    Text("Keep the recording screen open until your answer is saved. Your original test timer continues through refreshes and interruptions.").font(.callout).foregroundStyle(.secondary)
                    Button("Open studio in browser") { model.openBrowser() }
                }.padding(28)
            }.background(Color.studioCream).navigationTitle("Connection")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        #if os(macOS)
        .frame(width: 570, height: 650)
        #endif
    }
}
extension Color {
    static let studioCream = Color(red: 0.98, green: 0.97, blue: 0.94)
    static let studioGreen = Color(red: 0.12, green: 0.38, blue: 0.27)
}
