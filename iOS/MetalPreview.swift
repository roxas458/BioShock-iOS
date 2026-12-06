import SwiftUI
import CoreGraphics
import PortCore

struct MetalPreview: View {
    let image: MetalImage
    var body: some View {
        if let cg = makeImage() {
            Image(decorative: cg, scale: 1)
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .accessibilityLabel("Synthetic Metal GPU test triangle")
        } else {
            Text("Unable to display readback")
        }
    }
    private func makeImage() -> CGImage? {
        guard let provider = CGDataProvider(data: image.bgra as CFData) else { return nil }
        return CGImage(width: image.width, height: image.height,
                       bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: image.width * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo.byteOrder32Little.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue)),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
