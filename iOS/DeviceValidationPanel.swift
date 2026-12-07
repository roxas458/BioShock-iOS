import SwiftUI
import Metal
import PortCore

struct DeviceValidationPanel: View {
    let report: BootReport?
    @AppStorage("device.validation.0.12.1") private var saved = ""
    @State private var session: DeviceValidation?
    private static func newSession() -> DeviceValidation {
        #if arch(arm64) && !targetEnvironment(simulator)
        let physical = true
        #else
        let physical = false
        #endif
        return DeviceValidation(physicalIOS: physical,
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            architecture: RuntimeProbe.architecture,
            gpu: MTLCreateSystemDefaultDevice()?.name ?? "Unavailable")
    }
    var body: some View {
        List {
            Section("Device validation") {
                if let session {
                    Text(session.physicalIOS ? "Physical ARM64 iOS" : "Simulator / unsupported target")
                    Text(session.osVersion).font(.caption)
                    Text(session.gpu).font(.caption)
                    Text(session.deviceFoundationConfirmed ? "Foundation confirmed by diagnostics and tester" : "Device evidence incomplete")
                        .font(.headline)
                    Text("This is not a game boot. Manual observations are tester-reported.").font(.caption)
                    if let report = session.report { Text(report.summary).font(.caption) }
                    else { Text("Run startup diagnostics after starting this session.").font(.caption) }
                }
                Button("Start new device session") {
                    session = Self.newSession()
                    persist()
                }
            }
            Section("Manual observations") {
                Text("Use the existing Metal, audio and input panels, then record what actually happened. Return after backgrounding or relaunching the app.").font(.caption)
                ForEach(DeviceManualCheck.allCases, id: \.self) { check in
                    Picker(check.label, selection: Binding(
                        get: { session?.observation(check) ?? .untested },
                        set: { value in session?.record(value, for: check); persist() }
                    )) {
                        ForEach(DeviceObservation.allCases, id: \.self) { value in
                            Text(value.rawValue.capitalized).tag(value)
                        }
                    }
                }
            }
            Section("Report") {
                if let session, let json = try? session.json() {
                    ShareLink(item: json) { Label("Share device validation JSON", systemImage: "square.and.arrow.up") }
                }
                Text("Local session only; nothing is uploaded automatically.").font(.caption)
            }
        }
        .navigationTitle("Device validation")
        .onAppear {
            if session == nil {
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                session = (try? decoder.decode(DeviceValidation.self, from: Data(saved.utf8))) ?? Self.newSession()
            }
            if let report, let current = session, report.createdAt >= current.startedAt {
                session?.attach(report)
            }
            persist()
        }
    }
    private func persist() {
        if let session, let json = try? session.json() { saved = json }
    }
}
