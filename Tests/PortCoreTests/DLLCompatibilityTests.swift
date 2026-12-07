import XCTest
@testable import PortCore

final class DLLCompatibilityTests: XCTestCase {
    func testRegistrationAndDuplicateRejection() { XCTAssertEqual(DLLCompatibility.fixtureMask() & 1, 1) }
    func testCaseInsensitiveModuleNames() { XCTAssertEqual(DLLCompatibility.fixtureMask() & 2, 2) }
    func testCaseSensitiveExportNames() { XCTAssertEqual(DLLCompatibility.fixtureMask() & 4, 4) }
    func testOrdinalExports() { XCTAssertEqual(DLLCompatibility.fixtureMask() & 8, 8) }
    func testReferenceCounts() { XCTAssertEqual(DLLCompatibility.fixtureMask() & 16, 16) }
    func testMissingAndInvalidModules() { XCTAssertEqual(DLLCompatibility.fixtureMask() & 32, 32) }
    func testFailedInvocationAndLimits() { XCTAssertEqual(DLLCompatibility.fixtureMask() & 192, 192) }
    func testCompleteFixture() { XCTAssertTrue(DLLCompatibility.validate()); XCTAssertEqual(DLLCompatibility.actualGameDLLsLinked, 0) }
}
