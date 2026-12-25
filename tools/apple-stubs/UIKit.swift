// Minimal stand-in for UIKit (plus the CoreGraphics and QuartzCore pieces the apps use): only signatures, so the
// screens can be type-checked on Linux. Nothing here runs.
@_exported import Foundation

public struct CGAffineTransform: Equatable, Sendable {
    public var a: CGFloat, b: CGFloat, c: CGFloat, d: CGFloat, tx: CGFloat, ty: CGFloat
    public init() { a = 1; b = 0; c = 0; d = 1; tx = 0; ty = 0 }
    public init(a: CGFloat, b: CGFloat, c: CGFloat, d: CGFloat, tx: CGFloat, ty: CGFloat) {
        self.a = a; self.b = b; self.c = c; self.d = d; self.tx = tx; self.ty = ty
    }
    public init(translationX: CGFloat, y: CGFloat) { self.init() }
    public init(scaleX: CGFloat, y: CGFloat) { self.init() }
    public init(rotationAngle: CGFloat) { self.init() }
    public static let identity = CGAffineTransform()
    public func concatenating(_ other: CGAffineTransform) -> CGAffineTransform { self }
    public func translatedBy(x: CGFloat, y: CGFloat) -> CGAffineTransform { self }
    public func scaledBy(x: CGFloat, y: CGFloat) -> CGAffineTransform { self }
    public func rotated(by angle: CGFloat) -> CGAffineTransform { self }
    public func inverted() -> CGAffineTransform { self }
}
extension CGPoint { public func applying(_ t: CGAffineTransform) -> CGPoint { self } }
public struct CATransform3D: Sendable {
    public var m34: CGFloat = 0
}
public let CATransform3DIdentity = CATransform3D()
public func CATransform3DMakeAffineTransform(_ m: CGAffineTransform) -> CATransform3D { CATransform3D() }
public func CATransform3DGetAffineTransform(_ t: CATransform3D) -> CGAffineTransform { .identity }
public func CATransform3DIsIdentity(_ t: CATransform3D) -> Bool { true }
extension NSValue {
    public convenience init(caTransform3D t: CATransform3D) { self.init(bytes: [0], objCType: "c") }
    public var caTransform3DValue: CATransform3D { CATransform3D() }
}
public func CATransform3DRotate(_ t: CATransform3D, _ angle: CGFloat, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> CATransform3D { t }
public func CATransform3DTranslate(_ t: CATransform3D, _ tx: CGFloat, _ ty: CGFloat, _ tz: CGFloat) -> CATransform3D { t }
public func CATransform3DScale(_ t: CATransform3D, _ sx: CGFloat, _ sy: CGFloat, _ sz: CGFloat) -> CATransform3D { t }
public enum CGLineCap: Sendable { case butt, round, square }
public enum CGLineJoin: Sendable { case miter, round, bevel }
public final class CGPath: @unchecked Sendable {}
public final class CGColor: Hashable, @unchecked Sendable { init() {}; public init(srgbRed: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {}; public var alpha: CGFloat { 1 }; public func copy(alpha: CGFloat) -> CGColor? { self }; public static func == (a: CGColor, b: CGColor) -> Bool { a === b }; public func hash(into hasher: inout Hasher) {} }
public final class CGImage: @unchecked Sendable { public var width: Int { 0 }; public var height: Int { 0 }; public var bitsPerComponent: Int { 8 }; public func cropping(to rect: CGRect) -> CGImage? { nil } }
public final class CGColorSpace: @unchecked Sendable {
    public static let sRGB = "sRGB", displayP3 = "displayP3", extendedSRGB = "extendedSRGB"
    public init?(name: String) {}
}
public enum CGImageAlphaInfo: UInt32, Sendable { case none, premultipliedLast, premultipliedFirst, last, first, noneSkipLast, noneSkipFirst, alphaOnly }
public struct CGBitmapInfo: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let floatComponents = Self(rawValue: 256), byteOrder16Little = Self(rawValue: 4096), byteOrder32Little = Self(rawValue: 8192), byteOrder32Big = Self(rawValue: 16384)
}
public enum CGInterpolationQuality: Sendable { case `default`, none, low, medium, high }
public final class CGContext {
    public init?(data: UnsafeMutableRawPointer?, width: Int, height: Int, bitsPerComponent: Int, bytesPerRow: Int, space: CGColorSpace, bitmapInfo: UInt32) {}
    public var data: UnsafeMutableRawPointer? { nil }
    public var bytesPerRow: Int { 0 }
    public var interpolationQuality: CGInterpolationQuality { get { .default } set {} }
    public func makeImage() -> CGImage? { nil }
    public func draw(_ image: CGImage, in rect: CGRect) {}
    public func clear(_ rect: CGRect) {}
    public func fill(_ rect: CGRect) {}
    public func setFillColor(gray: CGFloat, alpha: CGFloat) {}
    public func setStrokeColor(gray: CGFloat, alpha: CGFloat) {}
    public func setLineWidth(_ width: CGFloat) {}
    public func scaleBy(x: CGFloat, y: CGFloat) {}
    public func translateBy(x: CGFloat, y: CGFloat) {}
    public func addPath(_ path: CGPath) {}
    public func strokePath() {}
    public func saveGState() {}
    public func restoreGState() {}
    public func clip() {}
    public func setStrokeColor(_ color: CGColor) {}
    public func drawLinearGradient(_ gradient: CGGradient, start startPoint: CGPoint, end endPoint: CGPoint, options: CGGradientDrawingOptions) {}
    public func drawRadialGradient(_ gradient: CGGradient, startCenter: CGPoint, startRadius: CGFloat, endCenter: CGPoint, endRadius: CGFloat,
                                   options: CGGradientDrawingOptions) {}
}
public struct CFRunLoopActivity: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let beforeWaiting = CFRunLoopActivity(rawValue: 32), afterWaiting = CFRunLoopActivity(rawValue: 64)
}
public final class CFRunLoop {}
public final class CFRunLoopObserver {}
public final class CFAllocator {}
nonisolated(unsafe) public let kCFAllocatorDefault: CFAllocator! = CFAllocator()
public struct CFRunLoopMode: Sendable { public static let commonModes = CFRunLoopMode() }
public func CFRunLoopGetMain() -> CFRunLoop! { CFRunLoop() }
public func CFRunLoopObserverCreateWithHandler(_ allocator: CFAllocator!, _ activities: UInt, _ repeats: Bool, _ order: Int,
                                               _ block: ((CFRunLoopObserver?, CFRunLoopActivity) -> Void)!) -> CFRunLoopObserver! { CFRunLoopObserver() }
