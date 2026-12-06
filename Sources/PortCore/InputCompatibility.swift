import Foundation

public struct InputAxis: Equatable, Sendable {
    public let x: Float
    public let y: Float
    public init(x: Float = 0, y: Float = 0) {
        self.x = x
        self.y = y
    }
    public static let zero = InputAxis()
    public func normalized(deadZone: Float = 0) -> InputAxis {
        guard x.isFinite, y.isFinite else { return .zero }
        let px = Double(x), py = Double(y)
        let length = hypot(px, py)
        let zone = deadZone.isFinite ? Double(max(0, min(0.95, deadZone))) : 0
        guard length > zone, length > 0 else { return .zero }
        let magnitude = (min(length, 1) - zone) / (1 - zone)
        return InputAxis(x: Float(px / length * magnitude), y: Float(py / length * magnitude))
    }
}
public enum InputAction: String, CaseIterable, Codable, Hashable, Sendable {
    case interact, jump, crouch, menu
}
public struct InputSettings: Equatable, Sendable {
    public let deadZone: Float
    public let lookSensitivity: Float
    public let invertY: Bool
    public init(deadZone: Float = 0.15, lookSensitivity: Float = 1, invertY: Bool = false) {
        self.deadZone = deadZone.isFinite ? max(0, min(0.5, deadZone)) : 0.15
        self.lookSensitivity = lookSensitivity.isFinite ? max(0.25, min(3, lookSensitivity)) : 1
        self.invertY = invertY
    }
}
public struct InputSample: Equatable, Sendable {
    public var move: InputAxis
    public var look: InputAxis
    public var held: Set<InputAction>
    public init(move: InputAxis = .zero, look: InputAxis = .zero, held: Set<InputAction> = []) {
        self.move = move; self.look = look; self.held = held
    }
}
public struct InputFrame: Equatable, Sendable {
    public let move: InputAxis
    // Normalized look rate multiplied by sensitivity, not absolute camera angle.
    public let look: InputAxis
    public let held: Set<InputAction>
    public let pressed: Set<InputAction>
    public let released: Set<InputAction>
}
public struct InputRouter: Sendable {
    private var previous: Set<InputAction> = []
    public init() {}
    public mutating func sample(touch: InputSample, controller: InputSample,
                                settings: InputSettings = InputSettings()) -> InputFrame {
        let tm = touch.move.normalized(deadZone: settings.deadZone)
        let gm = controller.move.normalized(deadZone: settings.deadZone)
        let tl = touch.look.normalized(deadZone: settings.deadZone)
        let gl = controller.look.normalized(deadZone: settings.deadZone)
        // Touch wins independently per stick only when outside its dead zone.
        let move = tm == .zero ? gm : tm
        let rawLook = tl == .zero ? gl : tl
        let look = InputAxis(x: rawLook.x * settings.lookSensitivity,
                             y: rawLook.y * settings.lookSensitivity * (settings.invertY ? -1 : 1))
        let held = touch.held.union(controller.held)
        let result = InputFrame(move: move, look: look, held: held,
                                pressed: held.subtracting(previous), released: previous.subtracting(held))
        previous = held
        return result
    }
    public mutating func reset() -> InputFrame {
        sample(touch: InputSample(), controller: InputSample())
    }
}
public struct InputDemo: Equatable, Sendable {
    public private(set) var x: Float = 0
    public private(set) var y: Float = 0
    public private(set) var yaw: Float = 0
    public private(set) var pitch: Float = 0
    public init() {}
    public mutating func step(_ frame: InputFrame, seconds: Float) {
        guard seconds.isFinite, seconds > 0 else { return }
        let dt = min(seconds, 0.1)
        x = max(-1, min(1, x + frame.move.x * dt))
        y = max(-1, min(1, y + frame.move.y * dt))
        yaw = (yaw + frame.look.x * dt * 90).truncatingRemainder(dividingBy: 360)
        pitch = max(-85, min(85, pitch + frame.look.y * dt * 90))
    }
}
