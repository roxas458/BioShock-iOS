#if canImport(Metal)
import Foundation
import Metal
import XCTest
@testable import PortCore

final class MetalRendererTests: XCTestCase {
    func testClearColor() {
        let c = MetalStateMapping.clearColor(0xff102030)
        XCTAssertEqual(c.red, 16.0 / 255, accuracy: 0.00001)
        XCTAssertEqual(c.green, 32.0 / 255, accuracy: 0.00001)
        XCTAssertEqual(c.blue, 48.0 / 255, accuracy: 0.00001)
        XCTAssertEqual(c.alpha, 1)
    }
    func testStateMapping() {
        XCTAssertEqual(MetalStateMapping.compare(.lessEqual), .lessEqual)
        XCTAssertEqual(MetalStateMapping.compare(.always), .always)
        XCTAssertEqual(MetalStateMapping.blend(.inverseSourceAlpha), .oneMinusSourceAlpha)
        XCTAssertEqual(MetalStateMapping.cull(.none), .none)
    }
    func testImagePixelBounds() {
        let image = MetalImage(width: 1, height: 1, bgra: Data([1,2,3,4]), drawCount: 0)
        XCTAssertEqual(image.pixel(x: 0, y: 0), [1,2,3,4])
        XCTAssertNil(image.pixel(x: -1, y: 0))
        XCTAssertNil(image.pixel(x: 0, y: 1))
    }
    func testOffscreenTriangle() throws {
        guard MTLCreateSystemDefaultDevice() != nil else { throw XCTSkip("No Metal device") }
        let image = try MetalProbe.run()
        XCTAssertEqual(image.bgra.count, 256 * 256 * 4)
        XCTAssertTrue(MetalProbe.validate(image))
    }
    func testOddWidthReadback() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("No Metal device") }
        let image = try MetalRenderer(device: device).render(GraphicsProbe.frame(), width: 257, height: 129)
        XCTAssertEqual(image.bgra.count, 257 * 129 * 4)
        XCTAssertTrue(MetalProbe.validate(image))
    }
    func testInvalidTarget() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("No Metal device") }
        let renderer = try MetalRenderer(device: device)
        XCTAssertThrowsError(try renderer.render(GraphicsProbe.frame(), width: 0))
    }
}
#endif
