import Foundation
import CryptoKit

public struct GameFile: Codable, Equatable, Sendable {
    public let path: String
    public let size: UInt64
    public let sha256: String
    public let packageMagic: String?
}
public struct GameManifest: Codable, Equatable, Sendable {
    public let schema: Int
    public let id: UUID
    public let importedAt: Date
    public let files: [GameFile]
    public var totalBytes: UInt64 { files.reduce(0) { $0 + $1.size } }
    public var executableSHA256: String? { files.first { $0.path == "Builds/Release/Bioshock.exe" }?.sha256 }
    public var mapCount: Int { files.filter { $0.path.hasPrefix("Content/Maps/") && $0.path.lowercased().hasSuffix(".bsm") }.count }
    public var packageCount: Int { files.filter { $0.packageMagic != nil }.count }
}
public enum GameDataError: LocalizedError {
    case invalid(String)
    public var errorDescription: String? {
        switch self { case .invalid(let message): return message }
    }
}

// One writer per store. The UI serializes import and verification.
// A completed generation is activated only after verification and atomic pointer write.
public struct GameDataStore: Sendable {
    public let root: URL
    private let fm = FileManager.default
    public init(root: URL) { self.root = root }
    private var current: URL { root.appendingPathComponent("current.json") }

    public func installed() throws -> GameManifest? {
        guard fm.fileExists(atPath: current.path) else { return nil }
        let manifest = try JSONDecoder().decode(GameManifest.self, from: Data(contentsOf: current))
        guard manifest.schema == 1 else { throw GameDataError.invalid("Unsupported manifest schema") }
        return manifest
    }

    private func scan(_ base: URL) throws -> [(String, URL)] {
        var result = [(String, URL)]()
        for folder in ["Builds", "Content"] {
            let start = base.appendingPathComponent(folder, isDirectory: true)
            let keys: Set<URLResourceKey> = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey]
            let values = try start.resourceValues(forKeys: keys)
            guard values.isDirectory == true, values.isSymbolicLink != true else {
                throw GameDataError.invalid("Invalid folder: \(folder)")
            }
            var stack = [(folder, start)]
            while let (prefix, dir) = stack.popLast() {
                for url in try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: Array(keys)) {
                    let path = prefix + "/" + url.lastPathComponent
                    let v = try url.resourceValues(forKeys: keys)
                    guard v.isSymbolicLink != true else { throw GameDataError.invalid("Symbolic link rejected: \(path)") }
                    if v.isDirectory == true { stack.append((path, url)) }
                    else if v.isRegularFile == true { result.append((path, url)) }
                    else { throw GameDataError.invalid("Unsupported file: \(path)") }
                }
            }
        }
        let sorted = result.sorted { $0.0 < $1.0 }
        var seen = Set<String>()
        for (path, _) in sorted {
            guard seen.insert(path.precomposedStringWithCanonicalMapping.lowercased()).inserted else {
                throw GameDataError.invalid("Case-insensitive path collision: \(path)")
            }
        }
        return sorted
    }

    private func record(_ url: URL, path: String, copyTo destination: URL? = nil) throws -> GameFile {
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        var output: FileHandle?
        if let destination {
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard fm.createFile(atPath: destination.path, contents: nil) else {
                throw GameDataError.invalid("Cannot create \(path)")
            }
            output = try FileHandle(forWritingTo: destination)
        }
        defer { try? output?.close() }
        var hash = SHA256()
        var size: UInt64 = 0
        var first = Data()
        while let block = try input.read(upToCount: 1_048_576), !block.isEmpty {
            if first.count < 4 { first.append(contentsOf: block.prefix(4 - first.count)) }
            hash.update(data: block)
            size += UInt64(block.count)
            try output?.write(contentsOf: block)
        }
        try output?.synchronize()
        let ext = url.pathExtension.lowercased()
        let magic: String? = ["bsm", "u", "upk", "utx", "usx", "uax", "ukx"].contains(ext)
            ? (first.count == 4 ? (Array(first) == [0xc1, 0x83, 0x2a, 0x9e] ? "unreal-le" : "unknown:" + first.map { String(format: "%02x", Int($0)) }.joined()) : "truncated")
            : nil
        return GameFile(path: path, size: size, sha256: hash.finalize().map { String(format: "%02x", Int($0)) }.joined(), packageMagic: magic)
    }

    private func validate(_ base: URL, against manifest: GameManifest) throws {
        let records = try scan(base).map { try record($0.1, path: $0.0) }
        guard records == manifest.files else { throw GameDataError.invalid("File inventory or SHA-256 mismatch") }
        let inspection = GameInspector.inspect(root: base)
        guard inspection.hasClassicLayout else { throw GameDataError.invalid(inspection.issues.joined(separator: "\n")) }
    }

    public func verify() throws -> GameManifest {
        guard let manifest = try installed() else { throw GameDataError.invalid("No game imported") }
        try validate(root.appendingPathComponent(manifest.id.uuidString), against: manifest)
        return manifest
    }

    public func importGame(from source: URL) throws -> GameManifest {
        let sourcePath = source.resolvingSymlinksInPath().standardizedFileURL.path
        let targetPath = root.resolvingSymlinksInPath().standardizedFileURL.path
        guard sourcePath != targetPath, !targetPath.hasPrefix(sourcePath + "/"), !sourcePath.hasPrefix(targetPath + "/") else {
            throw GameDataError.invalid("Source and destination must not overlap")
        }
        let entries = try scan(source)
        let inspection = GameInspector.inspect(root: source)
        guard inspection.hasClassicLayout else { throw GameDataError.invalid(inspection.issues.joined(separator: "\n")) }
        guard entries.contains(where: { $0.0.hasPrefix("Content/Maps/") && $0.0.lowercased().hasSuffix(".bsm") }) else {
            throw GameDataError.invalid("No BSM map files found")
        }
        let previous = try installed()
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let id = UUID()
        let generation = root.appendingPathComponent(id.uuidString, isDirectory: true)
        try fm.createDirectory(at: generation, withIntermediateDirectories: false)
        do {
            let records = try entries.map { path, url in
                try record(url, path: path, copyTo: generation.appendingPathComponent(path))
            }
            let manifest = GameManifest(schema: 1, id: id, importedAt: Date(), files: records)
            try validate(generation, against: manifest)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(manifest).write(to: current, options: .atomic)
            if let previous { try? fm.removeItem(at: root.appendingPathComponent(previous.id.uuidString)) }
            return manifest
        } catch {
            try? fm.removeItem(at: generation)
            throw error
        }
    }
}
