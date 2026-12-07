import NativeProbe

public enum DLLCompatibility {
    public static let expectedMask: UInt32 = 255
    public static func fixtureMask() -> UInt32 { bs_module_fixture() }
    public static func validate() -> Bool { fixtureMask() == expectedMask }
    public static let actualGameDLLsLinked = 0
}
