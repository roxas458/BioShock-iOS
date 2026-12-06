import Foundation
import XCTest
@testable import PortCore

final class NativeRuntimeTests: XCTestCase {
    func testNativeHostFixture() throws {
        let report = try NativeRuntime.synthetic()
        XCTAssertEqual(report.nativeValue, 186)
        XCTAssertEqual(report.byteSum, 10)
        XCTAssertEqual(report.bytesRead, 4)
        XCTAssertEqual(report.guestBytesUsed, 8)
    }
    func testShortReadFails() {
        XCTAssertThrowsError(try NativeRuntime.run(path: "Content/Maps/test.bsm") { _, _, _ in Data([1]) })
    }
    func testOversizedReadFails() {
        XCTAssertThrowsError(try NativeRuntime.run(path: "Content/Maps/test.bsm") { _, _, _ in Data(repeating: 1, count: 5) })
    }
    func testCallbackFailure() {
        XCTAssertThrowsError(try NativeRuntime.run(path: "Content/Maps/test.bsm") { _, _, _ in throw GameDataError.invalid("Missing") })
    }
    private func fixture() throws -> (URL, RuntimeFiles) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let maps = root.appendingPathComponent("Content/Maps")
        try FileManager.default.createDirectory(at: maps, withIntermediateDirectories: true)
        try Data([1,2,3,4,5]).write(to: maps.appendingPathComponent("Sample.bsm"))
        let file = GameFile(path: "Content/Maps/Sample.bsm", size: 5, sha256: "", packageMagic: nil)
        let manifest = GameManifest(schema: 1, id: UUID(), importedAt: Date(), files: [file])
        return (root, try RuntimeFiles(generation: root, manifest: manifest))
    }
    func testRuntimeFileRead() throws {
        let (_, fs) = try fixture()
        XCTAssertEqual(try fs.read(path: "content/maps/sample.bsm", offset: 1, count: 3), Data([2,3,4]))
        XCTAssertEqual(try fs.read(path: "Content/Maps/Sample.bsm", offset: 4, count: 3), Data([5]))
    }
    func testRejectInvalidPaths() throws {
        let (_, fs) = try fixture()
        for path in ["../secret", "Content/../secret", "/Content/Maps/Sample.bsm", "C:/Content/Maps/Sample.bsm", "Content/Maps/other.bsm"] {
            XCTAssertThrowsError(try fs.read(path: path, offset: 0, count: 4))
        }
    }
    func testRejectInvalidRanges() throws {
        let (_, fs) = try fixture()
        XCTAssertThrowsError(try fs.read(path: "Content/Maps/Sample.bsm", offset: UInt64.max, count: 1))
        XCTAssertThrowsError(try fs.read(path: "Content/Maps/Sample.bsm", offset: 0, count: 1_048_577))
    }
    func testNativeReadsVirtualFile() throws {
        let (_, fs) = try fixture()
        let report = try NativeRuntime.run(path: "Content/Maps/Sample.bsm") { try fs.read(path: $0, offset: $1, count: $2) }
        XCTAssertEqual(report.byteSum, 10)
    }
    func testFileSizeChanged() throws {
        let (root, fs) = try fixture()
        try Data([1]).write(to: root.appendingPathComponent("Content/Maps/Sample.bsm"))
        XCTAssertThrowsError(try fs.read(path: "Content/Maps/Sample.bsm", offset: 0, count: 4))
    }
    func testSymlinkRejected() throws {
        let (root, fs) = try fixture()
        let file = root.appendingPathComponent("Content/Maps/Sample.bsm")
        let other = root.appendingPathComponent("other")
        try Data([1,2,3,4,5]).write(to: other)
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: other)
        XCTAssertThrowsError(try fs.read(path: "Content/Maps/Sample.bsm", offset: 0, count: 4))
    }
}
