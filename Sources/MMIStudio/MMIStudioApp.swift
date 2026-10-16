import SwiftUI
import MMICore

@main struct MMIStudioApp: App {
    @StateObject private var model = StudioModel()
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "leaf.fill").foregroundStyle(Color.studioGreen)
                    Text("MMI Studio").font(.headline)
                    Spacer()
                    if model.loading { ProgressView().controlSize(.small) }
                    Button { model.showConnection = true } label: { Label("Tutor", systemImage: "person.crop.circle") }
                        .buttonStyle(.bordered).help("About your existing Codex tutor connection")
                    Menu {
                        Button("Open studio in browser") { model.openBrowser() }
                        Button("Reload studio") { model.webView?.reload() }
                        Text("Keep the app open during a recording.")
                    } label: { Image(systemName: "ellipsis.circle").font(.title3) }.menuStyle(.borderlessButton)
                }.padding(.horizontal, 18).padding(.vertical, 9).background(Color.studioCream)
                if let error = model.error, !model.showConnection {
                    HStack(alignment: .top) {
                        Image(systemName: "exclamationmark.circle")
                        Text(error).font(.callout)
                        Spacer()
                        Button("Dismiss") {model.error = nil}
                    }.padding(12).background(Color.orange.opacity(0.12))
                }
                StudioWebView(model: model)
            }
            .background(Color.studioCream).tint(Color.studioGreen)
            .sheet(isPresented: $model.showConnection) { ConnectionView(model: model) }
            #if os(macOS)
            .frame(minWidth: 900, minHeight: 650)
            #else
            .sheet(isPresented: Binding(get: {model.shareURL != nil}, set: { if !$0 {model.shareURL = nil} })) {
                if let url = model.shareURL { ShareSheet(url: url) }
            }
            #endif
        }
        #if os(macOS)
        .defaultSize(width: 1320, height: 880)
        #endif
    }
}
#if os(iOS)
private struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ view: UIActivityViewController, context: Context) {}
}
#endif
