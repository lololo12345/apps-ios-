import GameController
import QuartzCore
import SwiftUI

/// A mouse, keyboard or game controller connected to the iPhone (Bluetooth or cable) driving the desktop:
/// the mouse moves the pointer, clicks, right-clicks, drags and scrolls; a keyboard types and runs shortcuts
/// from any tab; a controller's left stick moves the pointer, A clicks, B right-clicks, the right stick scrolls.
@Observable @MainActor
final class Accessories {
    static let shared = Accessories()

    private(set) var mice: [String] = []
    private(set) var keyboard: String?
    private(set) var controllers: [String] = []

    var anyConnected: Bool { !mice.isEmpty || keyboard != nil || !controllers.isEmpty }

    @ObservationIgnored private var started = false
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var stickMove = CGVector.zero
    @ObservationIgnored private var stickScroll = CGVector.zero
    @ObservationIgnored private var stickLoop: Task<Void, Never>?

    private var desk: Desk { Desk.shared }
    private var enabled: Bool { desk.settings.useAccessories }

    func start() {
        guard !started, !LaunchOptions.isUITesting else { return }
        started = true
        let names: [Notification.Name] = [.GCMouseDidConnect, .GCMouseDidDisconnect, .GCKeyboardDidConnect, .GCKeyboardDidDisconnect,
                                          .GCControllerDidConnect, .GCControllerDidDisconnect]
        for name in names {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh(announce: true) }
            })
        }
        GCController.startWirelessControllerDiscovery {}
        refresh(announce: false)
    }

    /// Re-reads what is connected and (re)attaches the handlers.
    private func refresh(announce: Bool) {
        let newMice = GCMouse.mice().map { $0.vendorName ?? "Ratón" }
        let newKeyboard = GCKeyboard.coalesced.map { $0.vendorName ?? "Teclado" }
        let pads = GCController.controllers().filter { $0.extendedGamepad != nil || $0.microGamepad != nil }
        let newPads = pads.map { $0.vendorName ?? "Mando" }
        if announce {
            for m in newMice where !mice.contains(m) { desk.notify(.settings, "Ratón conectado", "\(m): mueve el puntero del monitor.") }
            if let k = newKeyboard, keyboard == nil { desk.notify(.settings, "Teclado conectado", "\(k): escribe y usa los atajos desde cualquier pestaña.") }
            for p in newPads where !controllers.contains(p) { desk.notify(.settings, "Mando conectado", "\(p): stick para el puntero, A clic, B clic derecho.") }
        }
        mice = newMice
        keyboard = newKeyboard
        controllers = newPads
        GCMouse.mice().forEach(attach)
        pads.forEach(attach)
    }

    // MARK: Mouse

    private func attach(_ mouse: GCMouse) {
        guard let input = mouse.mouseInput else { return }
        input.mouseMovedHandler = { @Sendable [weak self] _, dx, dy in
            MainActor.assumeIsolated { self?.mouseMoved(Double(dx), Double(dy)) }
        }
        input.leftButton.pressedChangedHandler = { @Sendable [weak self] _, _, pressed in
            MainActor.assumeIsolated { self?.left(pressed) }
        }
        input.rightButton?.pressedChangedHandler = { @Sendable [weak self] _, _, pressed in
            MainActor.assumeIsolated { if pressed { self?.right() } }
        }
        input.scroll.valueChangedHandler = { @Sendable [weak self] _, x, y in
            MainActor.assumeIsolated { self?.wheel(Double(x), Double(y)) }
        }
    }

    /// Gaming mice report up to 1000 moves a second; the screen shows 120. Moves are added up and applied at
    /// most once per frame, so hit-testing and hover run 120 times a second instead of 1000.
    @ObservationIgnored private var pendingMove = CGSize.zero
    @ObservationIgnored private var lastFlush: CFTimeInterval = 0
    @ObservationIgnored private var flushScheduled = false

    private func mouseMoved(_ dx: Double, _ dy: Double) {
        guard enabled else { return }
        let m = AccessoryMath.mouseMove(dx: dx, dy: dy, speed: desk.settings.mouseSpeed)
        pendingMove.width += m.x
        pendingMove.height += m.y
        guard !flushScheduled else { return }
        let wait = 1.0 / 120 - (CACurrentMediaTime() - lastFlush)
        if wait <= 0 {
            flushMove()
        } else {
            flushScheduled = true
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(wait))
                self?.flushMove()
            }
        }
    }

    private func flushMove() {
        flushScheduled = false
        lastFlush = CACurrentMediaTime()
        guard pendingMove != .zero else { return }
        let m = pendingMove
        pendingMove = .zero
        desk.input.move(by: m)
    }

    private func left(_ pressed: Bool) {
        guard enabled else { return }
        flushMove()     // press and release where the pointer really is
        if pressed { desk.input.down() } else { desk.input.up() }
    }

    private func right() {
        guard enabled else { return }
        desk.input.rightClick()
    }

    private func wheel(_ x: Double, _ y: Double) {
        guard enabled, x != 0 || y != 0 else { return }
        let w = AccessoryMath.wheel(x: x, y: y, natural: desk.settings.naturalScroll)
        desk.input.scroll(by: CGSize(width: w.x * desk.settings.scrollSpeed, height: w.y * desk.settings.scrollSpeed))
    }

    // MARK: Game controller

    private func attach(_ pad: GCController) {
        if let g = pad.extendedGamepad {
            g.leftThumbstick.valueChangedHandler = { @Sendable [weak self] _, x, y in
                MainActor.assumeIsolated { self?.stick(move: CGVector(dx: Double(x), dy: Double(y))) }
            }
            g.rightThumbstick.valueChangedHandler = { @Sendable [weak self] _, x, y in
                MainActor.assumeIsolated { self?.stick(scroll: CGVector(dx: Double(x), dy: Double(y))) }
            }
            g.buttonA.pressedChangedHandler = { @Sendable [weak self] _, _, pressed in
                MainActor.assumeIsolated { self?.left(pressed) }
            }
            g.buttonB.pressedChangedHandler = { @Sendable [weak self] _, _, pressed in
                MainActor.assumeIsolated { if pressed { self?.right() } }
            }
            g.buttonMenu.pressedChangedHandler = { @Sendable [weak self] _, _, pressed in
                MainActor.assumeIsolated { if pressed, self?.enabled == true { Desk.shared.perform(.launcher) } }
            }
            g.buttonOptions?.pressedChangedHandler = { @Sendable [weak self] _, _, pressed in
                MainActor.assumeIsolated { if pressed, self?.enabled == true { Desk.shared.perform(.missionControl) } }
            }
        } else if let g = pad.microGamepad {
            g.dpad.valueChangedHandler = { @Sendable [weak self] _, x, y in
                MainActor.assumeIsolated { self?.stick(move: CGVector(dx: Double(x), dy: Double(y))) }
            }
            g.buttonA.pressedChangedHandler = { @Sendable [weak self] _, _, pressed in
                MainActor.assumeIsolated { self?.left(pressed) }
            }
        }
    }

    private func stick(move: CGVector? = nil, scroll: CGVector? = nil) {
        guard enabled else { return }
        if let move { stickMove = move }
        if let scroll { stickScroll = scroll }
        let idle = hypot(stickMove.dx, stickMove.dy) < 0.12 && hypot(stickScroll.dx, stickScroll.dy) < 0.12
        if idle {
            stickLoop?.cancel()
            stickLoop = nil
        } else if stickLoop == nil {
            // Sticks report positions, not movements: a short loop turns the held position into motion,
            // and stops as soon as both sticks are back in the middle.
            stickLoop = Task { [weak self] in
                var last = Date()
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(8))
                    guard let self else { return }
                    let now = Date()
                    let dt = min(0.05, now.timeIntervalSince(last))
                    last = now
                    self.stickTick(dt)
                }
            }
        }
    }

    private func stickTick(_ dt: Double) {
        let v = AccessoryMath.stick(x: stickMove.dx, y: stickMove.dy, speed: desk.settings.mouseSpeed)
        if v.x != 0 || v.y != 0 { desk.input.move(by: CGSize(width: v.x * dt, height: v.y * dt)) }
        let s = AccessoryMath.stick(x: stickScroll.dx, y: stickScroll.dy, speed: 0.8)
        if s.x != 0 || s.y != 0 { desk.input.scroll(by: CGSize(width: s.x * dt, height: -s.y * dt)) }
    }
}
