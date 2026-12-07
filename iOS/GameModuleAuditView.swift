import SwiftUI
import PortCore

struct GameModuleAuditView: View {
    let manifest: GameManifest?
    var body: some View {
        List {
            Section("Static module") {
                Text(RuntimeProbe.gameAdapterABI == 0 ? "No local adapter compiled" : "Adapter ABI \(RuntimeProbe.gameAdapterABI); game boot unverified")
                Text("No game entry point or complete platform ABI is linked.").font(.caption)
            }
            Section("GOG Classic 1.1 / 127339 inputs") {
                Text("Compared with imported manifest only. Run Verify installed data to recheck actual bytes.").font(.caption)
                ForEach(GameModuleAudit.evaluate(manifest)) { row in
                    VStack(alignment: .leading) {
                        Text(row.pin.path.split(separator: "/").last.map(String.init) ?? row.pin.path)
                        Text(row.status.rawValue.uppercased()).font(.caption)
                    }
                }
            }
        }.navigationTitle("Game module audit")
    }
}
