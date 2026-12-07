import Foundation
#if canImport(Metal)
import Metal
#endif
#if canImport(AVFoundation)
import AVFoundation
#endif

public enum BootCheckID: String, Codable, CaseIterable, Sendable {
    case architecture, aot, nativeHost, graphics, metal, audio, input
    case gameData, gameBuild, mapRead, gameModule, gameEntryPoint
}
public enum BootCheckStatus: String, Codable, Sendable {
    case passed, failed, blocked, skipped
}
public struct BootCheck: Codable, Equatable, Sendable, Identifiable {
    public let id: BootCheckID
    public let status: BootCheckStatus
    public let detail: String
    public init(_ id: BootCheckID, _ status: BootCheckStatus, _ detail: String) {
        self.id = id; self.status = status; self.detail = detail
    }
}
public struct BootReport: Codable, Equatable, Sendable {
    public let schema: Int
    public let version: String
    public let createdAt: Date
    public let checks: [BootCheck]
    public init(checks: [BootCheck], createdAt: Date = Date()) {
        self.schema = 1; self.version = "0.12.1"; self.createdAt = createdAt; self.checks = checks
    }
    private func allPassed(_ ids: [BootCheckID]) -> Bool {
        ids.allSatisfy { id in
            let matches = checks.filter { $0.id == id }
            return matches.count == 1 && matches[0].status == .passed
        }
    }
    public var foundationPassed: Bool {
        allPassed([.aot, .nativeHost, .graphics, .metal, .audio, .input])
    }
    // A verified synthetic foundation is not a game boot. These gates must
    // be backed by actual integration evidence in a future implementation.
    public var gameBootVerified: Bool {
        schema == 1 && version == "0.12.1" &&
        checks.count == BootCheckID.allCases.count &&
        allPassed(BootCheckID.allCases)
    }
    public var summary: String {
        if gameBootVerified { return "All recorded boot gates passed" }
        if foundationPassed { return "Foundation diagnostics passed; game boot not verified" }
        return "Foundation incomplete; game boot not verified"
    }
    public func json() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return String(decoding: try encoder.encode(self), as: UTF8.self)
    }
}

public enum BootValidator {
    private static func check(_ id: BootCheckID, _ work: () throws -> Bool,
                              success: String, failure: String) -> BootCheck {
        do {
            return try work() ? BootCheck(id, .passed, success) : BootCheck(id, .failed, failure)
        } catch { return BootCheck(id, .failed, String(describing: error)) }
    }

