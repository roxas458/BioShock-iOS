import SwiftUI
import UniformTypeIdentifiers
import PortCore
import Metal

@main
struct BioShockPortApp: App {
    var body: some Scene { WindowGroup { ImportView() } }
}

struct ImportView: View {
    @State private var choosing = false
    @State private var status = "Select the folder containing Builds and Content."
    @State private var checking = false
    var body: some View {
        NavigationStack {
            Form {
                Section("Platform") {
                    Text("0.1.0 • Native iOS foundation")
                    Text(MTLCreateSystemDefaultDevice().map { "Metal: \($0.name)" } ?? "Metal unavailable")
                    Text("Game runtime: not integrated")
                }
                Section("Original PC game") {
                    Button(checking ? "Inspecting…" : "Inspect game folder") { choosing = true }.disabled(checking)
                    Text(status).textSelection(.enabled)
                }
                Section("Limitations") {
                    Text("Checks folder structure and PE header only. Does not run the Windows executable or copy game content.")
                }
            }
            .navigationTitle("BioShock iOS")
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
                switch result {
                case .failure(let error): status = error.localizedDescription
                case .success(let folder):
                    checking = true
                    Task {
                        let message = await Task.detached(priority: .userInitiated) {
                            let scoped = folder.startAccessingSecurityScopedResource()
                            defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
                            let report = GameInspector.inspect(root: folder)
                            return report.hasClassicLayout ? "Classic folder structure and x86 PE header detected. Exact build and runtime not validated." : report.issues.joined(separator: "\n")
                        }.value
                        status = message; checking = false
                    }
                }
            }
        }
    }
}
