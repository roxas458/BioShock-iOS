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
    @State private var status = "Select the original PC installation folder."
    @State private var busy = false
    @State private var manifest: GameManifest?
    @State private var metalImage: MetalImage?
    @State private var bootReport: BootReport?

    private static func store() throws -> GameDataStore {
        let appSupport = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        var folder = appSupport.appendingPathComponent("GameData", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try folder.setResourceValues(attributes)
        return GameDataStore(root: folder)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Boot diagnostics") {
                    NavigationLink("Device validation checklist") {
                        DeviceValidationPanel(report: bootReport)
                    }.disabled(busy)
                    Button("Run startup diagnostics") { validateBoot() }.disabled(busy)
                    if let report = bootReport {
                        Text(report.summary)
                        NavigationLink("View and share report") { BootReportView(report: report) }
                    }
                    Text("Actual game boot blocked: game module not linked.").font(.caption)
                }
                Section("Native game module") {
                    NavigationLink("Audit game module inputs") { GameModuleAuditView(manifest: manifest) }.disabled(busy)
                }
                Section("DLL compatibility") {
                    Text("Actual game DLLs linked: \(DLLCompatibility.actualGameDLLsLinked)")
                    Button("Run static DLL registry fixture") {
                        let mask = DLLCompatibility.fixtureMask()
                        status = "DLL registry fixture: \(mask) / \(DLLCompatibility.expectedMask). " + (mask == DLLCompatibility.expectedMask ? "PASS" : "FAIL")
                    }.disabled(busy)
                }
                Section("Windows compatibility") {
                    Text("Partial host services, not linked Win32 exports")
                    Button("Run native Windows service fixture") {
                        let mask = WindowsCompatibility.fixtureMask()
                        status = "Host service fixture: \(mask) / \(WindowsCompatibility.expectedMask). " + (mask == WindowsCompatibility.expectedMask ? "PASS" : "FAIL")
                    }.disabled(busy)
                }
                Section("Platform") {
                    Text("0.12.1 • iOS Runtime Validation Build")
                    Text(MTLCreateSystemDefaultDevice().map { "Metal: \($0.name)" } ?? "Metal unavailable")
                    Text("CPU: \(RuntimeProbe.architecture)")
                    Text("Game runtime: not linked")
                    Text("Experimental host ABI: \(NativeRuntime.abiVersion)")
                    Button("Run host ABI fixture") {
                        do {
                            let report = try NativeRuntime.synthetic()
                            status = "Synthetic host: native \(report.nativeValue), bytes \(report.bytesRead), sum \(report.byteSum), guest bytes \(report.guestBytesUsed)"
                        } catch { status = error.localizedDescription }
                    }.disabled(busy)
                    Button("Probe imported map through native host") {
                        probeInstalledMap()
                    }.disabled(busy || manifest == nil)
                    Button("Run native AOT fixture") {
                        let value = RuntimeProbe.run()
                        status = "Synthetic native fixture: \(value) / expected \(RuntimeProbe.expected). " + (value == RuntimeProbe.expected ? "PASS" : "FAIL")
                    }.disabled(busy)
                }
                Section("Graphics compatibility") {
                    Text("Synthetic offscreen Metal rendering — no game frames")
                    Button("Run Metal GPU probe") { probeMetal() }.disabled(busy)
                    if let image = metalImage { MetalPreview(image: image) }
                    Button("Validate synthetic graphics frame") {
                        do {
                            let frame = try GraphicsProbe.frame()
                            status = "Recorded \(frame.draws.count) draw(s), \(frame.triangleCount) triangle(s). No GPU submission."
                        } catch { status = "Graphics probe failed: \(error)" }
                    }.disabled(busy)
                }
                Section("Audio and media") {
                    AudioPanel()
                    Button("Inspect installed media headers") { probeMedia() }.disabled(busy || manifest == nil)
                }
                Section("Touch controls") {
                    NavigationLink("Open input sandbox") {
                        ScrollView { TouchControlsPanel().padding() }
                            .navigationTitle("Input sandbox")
                    }.disabled(busy)
                }
                Section("Original PC game") {
                    Button("Import game folder") { choosing = true }.disabled(busy)
                    Button("Verify installed data") { perform(source: nil) }.disabled(busy || manifest == nil)
                    if busy { ProgressView("Processing game files…") }
                    Text(status).textSelection(.enabled)
                }
                if let manifest {
                    Section("Installed inventory") {
                        Text("Files: \(manifest.files.count)")
                        Text("Maps: \(manifest.mapCount)")
                        Text("Package headers: \(manifest.packageCount)")
                        Text("Size: \(ByteCountFormatter.string(fromByteCount: Int64(clamping: manifest.totalBytes), countStyle: .file))")
                        Text("Executable SHA-256: \(manifest.executableSHA256 ?? "Unavailable")").font(.caption).textSelection(.enabled)
                        Text(GameBuildCatalog.label(manifest))
                    }
                }
                Section("Limitations") {
                    Text("Local copy and integrity checks only. Package header probes do not parse objects, decompress resources or run the Windows executable. Keep sufficient free space for the new copy.")
                }
            }
            .navigationTitle("BioShock iOS")
            .task {
                do { manifest = try Self.store().installed() }
                catch { status = error.localizedDescription }
            }
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
                switch result {
                case .failure(let error): status = error.localizedDescription
                case .success(let folder): perform(source: folder)
                }
            }
        }
    }

    private func validateBoot() {
        guard !busy else { return }
        busy = true
        bootReport = nil
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<BootReport, Error> in
                Result { BootValidator.run(store: try Self.store()) }
            }.value
            switch result {
            case .success(let report): bootReport = report; status = report.summary
            case .failure(let error): status = "Boot diagnostics failed: \(error)"
            }
            busy = false
        }
    }

    private func probeMedia() {
        guard !busy else { return }
        busy = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<[String: Int], Error> in
                Result { try MediaHeader.inventory(store: Self.store()) }
            }.value
            switch result {
            case .success(let counts):
                status = counts.isEmpty ? "No standalone media candidates found." :
                    counts.keys.sorted().map { "\($0): \(counts[$0, default: 0])" }.joined(separator: ", ")
            case .failure(let error): status = "Media inspection failed: \(error)"
            }
            busy = false
        }
    }

    private func probeMetal() {
        guard !busy else { return }
        busy = true
        metalImage = nil
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<MetalImage, Error> in
                Result { try MetalProbe.run() }
            }.value
            switch result {
            case .success(let image):
                metalImage = image
                status = "Metal command completed; \(image.width)x\(image.height) readback, \(image.drawCount) draw(s); pixel check: \(MetalProbe.validate(image) ? "PASS" : "FAIL"). Synthetic frame only."
            case .failure(let error):
                status = "Metal probe failed: \(error)"
            }
            busy = false
        }
    }

    private func probeInstalledMap() {
        guard !busy else { return }
        busy = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<NativeRuntimeReport, Error> in
                Result { try NativeRuntime.installedMap(store: Self.store()) }
            }.value
            switch result {
            case .success(let report):
                status = "Map header read through native host: \(report.bytesRead) bytes, sum \(report.byteSum). Not game execution."
            case .failure(let error): status = error.localizedDescription
            }
            busy = false
        }
    }

    private func perform(source: URL?) {
        guard !busy else { return }
        busy = true
        bootReport = nil
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<GameManifest, Error> in
                Result {
                    let store = try Self.store()
                    if let source {
                        let scoped = source.startAccessingSecurityScopedResource()
                        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
                        return try store.importGame(from: source)
                    }
                    return try store.verify()
                }
            }.value
            switch result {
            case .success(let value):
                manifest = value
                status = "Local SHA-256 verification passed. Game version and runtime compatibility are not confirmed."
            case .failure(let error): status = error.localizedDescription
            }
            busy = false
        }
    }
}