public func CFRunLoopAddObserver(_ loop: CFRunLoop!, _ observer: CFRunLoopObserver!, _ mode: CFRunLoopMode!) {}
/// Aquí un `[CGColor] as CFArray` es la misma lista.
public typealias CFArray = [Any]
public final class CGGradient { public init?(colorsSpace space: CGColorSpace?, colors: CFArray, locations: UnsafePointer<CGFloat>?) {} }
public struct CGGradientDrawingOptions: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let drawsBeforeStartLocation = CGGradientDrawingOptions(rawValue: 1), drawsAfterEndLocation = CGGradientDrawingOptions(rawValue: 2)
}
public func CGColorSpaceCreateDeviceGray() -> CGColorSpace { CGColorSpace(name: CGColorSpace.sRGB)! }

open class NSItemProvider: NSObject, @unchecked Sendable {
    public override init() {}
    public init(object: NSObject) {}
}

@MainActor open class UIResponder: NSObject {
    public nonisolated override init() {}
    open func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {}
    open func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {}
    open func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {}
    open func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {}
    open func resignFirstResponder() -> Bool { true }
    open func becomeFirstResponder() -> Bool { true }
    open var next: UIResponder? { nil }
}
@MainActor open class UITouch: NSObject {
    public nonisolated override init() {}
    open func location(in view: UIView?) -> CGPoint { .zero }
    public var timestamp: TimeInterval { 0 }
    public var view: UIView? { nil }
    public enum Phase: Int, Sendable { case began, moved, stationary, ended, cancelled }
    public var phase: Phase { .began }
}
@MainActor open class UIEvent: NSObject {
    public nonisolated override init() {}
    public var allTouches: Set<UITouch>? { nil }
}

