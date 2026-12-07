import Foundation

public enum DeviceManualCheck: String, CaseIterable, Codable, Hashable, Sendable {
    case visibleTriangle, audibleTone, touchMovement, touchLook, suspendResume, relaunch
    public var label: String {
        switch self {
        case .visibleTriangle: return "Metal triangle visible"
        case .audibleTone: return "Diagnostic tone audible"
        case .touchMovement: return "Movement stick responds"
        case .touchLook: return "Look stick responds"
        case .suspendResume: return "Background and return works"
        case .relaunch: return "Close and reopen works"
        }
    }
}
public enum DeviceObservation: String, Codable, CaseIterable, Sendable {
    case untested, passed, failed
}
public struct DeviceValidation: Codable, Equatable, Sendable {
    public let schema: Int
    public let version: String
    public let startedAt: Date
    public let physicalIOS: Bool
    public let osVersion: String
    public let architecture: String
    public let gpu: String
    public private(set) var report: BootReport?
    public private(set) var observations: [String: DeviceObservation]
    public init(physicalIOS: Bool, osVersion: String, architecture: String, gpu: String,
                startedAt: Date = Date()) {
        self.schema = 1; self.version = "0.12.1"; self.startedAt = startedAt
        self.physicalIOS = physicalIOS; self.osVersion = osVersion
        self.architecture = architecture; self.gpu = gpu
        self.report = nil; self.observations = [:]
    }
    public mutating func record(_ observation: DeviceObservation, for check: DeviceManualCheck) {
        observations[check.rawValue] = observation
    }
    public func observation(_ check: DeviceManualCheck) -> DeviceObservation {
        observations[check.rawValue] ?? .untested
    }
    public mutating func attach(_ report: BootReport) { self.report = report }
    public var deviceFoundationConfirmed: Bool {
        guard physicalIOS, architecture == "ARM64", version == "0.12.1",
              let report, report.schema == 1, report.version == version,
              report.createdAt >= startedAt, report.foundationPassed,
              report.checks.filter({ $0.id == .architecture }).count == 1,
              report.checks.first(where: { $0.id == .architecture })?.status == .passed else { return false }
        return DeviceManualCheck.allCases.allSatisfy { observation($0) == .passed }
    }
    public func json() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return String(decoding: try encoder.encode(self), as: UTF8.self)
    }
}
