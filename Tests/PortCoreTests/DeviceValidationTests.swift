import Foundation
import XCTest
@testable import PortCore

final class DeviceValidationTests: XCTestCase {
    private func session(physical: Bool = true, architecture: String = "ARM64") -> DeviceValidation {
        DeviceValidation(physicalIOS: physical, osVersion: "test", architecture: architecture,
                         gpu: "test", startedAt: Date(timeIntervalSince1970: 0))
    }
    private func report(metal: BootCheckStatus = .passed) -> BootReport {
        let ids: [BootCheckID] = [.architecture,.aot,.nativeHost,.graphics,.metal,.audio,.input]
        return BootReport(checks: ids.map { BootCheck($0, $0 == .metal ? metal : .passed, "fixture") },
                          createdAt: Date(timeIntervalSince1970: 1))
    }
    func testMissingEvidence() {
        var s = session()
        s.attach(report())
        XCTAssertFalse(s.deviceFoundationConfirmed)
    }
    func testAllManualChecks() {
        var s = session()
        s.attach(report())
        for check in DeviceManualCheck.allCases { s.record(.passed, for: check) }
        XCTAssertTrue(s.deviceFoundationConfirmed)
        XCTAssertFalse(s.report!.gameBootVerified)
        s.record(.failed, for: .audibleTone)
        XCTAssertFalse(s.deviceFoundationConfirmed)
    }
    func testSimulatorCannotPass() {
        var s = session(physical: false)
        s.attach(report())
        for check in DeviceManualCheck.allCases { s.record(.passed, for: check) }
        XCTAssertFalse(s.deviceFoundationConfirmed)
    }
    func testSkippedGPUCannotPass() {
        var s = session()
        s.attach(report(metal: .skipped))
        for check in DeviceManualCheck.allCases { s.record(.passed, for: check) }
        XCTAssertFalse(s.deviceFoundationConfirmed)
    }
    func testOldReportCannotPass() {
        var s = session()
        let old = BootReport(checks: report().checks, createdAt: Date(timeIntervalSince1970: -1))
        s.attach(old)
        for check in DeviceManualCheck.allCases { s.record(.passed, for: check) }
        XCTAssertFalse(s.deviceFoundationConfirmed)
    }
    func testJSONRoundtrip() throws {
        var s = session()
        s.attach(report())
        s.record(.passed, for: .touchLook)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try decoder.decode(DeviceValidation.self, from: Data(try s.json().utf8)), s)
    }
}
