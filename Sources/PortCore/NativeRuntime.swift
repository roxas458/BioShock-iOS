import Foundation
import NativeProbe

private final class RuntimeReadContext {
    let read: (String, UInt64, Int) throws -> Data
    init(_ read: @escaping (String, UInt64, Int) throws -> Data) { self.read = read }
}
public struct NativeRuntimeReport: Equatable, Sendable {
    public let nativeValue: UInt32
    public let byteSum: UInt32
    public let bytesRead: UInt32
    public let guestBytesUsed: UInt32
}

public enum NativeRuntime {
    public static let abiVersion: UInt32 = 1
    public static func run(path: String, read: @escaping (String, UInt64, Int) throws -> Data) throws -> NativeRuntimeReport {
        let context = RuntimeReadContext(read)
        return try withExtendedLifetime(context) {
            var host = bs_host_v1()
            host.abi_version = abiVersion
            host.struct_size = UInt32(MemoryLayout<bs_host_v1>.size)
            host.context = Unmanaged.passUnretained(context).toOpaque()
            host.read_file = { opaque, path, offset, destination, capacity, actual in
                guard let opaque, let path, let destination, let actual else { return -1 }
                actual.pointee = 0
                guard capacity <= 1_048_576 else { return -1 }
                let context = Unmanaged<RuntimeReadContext>.fromOpaque(opaque).takeUnretainedValue()
                do {
                    let bytes = try context.read(String(cString: path), offset, Int(capacity))
                    guard bytes.count <= Int(capacity) else { return -1 }
                    if !bytes.isEmpty { bytes.copyBytes(to: destination, count: bytes.count) }
                    actual.pointee = UInt32(bytes.count)
                    return 0
                } catch { return -1 }
            }
            var report = bs_runtime_report()
            let status = path.withCString { bs_runtime_run(&host, $0, &report) }
            guard status == 0 else { throw GameDataError.invalid("Native runtime probe failed: \(status)") }
            return NativeRuntimeReport(nativeValue: report.native_value, byteSum: report.byte_sum,
                                       bytesRead: report.bytes_read, guestBytesUsed: report.guest_bytes_used)
        }
    }
    public static func synthetic() throws -> NativeRuntimeReport {
        try run(path: "Content/Maps/probe.bsm") { path, offset, count in
            guard path == "Content/Maps/probe.bsm", offset == 0, count == 4 else {
                throw GameDataError.invalid("Unexpected fixture request")
            }
            return Data([1, 2, 3, 4])
        }
    }
    public static func installedMap(store: GameDataStore) throws -> NativeRuntimeReport {
        let manifest = try store.verify()
        guard let map = manifest.files.first(where: { $0.path.hasPrefix("Content/Maps/") && $0.path.lowercased().hasSuffix(".bsm") && $0.size >= 4 }) else {
            throw GameDataError.invalid("No map with a readable header")
        }
        let files = try RuntimeFiles(generation: store.root.appendingPathComponent(manifest.id.uuidString), manifest: manifest)
        return try run(path: map.path) { try files.read(path: $0, offset: $1, count: $2) }
    }
}