    // Serial, synchronous diagnostics. Call on a worker; no concurrent store
    // mutations. No real game launch or speaker output is attempted.
    public static func run(store: GameDataStore? = nil, includeMetal: Bool = true) -> BootReport {
        var checks: [BootCheck] = []
        #if os(iOS) && arch(arm64) && !targetEnvironment(simulator)
        checks.append(BootCheck(.architecture, .passed, "Physical iOS ARM64 target"))
        #else
        checks.append(BootCheck(.architecture, .skipped, "Host/simulator: \(RuntimeProbe.architecture); physical iOS not verified"))
        #endif
        checks.append(check(.aot, { RuntimeProbe.run() == RuntimeProbe.expected },
                            success: "Synthetic AOT value matches", failure: "AOT fixture mismatch"))
        checks.append(check(.nativeHost, {
            let r = try NativeRuntime.synthetic()
            return r.nativeValue == RuntimeProbe.expected && r.bytesRead == 4 &&
                r.byteSum == 10 && r.guestBytesUsed == 8 && WindowsCompatibility.validate() && DLLCompatibility.validate()
        }, success: "Synthetic Swift/C callback, arena roundtrip Win32-inspired host services and static module fixture", failure: "Host fixture mismatch"))
        checks.append(check(.graphics, {
            let f = try GraphicsProbe.frame()
            return f.triangleCount == 1 && f.draws.count == 1 &&
                f.draws.first?.texture?.bgra == Data([32,128,255,255])
        }, success: "Synthetic frame recorded", failure: "Graphics fixture mismatch"))
        #if canImport(Metal)
        if includeMetal, MTLCreateSystemDefaultDevice() != nil {
            checks.append(check(.metal, { MetalProbe.validate(try MetalProbe.run()) },
                                success: "Synthetic GPU pixel readback passed", failure: "GPU readback mismatch"))
        } else {
            checks.append(BootCheck(.metal, .skipped, "Metal disabled or no GPU available"))
        }
        #else
        checks.append(BootCheck(.metal, .skipped, "Metal unavailable"))
        #endif
        #if canImport(AVFoundation)
        checks.append(check(.audio, {
            let clip = try PCMMixer.mix(AudioFixture.clips(), gains: [1,0.5])
            let buffer = try NativeAudio.buffer(clip)
            return clip.frames == 24000 && buffer.frameLength == 24000 &&
                buffer.format.sampleRate == 48000 && buffer.floatChannelData != nil
        }, success: "Synthetic PCM buffer only; speaker output untested", failure: "Audio buffer mismatch"))
        #else
        checks.append(BootCheck(.audio, .skipped, "AVFoundation unavailable"))
        #endif
        checks.append(check(.input, {
            var router = InputRouter()
            let frame = router.sample(touch: InputSample(move: InputAxis(x: 1), held: [.interact]),
                                      controller: InputSample())
            let reset = router.reset()
            return frame.move == InputAxis(x: 1) && frame.pressed == [.interact] &&
                reset.move == .zero && reset.released == [.interact]
        }, success: "Synthetic input transition; physical controls untested", failure: "Input fixture mismatch"))

        var verified: GameManifest?
        if let store {
            do {
                if try store.installed() != nil {
                    let manifest = try store.verify()
                    verified = manifest
                    checks.append(BootCheck(.gameData, .passed, "\(manifest.files.count) files match local SHA-256 baseline"))
                } else {
                    checks.append(BootCheck(.gameData, .blocked, "No local game import"))
                }
            } catch {
                checks.append(BootCheck(.gameData, .failed, String(describing: error)))
            }
        } else {
            checks.append(BootCheck(.gameData, .blocked, "No game store supplied"))
        }
        if let manifest = verified, let store {
            let match = GameBuildCatalog.classify(manifest.files.first { $0.path == "Builds/Release/Bioshock.exe" })
            checks.append(BootCheck(.gameBuild, match == .knownExecutable ? .passed : .blocked,
                                    match == .knownExecutable ? "Main executable matches; \(GameModuleAudit.evaluate(manifest).filter { $0.status == .matched }.count)/7 reference inputs match; full runtime dependency ABI unverified" : "Executable fingerprint is not recognized"))
            checks.append(check(.mapRead, {
                guard let map = manifest.files.first(where: { $0.path.hasPrefix("Content/Maps/") && $0.path.lowercased().hasSuffix(".bsm") && $0.size >= 4 }) else { return false }
                let fs = try RuntimeFiles(generation: store.root.appendingPathComponent(manifest.id.uuidString), manifest: manifest)
                let expected = try fs.read(path: map.path, offset: 0, count: 4)
                let r = try NativeRuntime.run(path: map.path) { try fs.read(path: $0, offset: $1, count: $2) }
                return r.bytesRead == 4 && r.byteSum == expected.reduce(UInt32(0)) { $0 + UInt32($1) }
            }, success: "Four map bytes read through host ABI; not a loaded level", failure: "Map header read mismatch"))
        } else {
            checks.append(BootCheck(.gameBuild, .blocked, "Requires verified local files"))
            checks.append(BootCheck(.mapRead, .blocked, "Requires verified local files"))
        }
        // Never promote the AOT fixture to an actual game entry point.
        checks.append(BootCheck(.gameModule, .blocked, RuntimeProbe.gameAdapterABI == 0 ? "No local game adapter compiled" : "Adapter ABI present; complete game module not validated"))
        checks.append(BootCheck(.gameEntryPoint, .blocked, "Game entry point and dependency ABI not implemented"))
        return BootReport(checks: checks)
    }
}
