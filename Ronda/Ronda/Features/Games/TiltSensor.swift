import CoreMotion
import Foundation

/// Reads the phone's tilt for «En la frente»: screen down means «got it», screen up means «pass».
/// Gravity only (no permission needed), 30 readings a second, delivered on the main queue.
@MainActor
final class TiltSensor {
    private var detector = Forehead.TiltDetector()
    /// A reading that was already on its way when it stopped is not one.
    private var isListening = false
    var onTilt: ((Forehead.Tilt) -> Void)?

    /// Gets the motion system out of bed while the rules are read, so that the round doesn't have to wait for it. Says whether the phone has one.
    func wakeUp() async -> Bool {
        guard !LaunchOptions.isUITesting else { return true }
        return await Motion.shared.isAvailable
    }

    func start() {
        guard !LaunchOptions.isUITesting, !isListening else { return }
        detector = Forehead.TiltDetector()
        isListening = true
        let reading: @MainActor @Sendable (Double) -> Void = { [weak self] z in self?.feed(z) }
        Self.inOrder { await Motion.shared.start(reading) }
    }

    func stop() {
        guard isListening else { return }
        isListening = false
        Self.inOrder { await Motion.shared.stop() }
    }

    private func feed(_ z: Double) {
        guard isListening, let tilt = detector.feed(z: z) else { return }
        onTilt?(tilt)
    }

    /// The last thing asked of the motion system: a stop never overtakes its start, not even that of another game.
    private static var last: Task<Void, Never>?

    private static func inOrder(_ step: @escaping @Sendable () async -> Void) {
        let previous = last
        last = Task {
            await previous?.value
            await step()
        }
    }
}

/// The phone's motion system, away from the main thread: only asking whether there is one wakes it up, and that takes from a third of a second to
/// several, during which the screen would stand still. One for the whole app, as Apple asks: once awake, it stays so.
private actor Motion {
    static let shared = Motion()
    private lazy var manager = CMMotionManager()

    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    func start(_ reading: @escaping @MainActor @Sendable (Double) -> Void) {
        guard isAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30
        let handler: CMDeviceMotionHandler = { @Sendable motion, _ in
            guard let z = motion?.gravity.z else { return }
            MainActor.assumeIsolated { reading(z) }
        }
        manager.startDeviceMotionUpdates(to: .main, withHandler: handler)
    }

    func stop() {
        guard manager.isDeviceMotionActive else { return }
        manager.stopDeviceMotionUpdates()
    }
}
