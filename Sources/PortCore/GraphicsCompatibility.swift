import Foundation

// Deliberately limited D3D9-inspired recording API, not IDirect3DDevice9.
public enum GraphicsError: Error, Equatable {
    case unsupportedFormat, invalidSize, budgetExceeded, invalidHandle, invalidState, invalidDraw
}
public enum LegacyTextureFormat: UInt32, Sendable {
    case a8r8g8b8 = 21, x8r8g8b8 = 22
    // D3D9 little-endian ARGB memory is BGRA. XRGB needs opaque alpha.
    public func bgra(_ data: Data, width: Int, height: Int, pitch: Int) throws -> Data {
        guard (1...4096).contains(width), (1...4096).contains(height),
              pitch >= width * 4, pitch <= 65536,
              data.count == pitch * height else { throw GraphicsError.invalidSize }
        let bytes = [UInt8](data)
        var result = [UInt8]()
        result.reserveCapacity(width * height * 4)
        for y in 0..<height {
            let start = y * pitch
            for x in 0..<width {
                let i = start + x * 4
                result.append(contentsOf: [bytes[i], bytes[i+1], bytes[i+2], self == .x8r8g8b8 ? 255 : bytes[i+3]])
            }
        }
        return Data(result)
    }
}
public enum LegacyIndexFormat: UInt32, Sendable {
    case index16 = 101, index32 = 102
    var stride: Int { self == .index16 ? 2 : 4 }
}
public enum LegacyCompare: UInt32, Sendable {
    case never = 1, less, equal, lessEqual, greater, notEqual, greaterEqual, always
}
public enum LegacyCull: UInt32, Sendable {
    case none = 1, clockwise, counterClockwise
}
public enum LegacyBlend: UInt32, Sendable {
    case zero = 1, one, sourceColor, inverseSourceColor, sourceAlpha, inverseSourceAlpha, destinationAlpha, inverseDestinationAlpha, destinationColor, inverseDestinationColor
}
public struct GraphicsState: Equatable, Sendable {
    public var depthTest = true
    public var depthWrite = true
    public var compare: LegacyCompare = .lessEqual
    public var cull: LegacyCull = .counterClockwise
    public var blendEnabled = false
    public var sourceBlend: LegacyBlend = .one
    public var destinationBlend: LegacyBlend = .zero
    public init() {}
}
public struct GraphicsTexture: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public let bgra: Data
}
public struct GraphicsDraw: Equatable, Sendable {
    public let vertices: Data
    public let vertexStride: Int
    public let indices: Data
    public let indexFormat: LegacyIndexFormat
    public let indexStart: Int
    public let indexCount: Int
    public let texture: GraphicsTexture?
    public let state: GraphicsState
}
public struct GraphicsFrame: Equatable, Sendable {
    public let clearARGB: UInt32
    public let draws: [GraphicsDraw]
    public var triangleCount: Int { draws.reduce(0) { $0 + $1.indexCount / 3 } }
}

// One owner/serial thread. Immutable snapshots survive resource destruction.
// All buffers are CPU-side; nothing here submits GPU work.
public final class GraphicsRecorder {
    private enum Resource {
        case vertices(Data, Int)
        case indices(Data, LegacyIndexFormat)
        case texture(GraphicsTexture)
        var cost: Int {
            switch self {
            case .vertices(let data, _), .indices(let data, _): return data.count
            case .texture(let texture): return texture.bgra.count
            }
        }
    }
    private var resources = [UInt32: Resource]()
    private var next: UInt32 = 1
    private var liveBytes = 0
    private let budget: Int
    private var draws: [GraphicsDraw]? = nil
    private var recordedBytes = 0
    private var clear: UInt32 = 0
    public var state = GraphicsState()
    public init(budget: Int = 32 * 1024 * 1024) { self.budget = max(0, min(budget, 128 * 1024 * 1024)) }

