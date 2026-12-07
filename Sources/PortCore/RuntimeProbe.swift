import NativeProbe

public enum RuntimeProbe {
    public static let expected: UInt32 = 186
    public static func run() -> UInt32 { bs_aot_probe() }
    public static var architecture: String {
        #if arch(arm64)
        return "ARM64"
        #elseif arch(x86_64)
        return "x86_64"
        #else
        return "other"
        #endif
    }
    public static var gameAdapterABI: UInt32 { bs_game_adapter_abi() }
    // A linked adapter is not yet a complete game module.
    public static var gameModuleLinked: Bool { false }
}

public enum GameBuildMatch: Equatable, Sendable {
    case notImported, knownExecutable, unknownExecutable
}

public enum GameBuildCatalog {
    // Reference: phys-winner/pc_decomp_bs1 config/inputs.example.json.
    // Matching only the main executable is not a full build validation.
    public static let gog127339SHA256 = "7f2ee821ad60eaf08322b4bc6ebbf839d7fe010b4d0255ec12b5be4a2966f7f6"
    public static let gog127339Size: UInt64 = 9_938_296
    public static func classify(_ file: GameFile?) -> GameBuildMatch {
        guard let file else { return .notImported }
        return file.path == "Builds/Release/Bioshock.exe" &&
            file.size == gog127339Size && file.sha256 == gog127339SHA256 ? .knownExecutable : .unknownExecutable
    }
    public static func label(_ manifest: GameManifest?) -> String {
        switch classify(manifest?.files.first { $0.path == "Builds/Release/Bioshock.exe" }) {
        case .notImported: return "Not imported"
        case .knownExecutable: return "GOG Classic 1.1 / 127339 executable matches reference"
        case .unknownExecutable: return "Unknown executable build"
        }
    }
}
