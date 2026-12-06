import SwiftUI
import PortCore

struct BootReportView: View {
    let report: BootReport
    private var exported: String { (try? report.json()) ?? "Unable to encode report" }
    var body: some View {
        List {
            Section("Summary") {
                Text(report.summary).font(.headline)
                Text("Foundation checks only. The original game is not launched.").font(.caption)
                ShareLink(item: exported) { Label("Share JSON diagnostics", systemImage: "square.and.arrow.up") }
            }
            Section("Checks") {
                ForEach(report.checks) { check in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(check.id.rawValue)
                            Spacer()
                            Text(check.status.rawValue.uppercased())
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(check.status == .passed ? Color.green : check.status == .failed ? Color.red : Color.secondary)
                        }
                        Text(check.detail).font(.caption).textSelection(.enabled)
                    }
                }
            }
        }.navigationTitle("Boot diagnostics")
    }
}
