// Signatures of Metal that the apps use. See `tools/check_types.sh`.
import Foundation

public protocol MTLDevice: AnyObject, Sendable {}
public func MTLCreateSystemDefaultDevice() -> (any MTLDevice)? { nil }
