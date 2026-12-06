import Foundation

public struct Inspection: Equatable, Sendable {
    public let issues: [String]
    public var hasClassicLayout: Bool { issues.isEmpty }
}

public enum GameInspector {
    // Layout/PE checks only. Does not verify exact game build, license, or playability.
    public static func inspect(root: URL) -> Inspection {
        let fm = FileManager.default
        var issues = [String]()
        for path in ["Content", "Content/Maps"] {
            var directory: ObjCBool = false
            if !fm.fileExists(atPath: root.appendingPathComponent(path).path, isDirectory: &directory) || !directory.boolValue {
                issues.append("Missing directory: \(path)")
            }
        }
        let exe = root.appendingPathComponent("Builds/Release/Bioshock.exe")
        do {
            let handle = try FileHandle(forReadingFrom: exe)
            defer { try? handle.close() }
            let header = try handle.read(upToCount: 64) ?? Data()
            guard header.count == 64, header[0] == 0x4d, header[1] == 0x5a else {
                return Inspection(issues: issues + ["Executable is not a valid DOS/PE header"])
            }
            let offset = (0..<4).reduce(UInt64(0)) { $0 | (UInt64(header[60 + $1]) << ($1 * 8)) }
            let length = try handle.seekToEnd()
            guard offset >= 64, offset <= length, length - offset >= 26 else {
                return Inspection(issues: issues + ["Invalid PE offset"])
            }
            try handle.seek(toOffset: offset)
            let pe = try handle.read(upToCount: 26) ?? Data()
            if pe.count != 26 || Array(pe.prefix(4)) != [0x50, 0x45, 0, 0] || pe[4] != 0x4c || pe[5] != 0x01 || pe[24] != 0x0b || pe[25] != 0x01 {
                issues.append("Expected an x86 PE32 executable")
            }
        } catch { issues.append("Cannot read Builds/Release/Bioshock.exe: \(error.localizedDescription)") }
        return Inspection(issues: issues)
    }
}
