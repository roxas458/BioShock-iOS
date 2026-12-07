import XCTest
@testable import PortCore

final class WindowsCompatibilityTests: XCTestCase {
    func testIndependentFileHandles() { XCTAssertEqual(WindowsCompatibility.fixtureMask() & 3, 3) }
    func testSeekEOFAndOverflow() { XCTAssertEqual(WindowsCompatibility.fixtureMask() & 12, 12) }
    func testClosedHandleAndInvalidPath() { XCTAssertEqual(WindowsCompatibility.fixtureMask() & 48, 48) }
    func testMemoryBounds() { XCTAssertEqual(WindowsCompatibility.fixtureMask() & 64, 64) }
    func testMonotonicClock() { XCTAssertEqual(WindowsCompatibility.fixtureMask() & 128, 128) }
    func testCompleteFixture() { XCTAssertTrue(WindowsCompatibility.validate()) }
}
