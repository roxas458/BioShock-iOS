#if canImport(Metal)
import Foundation
import Metal

public enum MetalRenderError: Error, Equatable {
    case unavailable, invalidTarget, unsupportedVertexLayout, resourceCreation, commandFailure(String)
}
public struct MetalImage: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public let bgra: Data
    public let drawCount: Int
    public func pixel(x: Int, y: Int) -> [UInt8]? {
        guard x >= 0, x < width, y >= 0, y < height else { return nil }
        let start = (y * width + x) * 4
        return Array(bgra[start..<(start + 4)])
    }
}
public enum MetalStateMapping {
    public static func clearColor(_ argb: UInt32) -> MTLClearColor {
        MTLClearColor(red: Double((argb >> 16) & 255) / 255,
                      green: Double((argb >> 8) & 255) / 255,
                      blue: Double(argb & 255) / 255,
                      alpha: Double((argb >> 24) & 255) / 255)
    }
    public static func compare(_ value: LegacyCompare) -> MTLCompareFunction {
        switch value {
        case .never: return .never
        case .less: return .less
        case .equal: return .equal
        case .lessEqual: return .lessEqual
        case .greater: return .greater
        case .notEqual: return .notEqual
        case .greaterEqual: return .greaterEqual
        case .always: return .always
        }
    }
    public static func blend(_ value: LegacyBlend) -> MTLBlendFactor {
        switch value {
        case .zero: return .zero
        case .one: return .one
        case .sourceColor: return .sourceColor
        case .inverseSourceColor: return .oneMinusSourceColor
        case .sourceAlpha: return .sourceAlpha
        case .inverseSourceAlpha: return .oneMinusSourceAlpha
        case .destinationAlpha: return .destinationAlpha
        case .inverseDestinationAlpha: return .oneMinusDestinationAlpha
        case .destinationColor: return .destinationColor
        case .inverseDestinationColor: return .oneMinusDestinationColor
        }
    }
    public static func cull(_ value: LegacyCull) -> MTLCullMode {
        // Front winding is explicitly clockwise in the render encoder.
        // This is a fixture convention, not a verified D3D9 viewport mapping.
        switch value {
        case .none: return .none
        case .clockwise: return .front
        case .counterClockwise: return .back
        }
    }
}

