// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "PortCore", platforms: [.iOS(.v16), .macOS(.v13)], products: [.library(name: "PortCore", targets: ["PortCore"])], targets: [.target(name: "NativeProbe", publicHeadersPath: "include"), .target(name: "PortCore", dependencies: ["NativeProbe"]), .testTarget(name: "PortCoreTests", dependencies: ["PortCore"])])
