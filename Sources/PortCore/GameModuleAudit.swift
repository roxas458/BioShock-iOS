import Foundation

public struct GameInputPin: Equatable, Sendable {
    public let path: String
    public let size: UInt64
    public let sha256: String
}
public enum GameInputStatus: String, Sendable {
    case missing, mismatch, matched
}
public struct GameInputResult: Identifiable, Sendable {
    public var id: String { pin.path }
    public let pin: GameInputPin
    public let status: GameInputStatus
}
public enum GameModuleAudit {
    // Fingerprint facts from upstream config/inputs.example.json; this is
    // an input inventory, NOT proof all runtime dependencies are available.
    public static let pins: [GameInputPin] = [
        GameInputPin(path: "Builds/Release/binkw32.dll", size: 193024, sha256: "603d0a96d1f27422f88d78b20ca525975ebe5e0d7667e62b98a3db80766702b4"),
        GameInputPin(path: "Builds/Release/Bioshock.exe", size: 9938296, sha256: "7f2ee821ad60eaf08322b4bc6ebbf839d7fe010b4d0255ec12b5be4a2966f7f6"),
        GameInputPin(path: "Builds/Release/d3dx10_33.dll", size: 443752, sha256: "b04e2b089656eae01a0071359f9d7fb040dea804c1b9d2379431864174259c2d"),
        GameInputPin(path: "Builds/Release/d3dx9_33.dll", size: 3495784, sha256: "c6b7b2ad7742dde5dd8d1a35fdc1c185e586e551ad9c74d3fb21759cd8ca4da8"),
        GameInputPin(path: "Builds/Release/gdf.dll", size: 235384, sha256: "d5dc2cf9462bef5b9716e03716b63253575e94d0ce3b711764874e6130adf71a"),
        GameInputPin(path: "Builds/Release/setres.exe", size: 884320, sha256: "8bf0eb8150f12400b217ff13a84ea5cd526f1bfb4c20ecacb049ff3ec091b7d7"),
        GameInputPin(path: "Builds/Release/xinput1_3.dll", size: 81768, sha256: "8d540d484ea41e374fd0107d55d253f87ded4ce780d515d8fd59bbe8c98970a7")
    ]
    public static func evaluate(_ manifest: GameManifest?) -> [GameInputResult] {
        pins.map { pin in
            let matches = manifest?.files.filter { $0.path.lowercased() == pin.path.lowercased() } ?? []
            let status: GameInputStatus
            if matches.isEmpty { status = .missing }
            else if matches.count == 1, matches[0].size == pin.size, matches[0].sha256 == pin.sha256 { status = .matched }
            else { status = .mismatch }
            return GameInputResult(pin: pin, status: status)
        }
    }
}
