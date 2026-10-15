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
    @Published var client: ChatGPTClient?
    let signIn = LoopbackSignIn()
    let transcriber = DeviceTranscriber()
    weak var webView: WKWebView?
    init() {
        loadConnection(interactive: false)
    }
    func loadConnection(interactive: Bool) {
        Task {
            do { client = try await ChatGPTClient.load(interactive: interactive); error = nil }
            catch { self.error = "The saved connection needs Keychain access. Open ChatGPT connection settings and choose Unlock saved connection." }
        }
    }
    func connect(_ account: ChatGPTAccount? = nil) {
        guard let client, !working else { return }
        working = true; error = nil
        Task {
            defer { working = false; refreshConnection() }
            do { try await signIn.authenticate(client: client, account: account) }
            catch { self.error = error.localizedDescription }
        }
    }
    func disconnect() {
        guard let client, !working else { return }
        working = true
        Task {
            defer { working = false; refreshConnection() }
            do { try await client.signOut() } catch { self.error = error.localizedDescription }
        }
    }
    func refreshConnection() {
        // A focus event refreshes account status, without reloading a recording page.
        webView?.evaluateJavaScript("window.dispatchEvent(new Event('focus'))", completionHandler: nil)
        objectWillChange.send()
    }
    func openBrowser(_ url: URL = StudioConfiguration.origin) {
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #else
        UIApplication.shared.open(url)
        #endif
    }
    var status: [String: Any] {
        var result: [String: Any] = ["connected": client?.active?.connected ?? false,
            "platform": {
                #if os(macOS)
                return "macOS"
                #else
                return "iOS"
                #endif
            }()]
        if let a = client?.active { result["account"] = a.label; result["model"] = a.model ?? "" }
        return result
    }
}

struct ConnectionView: View {
    @ObservedObject var model: StudioModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Image(systemName: "leaf.fill").font(.system(size: 34)).foregroundStyle(Color.studioGreen)
                    Text("Your tutor. Your ChatGPT plan.").font(.largeTitle.bold())
                    Text("Your lessons, recordings and progress sync through your private studio. This device connects directly to OpenAI for tutoring and answer feedback.").foregroundStyle(.secondary)
                    if let client = model.client { AccountControls(client: client, model: model) }
                    else { Text("Allow access to this app's saved connection in Keychain. Your lessons can still open.").foregroundStyle(.secondary); Button("Unlock saved connection") { model.loadConnection(interactive: true) } }
                    Divider()
                    Label("On-device transcripts", systemImage: "waveform") .font(.headline)
                    Text("Transcription uses Apple's on-device speech recognition when available. Audio is not sent to an AI transcription service. Your original recording still syncs to your private studio.").font(.callout).foregroundStyle(.secondary)
                    Text("Your ChatGPT allowance is shared with other uses of that plan. MMI Studio never falls back to a billed API key. Review credit permissions and app limits in ChatGPT.").font(.callout).foregroundStyle(.secondary)
                    Link("Open ChatGPT usage settings", destination: URL(string: "https://chatgpt.com/settings/usage")!)
                    Text("The studio login and the ChatGPT tutor connection are separate. Sign into the same studio account on phone and Mac to see the same saved progress.").font(.footnote).foregroundStyle(.secondary)
                    if let error = model.error { Text(error).font(.callout).foregroundStyle(.red).textSelection(.enabled) }
                    if model.working { HStack {ProgressView(); Text("Connecting securely…")}; Button("Cancel sign-in") { model.signIn.cancel() } }
                }.padding(28)
            }
            .background(Color.studioCream)
            .navigationTitle("Connection")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        #if os(macOS)
        .frame(width: 570, height: 690)
        #endif
    }
}

private struct AccountControls: View {
    @ObservedObject var client: ChatGPTClient
    @ObservedObject var model: StudioModel
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !client.accounts.isEmpty {
                Picker("ChatGPT account", selection: Binding(get: {client.activeClient ?? ""}, set: { value in
                    do {try client.select(value); model.refreshConnection()} catch {model.error = error.localizedDescription}
                })) { ForEach(client.accounts) { Text($0.label).tag($0.client) } }.disabled(model.working)
            }
            if let active = client.active, active.connected {
                Label("Connected to ChatGPT", systemImage: "checkmark.seal.fill").foregroundStyle(Color.studioGreen)
                if !active.models.isEmpty {
                    Picker("Tutor model", selection: Binding(get: {client.active?.model ?? ""}, set: { value in
                        do {try client.chooseModel(value); model.refreshConnection()} catch {model.error = error.localizedDescription}
                    })) { ForEach(active.models) { Text($0.display_name).tag($0.slug) } }.disabled(model.working)
                }
                Button("Refresh available models") { Task {do {try await client.loadModels()} catch {model.error = error.localizedDescription}} }.disabled(model.working)
                Button("Sign out of tutor on this device", role: .destructive) { model.disconnect() }.disabled(model.working)
            } else {
                Button { model.connect(client.active) } label: { Text("Continue with ChatGPT").fontWeight(.semibold).frame(maxWidth: .infinity).padding(.vertical, 9) }
                    .buttonStyle(.borderedProminent).tint(.black).disabled(model.working)
            }
            if !client.accounts.isEmpty { Button("Use another ChatGPT account or workspace") { model.connect() }.disabled(model.working) }
        }
    }
}

extension Color {
    static let studioCream = Color(red: 0.98, green: 0.97, blue: 0.94)
    static let studioGreen = Color(red: 0.12, green: 0.38, blue: 0.27)
}
