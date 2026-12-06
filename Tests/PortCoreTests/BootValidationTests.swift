import Foundation
import XCTest
@testable import PortCore

final class BootValidationTests: XCTestCase {
    func testMissingStoreBlocksGame() {
        let report = BootValidator.run(includeMetal: false)
        XCTAssertEqual(report.checks.count, BootCheckID.allCases.count)
        XCTAssertEqual(Set(report.checks.map { $0.id.rawValue }).count, report.checks.count)
        XCTAssertEqual(report.checks.first { $0.id == .gameData }?.status, .blocked)
        XCTAssertEqual(report.checks.first { $0.id == .gameModule }?.status, .blocked)
        XCTAssertEqual(report.checks.first { $0.id == .metal }?.status, .skipped)
        XCTAssertFalse(report.gameBootVerified)
        XCTAssertFalse(report.foundationPassed)
    }
    func testCPUFixtures() {
        let report = BootValidator.run(includeMetal: false)
        for id: BootCheckID in [.aot, .nativeHost, .graphics, .input] {
            XCTAssertEqual(report.checks.first { $0.id == id }?.status, .passed)
        }
    }
    func testFoundationDoesNotImplyGame() {
        let ids: [BootCheckID] = [.aot,.nativeHost,.graphics,.metal,.audio,.input]
        let report = BootReport(checks: ids.map { BootCheck($0,.passed,"fixture") })
        XCTAssertTrue(report.foundationPassed)
        XCTAssertFalse(report.gameBootVerified)
    }
    func testMissingAndDuplicateGates() {
        let all = BootCheckID.allCases.map { BootCheck($0,.passed,"simulated evidence") }
        XCTAssertFalse(BootReport(checks: Array(all.dropLast())).gameBootVerified)
        XCTAssertFalse(BootReport(checks: all + [all[0]]).gameBootVerified)
        XCTAssertFalse(BootReport(checks: all.map { $0.id == .gameModule ? BootCheck(.gameModule,.blocked,"missing") : $0 }).gameBootVerified)
    }
    func testReportJSON() throws {
        let report = BootReport(checks: [BootCheck(.gameModule,.blocked,"missing")], createdAt: Date(timeIntervalSince1970: 0))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try decoder.decode(BootReport.self, from: Data(try report.json().utf8)), report)
    }
    func testEmptyStore() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let report = BootValidator.run(store: GameDataStore(root: root), includeMetal: false)
        XCTAssertEqual(report.checks.first { $0.id == .gameBuild }?.status, .blocked)
        XCTAssertEqual(report.checks.first { $0.id == .mapRead }?.status, .blocked)
        XCTAssertFalse(report.gameBootVerified)
    }
}
