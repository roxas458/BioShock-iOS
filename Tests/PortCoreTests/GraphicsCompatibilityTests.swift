import Foundation
import XCTest
@testable import PortCore

final class GraphicsCompatibilityTests: XCTestCase {
    func testFixture() throws {
        let f = try GraphicsProbe.frame()
        XCTAssertEqual(f.triangleCount, 1)
        XCTAssertEqual(f.draws.first?.vertices.count, 36)
        XCTAssertEqual(f.draws.first?.texture?.bgra, Data([32,128,255,255]))
    }
    func testPitchedARGB() throws {
        let result = try LegacyTextureFormat.a8r8g8b8.bgra(Data([1,2,3,4,0,0,0,0,5,6,7,8,0,0,0,0]), width: 1, height: 2, pitch: 8)
        XCTAssertEqual(result, Data([1,2,3,4,5,6,7,8]))
    }
    func testOpaqueXRGB() throws {
        XCTAssertEqual(try LegacyTextureFormat.x8r8g8b8.bgra(Data([1,2,3,0]), width: 1, height: 1, pitch: 4), Data([1,2,3,255]))
    }
    func testRejectFormat() {
        XCTAssertThrowsError(try GraphicsRecorder().createTexture(Data(), width: 1, height: 1, pitch: 4, d3dFormat: 0))
    }
    func testRejectPitch() {
        XCTAssertThrowsError(try LegacyTextureFormat.a8r8g8b8.bgra(Data([1,2,3]), width: 1, height: 1, pitch: 3))
    }
    func testBudget() {
        XCTAssertThrowsError(try GraphicsRecorder(budget: 4).createVertices(Data(repeating: 0, count: 8), stride: 4))
    }
    func testFrameLifecycle() throws {
        let g = GraphicsRecorder()
        XCTAssertThrowsError(try g.endFrame())
        try g.beginFrame(clearARGB: 0)
        XCTAssertThrowsError(try g.beginFrame(clearARGB: 0))
        g.cancelFrame()
        try g.beginFrame(clearARGB: 0)
        XCTAssertEqual(try g.endFrame().triangleCount, 0)
    }
    func testOutOfRangeIndex() throws {
        let g = GraphicsRecorder()
        let v = try g.createVertices(Data(repeating: 0, count: 12), stride: 4)
        let i = try g.createIndices(Data([0,0,1,0,3,0]), d3dFormat: 101)
        try g.beginFrame(clearARGB: 0)
        XCTAssertThrowsError(try g.drawTriangles(vertices: v, indices: i, start: 0, triangles: 1))
        XCTAssertEqual(try g.endFrame().triangleCount, 0)
    }
    func testIndex32AndSnapshot() throws {
        let g = GraphicsRecorder()
        let v = try g.createVertices(Data(repeating: 0, count: 12), stride: 4)
        let i = try g.createIndices(Data([0,0,0,0,1,0,0,0,2,0,0,0]), d3dFormat: 102)
        try g.beginFrame(clearARGB: 0)
        g.state.blendEnabled = true
        try g.drawTriangles(vertices: v, indices: i, start: 0, triangles: 1)
        g.state.blendEnabled = false
        try g.destroy(v)
        let frame = try g.endFrame()
        XCTAssertEqual(frame.draws.first?.state.blendEnabled, true)
        XCTAssertEqual(frame.draws.first?.vertices.count, 12)
    }
    func testRejectDestroyedHandle() throws {
        let g = GraphicsRecorder()
        let v = try g.createVertices(Data(repeating: 0, count: 12), stride: 4)
        let i = try g.createIndices(Data([0,0,1,0,2,0]), d3dFormat: 101)
        try g.destroy(v)
        try g.beginFrame(clearARGB: 0)
        XCTAssertThrowsError(try g.drawTriangles(vertices: v, indices: i, start: 0, triangles: 1))
    }
    func testOverflowRange() throws {
        let g = GraphicsRecorder()
        let v = try g.createVertices(Data(repeating: 0, count: 12), stride: 4)
        let i = try g.createIndices(Data([0,0,1,0,2,0]), d3dFormat: 101)
        try g.beginFrame(clearARGB: 0)
        XCTAssertThrowsError(try g.drawTriangles(vertices: v, indices: i, start: Int.max, triangles: Int.max))
    }
}
