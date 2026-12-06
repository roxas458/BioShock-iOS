import Foundation

public struct RuntimeFiles: Sendable {
    private let generation: URL
    private let inventory: [String: GameFile]
    public init(generation: URL, manifest: GameManifest) throws {
        self.generation = generation
        var entries = [String: GameFile]()
        for file in manifest.files {
            let key = try Self.key(file.path)
            guard entries.updateValue(file, forKey: key) == nil else {
                throw GameDataError.invalid("Duplicate runtime path")
            }
        }
        self.inventory = entries
    }
    private static func key(_ path: String) throws -> String {
        let normalized = path.replacingOccurrences(of: "\\", with: "/")
        let pieces = normalized.split(separator: "/", omittingEmptySubsequences: false)
        guard pieces.count >= 2, !normalized.contains(":"), !normalized.utf8.contains(0),
              pieces.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }),
              ["content", "builds"].contains(pieces[0].lowercased()) else {
            throw GameDataError.invalid("Invalid virtual file path")
        }
        return normalized.precomposedStringWithCanonicalMapping.lowercased()
    }
    public func read(path: String, offset: UInt64, count: Int) throws -> Data {
        guard count >= 0, count <= 1_048_576,
              let file = inventory[try Self.key(path)], offset <= file.size else {
            throw GameDataError.invalid("File or range not in runtime inventory")
        }
        let keys: Set<URLResourceKey> = [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey, .fileSizeKey]
        var url = generation
        let base = try url.resourceValues(forKeys: keys)
        guard base.isDirectory == true, base.isSymbolicLink != true else {
            throw GameDataError.invalid("Invalid generation directory")
        }
        let pieces = file.path.split(separator: "/")
        for (index, piece) in pieces.enumerated() {
            url = url.appendingPathComponent(String(piece))
            let values = try url.resourceValues(forKeys: keys)
            guard values.isSymbolicLink != true else { throw GameDataError.invalid("Runtime symlink rejected") }
            if index == pieces.count - 1 {
                guard values.isRegularFile == true, let size = values.fileSize,
                      size >= 0, UInt64(size) == file.size else {
                    throw GameDataError.invalid("Runtime file size changed")
                }
            } else if values.isDirectory != true { throw GameDataError.invalid("Invalid runtime directory") }
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try handle.seek(toOffset: offset)
        let expected = Int(min(UInt64(count), file.size - offset))
        if expected == 0 { return Data() }
        let data = try handle.read(upToCount: expected) ?? Data()
        guard data.count == expected else { throw GameDataError.invalid("Short runtime read") }
        return data
    }
}
