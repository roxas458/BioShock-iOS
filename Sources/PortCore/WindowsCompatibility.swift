import NativeProbe

public enum WindowsCompatibility {
    public static let expectedMask: UInt32 = 255
    public static func fixtureMask() -> UInt32 { bs_win_fixture() }
    public static func validate() -> Bool { fixtureMask() == expectedMask }
    public static let implementedServices = [
        "Read-only virtual handles", "File size and bounded seeking", "Sequential reads and EOF",
        "Context-local error codes", "Aligned guest arena allocation", "Checked memory access",
        "Monotonic session clock"
    ]
}
