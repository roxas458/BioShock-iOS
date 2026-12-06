import Foundation
import XCTest
@testable import PortCore

final class GameInspectorTests: XCTestCase {
    private func fixture(_ bytes: Data?) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        for path in ["Content/Maps", "Builds/Release"] {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(path), withIntermediateDirectories: true)
        }
        if let bytes { try bytes.write(to: root.appendingPathComponent("Builds/Release/Bioshock.exe")) }
        return root
    }
    private func pe() -> Data {
        var d = Data(repeating: 0, count: 90)
        d[0] = 0x4d; d[1] = 0x5a; d[60] = 64
        d[64] = 0x50; d[65] = 0x45; d[68] = 0x4c; d[69] = 1
        d[88] = 0x0b; d[89] = 1
        return d
    }
    func testSyntheticLayout() throws { XCTAssertTrue(GameInspector.inspect(root: try fixture(pe())).hasClassicLayout) }
    func testMissingExecutable() throws { XCTAssertFalse(GameInspector.inspect(root: try fixture(nil)).hasClassicLayout) }
    func testTruncatedHeader() throws { XCTAssertFalse(GameInspector.inspect(root: try fixture(Data([0x4d, 0x5a]))).hasClassicLayout) }
    func testWrongArchitecture() throws { var d = pe(); d[68] = 0x64; d[69] = 0x86; XCTAssertFalse(GameInspector.inspect(root: try fixture(d)).hasClassicLayout) }
    func testInvalidOffset() throws { var d = pe(); d[63] = 255; XCTAssertFalse(GameInspector.inspect(root: try fixture(d)).hasClassicLayout) }
    func testMissingMaps() throws { let r = try fixture(pe()); try FileManager.default.removeItem(at: r.appendingPathComponent("Content/Maps")); XCTAssertFalse(GameInspector.inspect(root:r).hasClassicLayout) }
}
