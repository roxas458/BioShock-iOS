import SwiftUI
import Combine
import GameController
import PortCore

private struct TouchStick: View {
    let title: String
    let axis: InputAxis
    let update: (InputAxis) -> Void
    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().fill(Color.secondary.opacity(0.12))
                Circle().strokeBorder(Color.secondary.opacity(0.4), lineWidth: 1)
                Circle().fill(Color.accentColor.opacity(0.75))
                    .frame(width: 38, height: 38)
                    .offset(x: CGFloat(axis.x) * 40, y: -CGFloat(axis.y) * 40)
            }
            .frame(width: 120, height: 120)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    update(InputAxis(x: Float((value.location.x - 60) / 40),
                                     y: Float((60 - value.location.y) / 40)).normalized())
                }
                .onEnded { _ in update(.zero) })
            .accessibilityLabel(title)
            Text(title).font(.caption)
        }
    }
}

private struct ActionPad: View {
    let action: InputAction
    let active: Bool
    let change: (Bool) -> Void
    var body: some View {
        Text(action.rawValue.capitalized)
            .font(.caption.weight(.medium))
            .frame(minWidth: 62, minHeight: 44)
            .background(active ? Color.accentColor.opacity(0.35) : Color.secondary.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in change(true) }
                .onEnded { _ in change(false) })
            .accessibilityLabel(action.rawValue)
    }
}

struct TouchControlsPanel: View {
    @Environment(\.scenePhase) private var phase
    @AppStorage("input.sensitivity") private var sensitivity = 1.0
    @AppStorage("input.deadZone") private var deadZone = 0.15
    @AppStorage("input.invertY") private var invertY = false
    @AppStorage("input.leftHanded") private var leftHanded = false
    @State private var touch = InputSample()
    @State private var router = InputRouter()
    @State private var demo = InputDemo()
    @State private var latest: InputFrame?
    @State private var controllerName = "None"
    @State private var lastAction = "None"
    @State private var lastTick: Date?
    private let ticker = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Input sandbox — no game runtime")
                .font(.caption).foregroundStyle(.secondary)
            GeometryReader { geometry in
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.10))
                    Path { p in
                        p.move(to: CGPoint(x: geometry.size.width / 2, y: 0))
                        p.addLine(to: CGPoint(x: geometry.size.width / 2, y: geometry.size.height))
                        p.move(to: CGPoint(x: 0, y: geometry.size.height / 2))
                        p.addLine(to: CGPoint(x: geometry.size.width, y: geometry.size.height / 2))
                    }.stroke(Color.secondary.opacity(0.3))
                    Circle().fill(Color.accentColor)
                        .frame(width: 14, height: 14)
                        .position(x: geometry.size.width / 2 + CGFloat(demo.x) * max(0, geometry.size.width / 2 - 8),
                                  y: geometry.size.height / 2 - CGFloat(demo.y) * max(0, geometry.size.height / 2 - 8))
                }
            }.frame(height: 110)
            Text("Yaw \(Int(demo.yaw))° · Pitch \(Int(demo.pitch))°")
                .font(.caption.monospacedDigit())
            HStack {
                if leftHanded { lookStick; Spacer(); moveStick }
                else { moveStick; Spacer(); lookStick }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 68))], spacing: 8) {
                ForEach(InputAction.allCases, id: \.self) { action in
                    ActionPad(action: action, active: latest?.held.contains(action) == true || touch.held.contains(action)) { down in
                        guard phase == .active else { return }
                        if down { touch.held.insert(action) } else { touch.held.remove(action) }
                    }
                }
            }
            Text("Controller: \(controllerName)").font(.caption)
            Text("Last action: \(lastAction)").font(.caption)
            Text("Look sensitivity: \(sensitivity, specifier: "%.2f")")
            Slider(value: $sensitivity, in: 0.25...3, step: 0.05)
            Text("Dead zone: \(deadZone, specifier: "%.2f")")
            Slider(value: $deadZone, in: 0...0.5, step: 0.05)
            Toggle("Invert vertical look", isOn: $invertY)
            Toggle("Swap stick positions", isOn: $leftHanded)
                .onChange(of: leftHanded) { _ in clearInput() }
            Button("Reset input demo") { clearInput(); demo = InputDemo(); lastAction = "None" }
                .buttonStyle(.borderless)
        }
        .onReceive(ticker) { now in
            guard phase == .active else { return }
            let dt = Float(lastTick.map { now.timeIntervalSince($0) } ?? 0)
            lastTick = now
            let gamepad = controllerSample()
            let frame = router.sample(touch: touch, controller: gamepad,
                                      settings: InputSettings(deadZone: Float(deadZone), lookSensitivity: Float(sensitivity), invertY: invertY))
            latest = frame
            if !frame.pressed.isEmpty {
                lastAction = frame.pressed.map(\.rawValue).sorted().joined(separator: ", ")
            }
            demo.step(frame, seconds: dt)
        }
        .onChange(of: phase) { value in if value != .active { clearInput() } }
        .onDisappear { clearInput() }
    }

    private var moveStick: some View {
        TouchStick(title: "Move", axis: touch.move) { if phase == .active { touch.move = $0 } }
    }
    private var lookStick: some View {
        TouchStick(title: "Look", axis: touch.look) { if phase == .active { touch.look = $0 } }
    }
    private func clearInput() {
        touch = InputSample()
        latest = router.reset()
        lastTick = nil
    }
    private func controllerSample() -> InputSample {
        guard let controller = GCController.controllers().first(where: { $0.extendedGamepad != nil }),
              let pad = controller.extendedGamepad else {
            controllerName = "None"
            return InputSample()
        }
        controllerName = controller.vendorName ?? "Extended gamepad"
        var held = Set<InputAction>()
        if pad.buttonA.isPressed { held.insert(.jump) }
        if pad.buttonX.isPressed { held.insert(.interact) }
        if pad.buttonB.isPressed { held.insert(.crouch) }
        if pad.buttonMenu.isPressed { held.insert(.menu) }
        return InputSample(move: InputAxis(x: pad.leftThumbstick.xAxis.value, y: pad.leftThumbstick.yAxis.value),
                           look: InputAxis(x: pad.rightThumbstick.xAxis.value, y: pad.rightThumbstick.yAxis.value),
                           held: held)
    }
}
