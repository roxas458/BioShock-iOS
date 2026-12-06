import XCTest
@testable import PortCore

final class InputCompatibilityTests: XCTestCase {
    func testDeadZone() {
        XCTAssertEqual(InputAxis(x: 0.1).normalized(deadZone: 0.15), .zero)
        XCTAssertEqual(InputAxis(x: 0.5).normalized(deadZone: 0).x, 0.5)
    }
    func testRadialClamp() {
        let a = InputAxis(x: 1, y: 1).normalized()
        XCTAssertEqual(a.x, 0.7071068, accuracy: 0.0001)
        XCTAssertEqual(a.y, a.x)
    }
    func testNonFiniteInput() {
        XCTAssertEqual(InputAxis(x: .infinity, y: 1).normalized(), .zero)
        XCTAssertEqual(InputAxis(x: .nan).normalized(), .zero)
    }
    func testSettingsClamp() {
        let s = InputSettings(deadZone: 9, lookSensitivity: -1)
        XCTAssertEqual(s.deadZone, 0.5)
        XCTAssertEqual(s.lookSensitivity, 0.25)
    }
    func testIndependentTouchPriority() {
        var r = InputRouter()
        let f = r.sample(touch: InputSample(move: InputAxis(x: 1)),
                         controller: InputSample(move: InputAxis(y: 1), look: InputAxis(x: -1)))
        XCTAssertEqual(f.move, InputAxis(x: 1))
        XCTAssertEqual(f.look, InputAxis(x: -1))
    }
    func testDeadZoneFallsBack() {
        var r = InputRouter()
        let f = r.sample(touch: InputSample(move: InputAxis(x: 0.01)),
                         controller: InputSample(move: InputAxis(y: 1)))
        XCTAssertEqual(f.move, InputAxis(y: 1))
    }
    func testSensitivityAndInvert() {
        var r = InputRouter()
        let f = r.sample(touch: InputSample(look: InputAxis(y: 1)), controller: InputSample(),
                         settings: InputSettings(lookSensitivity: 2, invertY: true))
        XCTAssertEqual(f.look, InputAxis(y: -2))
    }
    func testButtonEdgesAndSharedHold() {
        var r = InputRouter()
        let a = InputSample(held: [.interact])
        XCTAssertEqual(r.sample(touch: a, controller: a).pressed, [.interact])
        XCTAssertTrue(r.sample(touch: InputSample(), controller: a).released.isEmpty)
        let f = r.sample(touch: InputSample(), controller: InputSample())
        XCTAssertEqual(f.released, [.interact])
        XCTAssertTrue(f.held.isEmpty)
    }
    func testReset() {
        var r = InputRouter()
        _ = r.sample(touch: InputSample(move: InputAxis(x: 1), held: [.jump]), controller: InputSample())
        let f = r.reset()
        XCTAssertEqual(f.move, .zero)
        XCTAssertEqual(f.released, [.jump])
        XCTAssertTrue(r.reset().released.isEmpty)
    }
    func testDemoBounds() {
        var r = InputRouter()
        var d = InputDemo()
        let f = r.sample(touch: InputSample(move: InputAxis(x: 1), look: InputAxis(y: 1)), controller: InputSample())
        for _ in 0..<100 { d.step(f, seconds: 0.1) }
        XCTAssertEqual(d.x, 1)
        XCTAssertEqual(d.pitch, 85)
    }
    func testDeltaLimit() {
        var r = InputRouter()
        var d = InputDemo()
        let f = r.sample(touch: InputSample(move: InputAxis(x: 1)), controller: InputSample())
        d.step(f, seconds: .nan)
        XCTAssertEqual(d.x, 0)
        d.step(f, seconds: 10)
        XCTAssertEqual(d.x, 0.1, accuracy: 0.0001)
    }
}