public final class UIColor: NSObject, @unchecked Sendable {
    public static var systemPink: UIColor { UIColor(white: 0, alpha: 1) }
    public func setFill() {}
    public var cgColor: CGColor { CGColor() }
    public init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {}
    public init(hue: CGFloat, saturation: CGFloat, brightness: CGFloat, alpha: CGFloat) {}
    public init(white: CGFloat, alpha: CGFloat) {}
    public init(cgColor: CGColor) {}
    public init(dynamicProvider: @escaping @Sendable (UITraitCollection) -> UIColor) {}
    public init(_ color: AnyHashable) {}
    public static let white = UIColor(white: 1, alpha: 1), black = UIColor(white: 0, alpha: 1), clear = UIColor(white: 0, alpha: 0)
    public static let systemBackground = UIColor.white, label = UIColor.black
    public func withAlphaComponent(_ alpha: CGFloat) -> UIColor { self }
    @discardableResult public func getRed(_ r: UnsafeMutablePointer<CGFloat>?, green: UnsafeMutablePointer<CGFloat>?, blue: UnsafeMutablePointer<CGFloat>?, alpha: UnsafeMutablePointer<CGFloat>?) -> Bool { true }
    @discardableResult public func getHue(_ h: UnsafeMutablePointer<CGFloat>?, saturation: UnsafeMutablePointer<CGFloat>?, brightness: UnsafeMutablePointer<CGFloat>?, alpha: UnsafeMutablePointer<CGFloat>?) -> Bool { true }
    public func resolvedColor(with traits: UITraitCollection) -> UIColor { self }
}
public enum UIUserInterfaceStyle: Int, Sendable { case unspecified, light, dark }
public final class UITraitCollection: NSObject, @unchecked Sendable {
    public var userInterfaceStyle: UIUserInterfaceStyle { .dark }
    public init(userInterfaceStyle: UIUserInterfaceStyle) {}
    public var displayScale: CGFloat { 3 }
    public var preferredContentSizeCategory: UIContentSizeCategory { .large }
    public var accessibilityContrast: UIAccessibilityContrast { .normal }
}
public enum UIAccessibilityContrast: Int, Sendable { case unspecified = -1, normal, high }
public struct UIContentSizeCategory: Hashable, Sendable {
    public static let large = Self(), accessibilityLarge = Self()
    public static let didChangeNotification = Notification.Name("UIContentSizeCategoryDidChangeNotification")
    public static func > (left: Self, right: Self) -> Bool { false }
}
public struct UITraitPreferredContentSizeCategory {}
extension UITraitOverrides {
    public func contains(_ trait: UITraitPreferredContentSizeCategory.Type) -> Bool { false }
    public mutating func remove(_ trait: UITraitPreferredContentSizeCategory.Type) {}
}
@MainActor public struct UITraitOverrides {
    public var displayScale: CGFloat { get { 3 } set {} }
    public var userInterfaceStyle: UIUserInterfaceStyle { get { .dark } set {} }
    public var preferredContentSizeCategory: UIContentSizeCategory { get { .large } set {} }
}
extension UIViewController { public var traitOverrides: UITraitOverrides { get { UITraitOverrides() } set {} } }
extension UIWindowScene { public var traitOverrides: UITraitOverrides { get { UITraitOverrides() } set {} } }
extension UIApplication { public var preferredContentSizeCategory: UIContentSizeCategory { .large } }
public final class UIImage: NSObject, @unchecked Sendable {
    public init?(named: String) { nil }
    public init?(systemName: String) { nil }
    public init?(data: Data) { nil }
    public init(cgImage: CGImage, scale: CGFloat, orientation: Orientation) {}
    public enum Orientation: Int, Sendable { case up, down, left, right, upMirrored, downMirrored, leftMirrored, rightMirrored }
    public final class SymbolConfiguration: NSObject {
        public init(pointSize: CGFloat, weight: UIImage.SymbolWeight) {}
        public init(paletteColors: [UIColor]) {}
        public func applying(_ other: SymbolConfiguration) -> SymbolConfiguration { self }
    }
    public enum SymbolWeight: Int, Sendable { case unspecified, ultraLight, thin, light, regular, medium, semibold, bold, heavy, black }
    public enum RenderingMode: Int, Sendable { case automatic, alwaysOriginal, alwaysTemplate }
    public init?(systemName: String, withConfiguration configuration: SymbolConfiguration?) { nil }
    public func withTintColor(_ color: UIColor, renderingMode: RenderingMode) -> UIImage { self }
    public func withRenderingMode(_ mode: RenderingMode) -> UIImage { self }
    public var alignmentRectInsets: UIEdgeInsets { .init() }
    public var baselineOffsetFromBottom: CGFloat? { nil }
    public func draw(at point: CGPoint) {}
    public var size: CGSize { .zero }
    public var scale: CGFloat { 1 }
    public var imageOrientation: Orientation { .up }
    public var cgImage: CGImage? { nil }
    public func draw(in rect: CGRect) {}
    public func pngData() -> Data? { nil }
}
public final class UIGraphicsImageRendererFormat: NSObject {
    public enum Range: Int, Sendable { case unspecified, automatic, extended, standard }
    public override init() {}
    public var scale: CGFloat = 1
    public var opaque = false
    public var preferredRange = Range.automatic
}
public final class UIGraphicsImageRendererContext: NSObject { public func fill(_ rect: CGRect) {}; public var cgContext: CGContext { fatalError() } }
public final class UIGraphicsImageRenderer: NSObject {
    public init(size: CGSize) {}
    public init(size: CGSize, format: UIGraphicsImageRendererFormat) {}
    public func image(actions: (UIGraphicsImageRendererContext) -> Void) -> UIImage { UIImage(data: Data())! }
}
open class CALayer: NSObject {
    public var contents: Any? { get { nil } set {} }
    public func removeFromSuperlayer() {}
    public func render(in context: CGContext) {}
    public var sublayers: [CALayer]? { get { nil } set {} }
    public override init() { super.init() }
    public var frame: CGRect { get { .zero } set {} }
    public var bounds: CGRect { get { .zero } set {} }
    public var mask: CALayer? { get { nil } set {} }
    public var contentsScale: CGFloat { get { 1 } set {} }
    public func addSublayer(_ layer: CALayer) {}
    public func add(_ anim: CAAnimation, forKey key: String?) {}
    public func removeAnimation(forKey key: String) {}
    public func removeAllAnimations() {}
    public func setAffineTransform(_ m: CGAffineTransform) {}
    public func animationKeys() -> [String]? { nil }
    public var position: CGPoint { get { .zero } set {} }
    public var opacity: Float { get { 1 } set {} }
    public func convertTime(_ t: CFTimeInterval, from l: CALayer?) -> CFTimeInterval { t }
}
public struct CAMediaTimingFillMode: Sendable { public static let forwards = Self(), backwards = Self(), both = Self(), removed = Self() }
public struct CAShapeLayerLineCap: Sendable { public static let round = Self(), butt = Self() }
public final class CAShapeLayer: CALayer {
    public var path: CGPath? { get { nil } set {} }
    public var fillColor: CGColor? { get { nil } set {} }
    public var strokeColor: CGColor? { get { nil } set {} }
    public var strokeStart: CGFloat { get { 0 } set {} }
    public var strokeEnd: CGFloat { get { 1 } set {} }
    public var lineWidth: CGFloat { get { 1 } set {} }
    public var lineCap: CAShapeLayerLineCap { get { .butt } set {} }
}
public struct CAGradientLayerType: Sendable { public static let axial = Self(), radial = Self(), conic = Self() }
public final class CAGradientLayer: CALayer {
    public var colors: [Any]? { get { nil } set {} }
    public var type: CAGradientLayerType { get { .axial } set {} }
    public var startPoint: CGPoint { get { .zero } set {} }
    public var endPoint: CGPoint { get { .zero } set {} }
}
public struct CAMediaTimingFunctionName: Sendable { public static let linear = Self(), easeIn = Self(), easeOut = Self(), easeInEaseOut = Self() }
public final class CAMediaTimingFunction: NSObject { public init(name: CAMediaTimingFunctionName) {} }
open class CAAnimation: NSObject {
    public var duration: CFTimeInterval { get { 0 } set {} }
    public var speed: Float { get { 1 } set {} }
    public var beginTime: CFTimeInterval { get { 0 } set {} }
    public var repeatDuration: CFTimeInterval { get { 0 } set {} }
    public var fillMode: CAMediaTimingFillMode { get { .removed } set {} }
    public var timingFunction: CAMediaTimingFunction? { get { nil } set {} }
    public var isRemovedOnCompletion: Bool { get { true } set {} }
    public var preferredFrameRateRange: CAFrameRateRange { get { CAFrameRateRange(minimum: 0, maximum: 0) } set {} }
}
public struct CAFrameRateRange: Sendable { public init(minimum: Float, maximum: Float, preferred: Float? = nil) {} }
public struct CAAnimationCalculationMode: Sendable, Equatable { public static let linear = Self(), discrete = Self(), cubic = Self(), paced = Self() }
public final class CAKeyframeAnimation: CAAnimation {
    public init(keyPath: String?) { super.init() }
    public var values: [Any]? { get { nil } set {} }
    public var keyTimes: [NSNumber]? { get { nil } set {} }
    public var calculationMode: CAAnimationCalculationMode { get { .linear } set {} }
}
@MainActor public final class UIUpdateInfo: NSObject { public nonisolated override init() {}; public var modelTime: TimeInterval { 0 } }
@MainActor public final class UIUpdateLink: NSObject {
    public init(view: UIView) {}
    public var isEnabled = false
    public var requiresContinuousUpdates = false
    public var preferredFrameRateRange = CAFrameRateRange(minimum: 0, maximum: 0)
    public func addAction(handler: @escaping (UIUpdateLink, UIUpdateInfo) -> Void) {}
}
public typealias CFTimeInterval = Double
public final class CABasicAnimation: CAAnimation {
    public convenience init(keyPath: String?) { self.init() }
    public var fromValue: Any? { get { nil } set {} }
    public var toValue: Any? { get { nil } set {} }
}
public final class CATransaction: NSObject {
    public class func begin() {}
    public class func flush() {}
    public class func commit() {}
    public class func setDisableActions(_ flag: Bool) {}
}
public final class UIBezierPath: NSObject {
    public init(arcCenter: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool) {}
    public var cgPath: CGPath { CGPath() }
}
@MainActor open class UIView: UIResponder {
    public var layer: CALayer { CALayer() }
    public var traitCollection: UITraitCollection { UITraitCollection(userInterfaceStyle: .dark) }
    public nonisolated override init() { super.init() }
    public init(frame: CGRect) { super.init() }
    public var isMultipleTouchEnabled: Bool { get { false } set {} }
    public var backgroundColor: UIColor? { get { nil } set {} }
    public var bounds: CGRect { get { .zero } set {} }
    public var frame: CGRect { get { .zero } set {} }
    public var isUserInteractionEnabled: Bool { get { true } set {} }
    public var alpha: CGFloat { get { 1 } set {} }
    public var transform: CGAffineTransform { get { .identity } set {} }
    public var window: UIWindow? { nil }
    public func convert(_ point: CGPoint, from view: UIView?) -> CGPoint { point }
    public func convert(_ point: CGPoint, to view: UIView?) -> CGPoint { point }
    public var superview: UIView? { nil }
    public func addSubview(_ view: UIView) {}
    public func removeFromSuperview() {}
    public func snapshotView(afterScreenUpdates afterUpdates: Bool) -> UIView? { nil }
    @discardableResult public func drawHierarchy(in rect: CGRect, afterScreenUpdates afterUpdates: Bool) -> Bool { true }
    public var overrideUserInterfaceStyle: UIUserInterfaceStyle { get { .unspecified } set {} }
    open func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool { true }
    @discardableResult public func endEditing(_ force: Bool) -> Bool { true }
    public struct AnimationOptions: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let allowUserInteraction = AnimationOptions(rawValue: 1 << 1)
        public static let curveEaseInOut = AnimationOptions([])
        public static let curveEaseOut = AnimationOptions(rawValue: 2 << 16)
    }
    public class func animate(withDuration duration: TimeInterval, delay: TimeInterval, options: AnimationOptions = [],
                              animations: @escaping () -> Void, completion: ((Bool) -> Void)? = nil) {}
    public var gestureRecognizers: [UIGestureRecognizer]? { nil }
    public func addGestureRecognizer(_ recognizer: UIGestureRecognizer) {}
    public func removeGestureRecognizer(_ recognizer: UIGestureRecognizer) {}
    open func layoutSubviews() {}
    public func setNeedsLayout() {}
    public func layoutIfNeeded() {}
    public var isHidden: Bool { get { false } set {} }
    open func didMoveToWindow() {}
    public enum TintAdjustmentMode: Int, Sendable { case automatic, normal, dimmed }
    public var tintAdjustmentMode: TintAdjustmentMode { get { .automatic } set {} }
}
@MainActor open class UIViewController: UIResponder {
    public var viewIfLoaded: UIView? { nil }
    public var view: UIView! { get { nil } set {} }
    public var traitCollection: UITraitCollection { UITraitCollection(userInterfaceStyle: .dark) }
    public var overrideUserInterfaceStyle: UIUserInterfaceStyle { get { .unspecified } set {} }
    public var parent: UIViewController? { nil }
    public var isBeingDismissed: Bool { false }
    public var presentedViewController: UIViewController? { nil }
    public var modalPresentationStyle: UIModalPresentationStyle { get { .fullScreen } set {} }
    public var transitionCoordinator: (any UIViewControllerTransitionCoordinator)? { nil }
    open func viewWillAppear(_ animated: Bool) {}
    open func viewWillDisappear(_ animated: Bool) {}
    open func present(_ viewControllerToPresent: UIViewController, animated flag: Bool, completion: (() -> Void)? = nil) {}
    open func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {}
}
@MainActor public protocol UIViewControllerTransitionCoordinatorContext: NSObjectProtocol {
    var isCancelled: Bool { get }
    var isInteractive: Bool { get }
}
@MainActor public protocol UIViewControllerTransitionCoordinator: UIViewControllerTransitionCoordinatorContext {
    func notifyWhenInteractionChanges(_ handler: @escaping (any UIViewControllerTransitionCoordinatorContext) -> Void)
}
@MainActor public final class UIViewPropertyAnimator: NSObject {
    public init(duration: TimeInterval, controlPoint1: CGPoint, controlPoint2: CGPoint, animations: (() -> Void)? = nil) {}
    public func addCompletion(_ completion: @escaping (Int) -> Void) {}
    public func startAnimation(afterDelay delay: TimeInterval) {}
}
public struct UIEdgeInsets: Equatable, Sendable { public var top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0; public init() {} }
@MainActor open class UIControl: UIView {}
@MainActor open class UIScrollView: UIView {
    public var panGestureRecognizer: UIPanGestureRecognizer { fatalError() }
    public var contentOffset: CGPoint { get { .zero } set {} }
    public var contentSize: CGSize { get { .zero } set {} }
    public var adjustedContentInset: UIEdgeInsets { .init() }
    public var isTracking: Bool { false }
    public var isDragging: Bool { false }
    public var isDecelerating: Bool { false }
}
@MainActor public final class UIWindow: UIView {
    public init(windowScene: UIWindowScene) { super.init() }
    public var windowScene: UIWindowScene? { nil }
    public var screen: UIScreen { UIScreen() }
    public var rootViewController: UIViewController? { get { nil } set {} }
    public var windowLevel: Level { get { .normal } set {} }
    public struct Level: RawRepresentable, Hashable, Sendable {
        public var rawValue: CGFloat
        public init(rawValue: CGFloat) { self.rawValue = rawValue }
        public static let normal = Level(rawValue: 0), alert = Level(rawValue: 2000), statusBar = Level(rawValue: 1000)
    }
}
extension NSObject { @MainActor public var accessibilityElementsHidden: Bool { get { false } set {} } }
public func CACurrentMediaTime() -> CFTimeInterval { 0 }
@MainActor public final class UIScreen: NSObject { public nonisolated override init() {}; public var maximumFramesPerSecond: Int { 120 }; public var bounds: CGRect { .zero } }
@MainActor open class UIScene: UIResponder { public nonisolated static let willConnectNotification = Notification.Name("UISceneWillConnectNotification") }
@MainActor public final class UIWindowScene: UIScene { public var traitCollection: UITraitCollection { UITraitCollection(userInterfaceStyle: .dark) }; public var screen: UIScreen { UIScreen() }; public var keyWindow: UIWindow? { nil }; public var windows: [UIWindow] { [] } }