// One owner per renderer, offscreen validation only. The SwiftUI caller
// constructs it on a worker task and does not share it between tasks.
public final class MetalRenderer {
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let vertex: MTLFunction
    private let fragment: MTLFunction
    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct VertexIn { float3 position [[attribute(0)]]; };
    struct VertexOut { float4 position [[position]]; float2 uv; };
    vertex VertexOut fixture_vertex(VertexIn in [[stage_in]]) {
        VertexOut out;
        out.position = float4(in.position, 1.0);
        out.uv = float2(in.position.x * 0.5 + 0.5, 0.5 - in.position.y * 0.5);
        return out;
    }
    fragment float4 fixture_fragment(VertexOut in [[stage_in]],
                                    texture2d<float> color [[texture(0)]]) {
        constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::nearest);
        return color.sample(s, in.uv);
    }
    """
    public init(device: MTLDevice? = MTLCreateSystemDefaultDevice()) throws {
        guard let device, let queue = device.makeCommandQueue() else { throw MetalRenderError.unavailable }
        self.device = device
        self.queue = queue
        let library = try device.makeLibrary(source: Self.shader, options: nil)
        guard let vertex = library.makeFunction(name: "fixture_vertex"),
              let fragment = library.makeFunction(name: "fixture_fragment") else { throw MetalRenderError.resourceCreation }
        self.vertex = vertex
        self.fragment = fragment
    }

    private func buffer(_ bytes: Data) throws -> MTLBuffer {
        let result = bytes.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> MTLBuffer? in
            guard let pointer = raw.baseAddress, !raw.isEmpty else { return nil }
            return device.makeBuffer(bytes: pointer, length: raw.count, options: .storageModeShared)
        }
        guard let result else { throw MetalRenderError.resourceCreation }
        return result
    }
    private func texture(_ image: GraphicsTexture?) throws -> MTLTexture {
        let w = image?.width ?? 1, h = image?.height ?? 1
        let data = image?.bgra ?? Data([255, 255, 255, 255])
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        desc.storageMode = .shared
        desc.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: desc) else { throw MetalRenderError.resourceCreation }
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            if let pointer = raw.baseAddress {
                texture.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: pointer, bytesPerRow: w * 4)
            }
        }
        return texture
    }
    private func pipeline(_ state: GraphicsState) throws -> MTLRenderPipelineState {
        let layout = MTLVertexDescriptor()
        layout.attributes[0].format = .float3
        layout.attributes[0].offset = 0
        layout.attributes[0].bufferIndex = 0
        layout.layouts[0].stride = 12
        layout.layouts[0].stepFunction = .perVertex
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = vertex
        desc.fragmentFunction = fragment
        desc.vertexDescriptor = layout
        desc.depthAttachmentPixelFormat = .depth32Float
        let color = desc.colorAttachments[0]!
        color.pixelFormat = .bgra8Unorm
        color.isBlendingEnabled = state.blendEnabled
        color.sourceRGBBlendFactor = MetalStateMapping.blend(state.sourceBlend)
        color.destinationRGBBlendFactor = MetalStateMapping.blend(state.destinationBlend)
        color.sourceAlphaBlendFactor = MetalStateMapping.blend(state.sourceBlend)
        color.destinationAlphaBlendFactor = MetalStateMapping.blend(state.destinationBlend)
        return try device.makeRenderPipelineState(descriptor: desc)
    }
    public func render(_ frame: GraphicsFrame, width: Int = 256, height: Int = 256) throws -> MetalImage {
        guard (1...1024).contains(width), (1...1024).contains(height) else { throw MetalRenderError.invalidTarget }
        guard frame.draws.allSatisfy({ $0.vertexStride == 12 }) else { throw MetalRenderError.unsupportedVertexLayout }

        let targetDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        targetDesc.storageMode = .private
        targetDesc.usage = .renderTarget
        let depthDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: width, height: height, mipmapped: false)
        depthDesc.storageMode = .private
        depthDesc.usage = .renderTarget
        // Align blit rows conservatively for device/desktop GPU compatibility.
        let rowBytes = ((width * 4 + 255) / 256) * 256
        guard let target = device.makeTexture(descriptor: targetDesc),
              let depth = device.makeTexture(descriptor: depthDesc),
              let readback = device.makeBuffer(length: rowBytes * height, options: .storageModeShared),
              let command = queue.makeCommandBuffer() else { throw MetalRenderError.resourceCreation }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MetalStateMapping.clearColor(frame.clearARGB)
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1
        guard let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { throw MetalRenderError.resourceCreation }
        encoder.setFrontFacing(.clockwise)
        do {
            for draw in frame.draws {
                let v = try buffer(draw.vertices)
                let i = try buffer(draw.indices)
                let t = try texture(draw.texture)
                encoder.setRenderPipelineState(try pipeline(draw.state))
                let ds = MTLDepthStencilDescriptor()
                ds.depthCompareFunction = draw.state.depthTest ? MetalStateMapping.compare(draw.state.compare) : .always
                ds.isDepthWriteEnabled = draw.state.depthTest && draw.state.depthWrite
                guard let depthState = device.makeDepthStencilState(descriptor: ds) else { throw MetalRenderError.resourceCreation }
                encoder.setDepthStencilState(depthState)
                encoder.setCullMode(MetalStateMapping.cull(draw.state.cull))
                encoder.setVertexBuffer(v, offset: 0, index: 0)
                encoder.setFragmentTexture(t, index: 0)
                let type: MTLIndexType = draw.indexFormat == .index16 ? .uint16 : .uint32
                encoder.drawIndexedPrimitives(type: .triangle, indexCount: draw.indexCount, indexType: type,
                                              indexBuffer: i, indexBufferOffset: draw.indexStart * draw.indexFormat.stride)
            }
        } catch {
            encoder.endEncoding()
            throw error
        }
        encoder.endEncoding()
        guard let blit = command.makeBlitCommandEncoder() else { throw MetalRenderError.resourceCreation }
        blit.copy(from: target, sourceSlice: 0, sourceLevel: 0,
                  sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0), sourceSize: MTLSize(width: width, height: height, depth: 1),
                  to: readback, destinationOffset: 0, destinationBytesPerRow: rowBytes, destinationBytesPerImage: rowBytes * height)
        blit.endEncoding()
        command.commit()
        command.waitUntilCompleted()
        guard command.status == .completed else {
            throw MetalRenderError.commandFailure(command.error?.localizedDescription ?? "GPU command did not complete")
        }
        var pixels = Data()
        pixels.reserveCapacity(width * height * 4)
        for y in 0..<height {
            pixels.append(readback.contents().advanced(by: y * rowBytes).assumingMemoryBound(to: UInt8.self), count: width * 4)
        }
        return MetalImage(width: width, height: height, bgra: pixels, drawCount: frame.draws.count)
    }
}

public enum MetalProbe {
    public static func run() throws -> MetalImage {
        try MetalRenderer().render(GraphicsProbe.frame())
    }
    public static func validate(_ image: MetalImage) -> Bool {
        guard let center = image.pixel(x: image.width / 2, y: image.height / 2),
              let corner = image.pixel(x: 0, y: 0), image.drawCount == 1 else { return false }
        return zip(center, [32,128,255,255]).allSatisfy { abs(Int($0.0) - $0.1) <= 1 }
            && zip(corner, [32,24,16,255]).allSatisfy { abs(Int($0.0) - $0.1) <= 1 }
    }
}
#endif
