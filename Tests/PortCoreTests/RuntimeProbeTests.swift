import XCTest
@testable import PortCore

final class RuntimeProbeTests: XCTestCase {
    func testNativeFixture() { XCTAssertEqual(RuntimeProbe.run(), RuntimeProbe.expected) }
    func testNoGameModule() { XCTAssertFalse(RuntimeProbe.gameModuleLinked) }
    func testKnownExecutable() {
        let f = GameFile(path: "Builds/Release/Bioshock.exe", size: GameBuildCatalog.gog127339Size, sha256: GameBuildCatalog.gog127339SHA256, packageMagic: nil)
        XCTAssertEqual(GameBuildCatalog.classify(f), .knownExecutable)
    }
    func testWrongSize() {
        let f = GameFile(path: "Builds/Release/Bioshock.exe", size: 1, sha256: GameBuildCatalog.gog127339SHA256, packageMagic: nil)
        XCTAssertEqual(GameBuildCatalog.classify(f), .unknownExecutable)
    }
    func testWrongDigest() {
        let f = GameFile(path: "Builds/Release/Bioshock.exe", size: GameBuildCatalog.gog127339Size, sha256: String(repeating: "0", count: 64), packageMagic: nil)
        XCTAssertEqual(GameBuildCatalog.classify(f), .unknownExecutable)
    }
    func testNoImport() { XCTAssertEqual(GameBuildCatalog.classify(nil), .notImported) }
}
