import CoreMotion
import Foundation

/// Reads the phone's tilt for «En la frente»: screen down means «got it», screen up means «pass».
/// Gravity only (no permission needed), 30 readings a second, delivered on the main queue.
@MainActor
final class TiltSensor {
    private let manager = CMMotionManager()
    private var detector = Forehead.TiltDetector()
    var onTilt: ((Forehead.Tilt) -> Void)?

    var isAvailable: Bool { manager.isDeviceMotionAvailable && !LaunchOptions.isUITesting }

    func start() {
        guard isAvailable, !manager.isDeviceMotionActive else { return }
        detector = Forehead.TiltDetector()
        manager.deviceMotionUpdateInterval = 1.0 / 30
        let handler: CMDeviceMotionHandler = { @Sendable [weak self] motion, _ in
            guard let z = motion?.gravity.z else { return }
            MainActor.assumeIsolated { self?.feed(z) }
        }
        manager.startDeviceMotionUpdates(to: .main, withHandler: handler)
    }

    func stop() {
        guard manager.isDeviceMotionActive else { return }
        manager.stopDeviceMotionUpdates()
    }

    private func feed(_ z: Double) {
        if let tilt = detector.feed(z: z) { onTilt?(tilt) }
    }
}