@MainActor public protocol UIGestureRecognizerDelegate: AnyObject {
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer) -> Bool
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool
}
extension UIGestureRecognizerDelegate {
    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool { true }
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { true }
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { false }
}
@MainActor open class UIGestureRecognizer: NSObject {
    public enum State: Int, Sendable { case possible, began, changed, ended, cancelled, failed; public static let recognized = State.ended }
    public nonisolated override init() {}
    public init(target: Any?, action: Any?) {}
    public weak var delegate: (any UIGestureRecognizerDelegate)?
    public var isEnabled = true
    public var state: State = .possible
    public var view: UIView? { nil }
    public var cancelsTouchesInView = true
    public var delaysTouchesBegan = false
    public var delaysTouchesEnded = true
    open func location(in view: UIView?) -> CGPoint { .zero }
    open func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {}
    open func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {}
    open func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {}
    open func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {}
    open func reset() {}
    open func ignore(_ touch: UITouch, for event: UIEvent) {}
    open func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { true }
    open func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { true }
}
@MainActor open class UIPanGestureRecognizer: UIGestureRecognizer {
    public func translation(in view: UIView?) -> CGPoint { .zero }
    public func velocity(in view: UIView?) -> CGPoint { .zero }
}
@MainActor open class UITapGestureRecognizer: UIGestureRecognizer {}
@MainActor open class UILongPressGestureRecognizer: UIGestureRecognizer { public var minimumPressDuration: TimeInterval = 0.5 }

