@_exported import Foundation
public struct CMAcceleration: Sendable { public var x: Double, y: Double, z: Double }
public final class CMDeviceMotion: NSObject, @unchecked Sendable { public var gravity: CMAcceleration { .init(x: 0, y: 0, z: 0) }; public var userAcceleration: CMAcceleration { gravity } }
public typealias CMDeviceMotionHandler = (CMDeviceMotion?, (any Error)?) -> Void
public final class CMMotionManager: NSObject, @unchecked Sendable {
    public override init() {}
    public var isDeviceMotionAvailable: Bool { false }
    public var isDeviceMotionActive: Bool { false }
    public var deviceMotionUpdateInterval: TimeInterval = 0
    public func startDeviceMotionUpdates(to queue: OperationQueue, withHandler handler: @escaping CMDeviceMotionHandler) {}
    public func startDeviceMotionUpdates() {}
    public func stopDeviceMotionUpdates() {}
    public var deviceMotion: CMDeviceMotion? { nil }
}