    private func reserve(_ cost: Int) throws {
        guard cost <= budget - liveBytes - recordedBytes, resources.count < 4096,
              next < UInt32.max else { throw GraphicsError.budgetExceeded }
    }
    private func insert(_ resource: Resource) throws -> UInt32 {
        try reserve(resource.cost)
        let handle = next
        next += 1
        resources[handle] = resource
        liveBytes += resource.cost
        return handle
    }
    public func createVertices(_ data: Data, stride: Int) throws -> UInt32 {
        guard (4...256).contains(stride), !data.isEmpty, data.count % stride == 0 else { throw GraphicsError.invalidSize }
        return try insert(.vertices(data, stride))
    }
    public func createIndices(_ data: Data, d3dFormat: UInt32) throws -> UInt32 {
        guard let format = LegacyIndexFormat(rawValue: d3dFormat) else { throw GraphicsError.unsupportedFormat }
        guard !data.isEmpty, data.count % format.stride == 0 else { throw GraphicsError.invalidSize }
        return try insert(.indices(data, format))
    }
    public func createTexture(_ data: Data, width: Int, height: Int, pitch: Int, d3dFormat: UInt32) throws -> UInt32 {
        guard let format = LegacyTextureFormat(rawValue: d3dFormat) else { throw GraphicsError.unsupportedFormat }
        guard (1...4096).contains(width), (1...4096).contains(height) else { throw GraphicsError.invalidSize }
        try reserve(width * height * 4)
        let bgra = try format.bgra(data, width: width, height: height, pitch: pitch)
        return try insert(.texture(GraphicsTexture(width: width, height: height, bgra: bgra)))
    }
    public func destroy(_ handle: UInt32) throws {
        guard let resource = resources.removeValue(forKey: handle) else { throw GraphicsError.invalidHandle }
        liveBytes -= resource.cost
    }
    public func beginFrame(clearARGB: UInt32) throws {
        guard draws == nil else { throw GraphicsError.invalidState }
        clear = clearARGB
        recordedBytes = 0
        draws = []
    }
    public func drawTriangles(vertices: UInt32, indices: UInt32, texture: UInt32? = nil, start: Int, triangles: Int) throws {
        guard let frame = draws else { throw GraphicsError.invalidState }
        guard frame.count < 2048 else { throw GraphicsError.budgetExceeded }
        guard case let .vertices(v, stride)? = resources[vertices],
              case let .indices(i, format)? = resources[indices] else { throw GraphicsError.invalidHandle }
        var image: GraphicsTexture?
        if let texture {
            guard case let .texture(t)? = resources[texture] else { throw GraphicsError.invalidHandle }
            image = t
        }
        let available = i.count / format.stride
        guard start >= 0, start <= available, triangles > 0,
              triangles <= (available - start) / 3 else { throw GraphicsError.invalidDraw }
        let count = triangles * 3
        let cost = v.count + i.count + (image?.bgra.count ?? 0)
        guard cost <= budget - liveBytes - recordedBytes else { throw GraphicsError.budgetExceeded }
        let vertexCount = v.count / stride
        try i.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            for n in start..<(start + count) {
                let offset = n * format.stride
                var index: UInt32 = 0
                for b in 0..<format.stride { index |= UInt32(bytes[offset + b]) << (8 * b) }
                guard UInt64(index) < UInt64(vertexCount) else { throw GraphicsError.invalidDraw }
            }
        }
        draws?.append(GraphicsDraw(vertices: v, vertexStride: stride, indices: i, indexFormat: format,
                                   indexStart: start, indexCount: count, texture: image, state: state))
        recordedBytes += cost
    }
    public func endFrame() throws -> GraphicsFrame {
        guard let frame = draws else { throw GraphicsError.invalidState }
        draws = nil
        recordedBytes = 0
        return GraphicsFrame(clearARGB: clear, draws: frame)
    }
    public func cancelFrame() { draws = nil; recordedBytes = 0 }
}
public enum GraphicsProbe {
    public static func frame() throws -> GraphicsFrame {
        let recorder = GraphicsRecorder()
        // Original synthetic float32 XYZ positions, little endian, not game data.
        let positions: [Float] = [-0.6, -0.5, 0.5, 0.6, -0.5, 0.5, 0, 0.6, 0.5]
        var vertices = Data()
        for value in positions {
            var bits = value.bitPattern.littleEndian
            withUnsafeBytes(of: &bits) { vertices.append(contentsOf: $0) }
        }
        let v = try recorder.createVertices(vertices, stride: 12)
        let i = try recorder.createIndices(Data([0,0,1,0,2,0]), d3dFormat: 101)
        let t = try recorder.createTexture(Data([32,128,255,255]), width: 1, height: 1, pitch: 4, d3dFormat: 21)
        recorder.state.cull = .none
        try recorder.beginFrame(clearARGB: 0xff101820)
        try recorder.drawTriangles(vertices: v, indices: i, texture: t, start: 0, triangles: 1)
        return try recorder.endFrame()
    }
}
