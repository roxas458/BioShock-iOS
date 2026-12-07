import Foundation
import XCTest
@testable import PortCore

final class GameModuleAuditTests: XCTestCase {
    func testMissingInputs() {
        let rows = GameModuleAudit.evaluate(nil)
        XCTAssertEqual(rows.count, 7)
        XCTAssertTrue(rows.allSatisfy { $0.status == .missing })
    }
    func testMatchingAndMismatch() {
        let files = GameModuleAudit.pins.map { GameFile(path: $0.path, size: $0.size, sha256: $0.sha256, packageMagic: nil) }
        let manifest = GameManifest(schema: 1, id: UUID(), importedAt: Date(), files: files)
        XCTAssertTrue(GameModuleAudit.evaluate(manifest).allSatisfy { $0.status == .matched })
        let bad = GameFile(path: files[0].path, size: 0, sha256: files[0].sha256, packageMagic: nil)
        let changed = GameManifest(schema: 1, id: UUID(), importedAt: Date(), files: [bad] + Array(files.dropFirst()))
        XCTAssertEqual(GameModuleAudit.evaluate(changed).first?.status, .mismatch)
    }
    func testAdapterIsNotGame() {
        XCTAssertEqual(RuntimeProbe.gameAdapterABI, 0)
        XCTAssertFalse(RuntimeProbe.gameModuleLinked)
    }
}
