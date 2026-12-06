import Foundation
import XCTest
@testable import PortCore

final class GameDataStoreTests: XCTestCase {
    private func fixture() throws -> (URL, URL) {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: base) }
        let source = base.appendingPathComponent("source")
        for path in ["Builds/Release", "Content/Maps"] {
            try FileManager.default.createDirectory(at: source.appendingPathComponent(path), withIntermediateDirectories: true)
        }
        var d = Data(repeating: 0, count: 90)
        d[0] = 0x4d; d[1] = 0x5a; d[60] = 64
        d[64] = 0x50; d[65] = 0x45; d[68] = 0x4c; d[69] = 1
        d[88] = 0x0b; d[89] = 1
        try d.write(to: source.appendingPathComponent("Builds/Release/Bioshock.exe"))
        try Data([0xc1, 0x83, 0x2a, 0x9e]).write(to: source.appendingPathComponent("Content/Maps/test.bsm"))
        return (source, base.appendingPathComponent("store"))
    }
    func testImportAndVerify() throws {
        let (source, root) = try fixture()
        let store = GameDataStore(root: root)
        XCTAssertNil(try store.installed())
        let manifest = try store.importGame(from: source)
        XCTAssertEqual(manifest.files.count, 2)
        XCTAssertEqual(manifest.mapCount, 1)
        XCTAssertEqual(manifest.executableSHA256?.count, 64)
        XCTAssertEqual(manifest.files.last?.packageMagic, "unreal-le")
        XCTAssertEqual(try GameDataStore(root: root).verify(), manifest)
    }
    func testTamperingDetected() throws {
        let (source, root) = try fixture()
        let store = GameDataStore(root: root)
        let m = try store.importGame(from: source)
        try Data([0, 0, 0, 0]).write(to: root.appendingPathComponent(m.id.uuidString).appendingPathComponent("Content/Maps/test.bsm"))
        XCTAssertThrowsError(try store.verify())
    }
    func testMissingMapPreservesPrevious() throws {
        let (source, root) = try fixture()
        let store = GameDataStore(root: root)
        let m = try store.importGame(from: source)
        try FileManager.default.removeItem(at: source.appendingPathComponent("Content/Maps/test.bsm"))
        XCTAssertThrowsError(try store.importGame(from: source))
        XCTAssertEqual(try store.verify(), m)
    }
    func testReimport() throws {
        let (source, root) = try fixture()
        let store = GameDataStore(root: root)
        let old = try store.importGame(from: source)
        let new = try store.importGame(from: source)
        XCTAssertNotEqual(old.id, new.id)
        XCTAssertEqual(try store.verify(), new)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent(old.id.uuidString).path))
    }
    func testSymlinkRejected() throws {
        let (source, root) = try fixture()
        try FileManager.default.createSymbolicLink(at: source.appendingPathComponent("Content/alias"), withDestinationURL: source.appendingPathComponent("Content/Maps/test.bsm"))
        XCTAssertThrowsError(try GameDataStore(root: root).importGame(from: source))
    }
    func testUnknownPackageMagicRecorded() throws {
        let (source, root) = try fixture()
        try Data([1, 2, 3, 4]).write(to: source.appendingPathComponent("Content/Maps/test.bsm"))
        let m = try GameDataStore(root: root).importGame(from: source)
        XCTAssertEqual(m.files.last?.packageMagic, "unknown:01020304")
    }
}