@MainActor public class UIFeedbackGenerator: NSObject {
    public nonisolated override init() {}
    public func prepare() {}
}
@MainActor public final class UIImpactFeedbackGenerator: UIFeedbackGenerator {
    public enum FeedbackStyle: Int, Sendable { case light, medium, heavy, soft, rigid }
    public init(style: FeedbackStyle) {}
    public func impactOccurred() {}
    public func impactOccurred(intensity: CGFloat) {}
}
@MainActor public final class UISelectionFeedbackGenerator: UIFeedbackGenerator { public init(_: Void = ()) {}; public func selectionChanged() {} }
@MainActor public final class UINotificationFeedbackGenerator: UIFeedbackGenerator {
    public enum FeedbackType: Int, Sendable { case success, warning, error }
    public init(_: Void = ()) {}
    public func notificationOccurred(_ type: FeedbackType) {}
}
@MainActor open class UIApplication: UIResponder {
    public static var shared: UIApplication { fatalError() }
    public var isIdleTimerDisabled = false
    public var alternateIconName: String? { nil }
    public var supportsAlternateIcons: Bool { true }
    public func setAlternateIconName(_ name: String?) async throws {}
    public var connectedScenes: Set<UIScene> { [] }
    public func open(_ url: URL) async -> Bool { true }
    public nonisolated static let openSettingsURLString = ""
    public nonisolated static let didReceiveMemoryWarningNotification = Notification.Name("")
    public nonisolated static let didBecomeActiveNotification = Notification.Name("")
    public nonisolated static let willResignActiveNotification = Notification.Name("")
}
@MainActor public final class UIPasteboard: NSObject { public static var general: UIPasteboard { fatalError() }; public var string: String?; public var hasStrings: Bool { true } }
@MainActor public final class UIDevice: NSObject { public static var current: UIDevice { fatalError() }; public var name: String { "" }; public var systemVersion: String { "" } }
public enum UIAccessibility {
    @MainActor public static var isReduceMotionEnabled: Bool { false }
    @MainActor public static var isReduceTransparencyEnabled: Bool { false }
    @MainActor public static var isDarkerSystemColorsEnabled: Bool { false }
    @MainActor public static var isBoldTextEnabled: Bool { false }
    @MainActor public static var isVoiceOverRunning: Bool { false }
}
@MainActor public final class UIImpactStub {}
public enum UIKeyboardType: Int, Sendable { case `default`, asciiCapable, numberPad, decimalPad }

// Foundation on Darwin has these; swift-corelibs-foundation does not.
extension ProcessInfo { public var isLowPowerModeEnabled: Bool { false }; public enum ThermalState: Int, Sendable { case nominal, fair, serious, critical }; public var thermalState: ThermalState { .nominal }; public static let thermalStateDidChangeNotification = NSNotification.Name("") }
extension NSNotification.Name { public static let NSProcessInfoPowerStateDidChange = NSNotification.Name("") }
// These do what they say: the logic counts on them (`tools/run_logic_tests.sh`).
extension Array {
    public mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        let moved = source.map { self[$0] }, before = source.filter { $0 < destination }.count
        remove(atOffsets: source)
        insert(contentsOf: moved, at: destination - before)
    }
    public mutating func remove(atOffsets offsets: IndexSet) { for index in offsets.reversed() { remove(at: index) } }
}
extension NSString { public func size(withAttributes a: [NSAttributedString.Key: Any]? = nil) -> CGSize { .zero } }
public enum UIModalPresentationStyle: Sendable { case fullScreen, overFullScreen }
