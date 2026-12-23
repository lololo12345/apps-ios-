@_exported import Foundation
import UIKit
// Predicates written as text («isSelected == true») only exist on Darwin.
public final class NSPredicate: NSObject { public init(format: String, _ args: Any...) {} }
open class XCTestCase: NSObject {
    public override init() {}
    open func setUp() {}
    open func tearDown() {}
    open func setUpWithError() throws {}
    public var continueAfterFailure = true
    public func add(_ a: XCTAttachment) {}
    open func record(_ issue: XCTIssue) {}
    public var testRun: XCTestRun? { nil }
    public var name: String { "" }
    public func expectation(description: String) -> XCTestExpectation { .init() }
    @discardableResult public func expectation(for p: NSPredicate, evaluatedWith o: Any?, handler: (() -> Bool)? = nil) -> XCTestExpectation { .init() }
    public func wait(for e: [XCTestExpectation], timeout: TimeInterval) {}
    public func fulfillment(of e: [XCTestExpectation], timeout: TimeInterval = 0) async {}
}
public struct XCTIssue { public var compactDescription = "" }
open class XCTestRun: NSObject { public var startDate: Date? { nil } }
open class XCTestExpectation: NSObject, @unchecked Sendable { public func fulfill() {} }
public final class XCTNSPredicateExpectation: XCTestExpectation, @unchecked Sendable { public init(predicate: NSPredicate, object: Any?) {} }
public final class XCTWaiter: NSObject { public enum Result: Sendable { case completed, timedOut }; public override init() {}; public static func wait(for e: [XCTestExpectation], timeout: TimeInterval) -> Result { .completed }; public func wait(for e: [XCTestExpectation], timeout: TimeInterval) -> Result { .completed } }
public final class XCTAttachment: NSObject { public init(screenshot: XCUIScreenshot) {}; public init(image: UIImage) {}; public init(string: String) {}; public var name: String?; public var lifetime: Lifetime = .keepAlways; public enum Lifetime { case keepAlways, deleteOnSuccess } }
public final class XCUIScreenshot: NSObject { public var pngRepresentation: Data { Data() }; public var image: UIImage { UIImage(data: Data())! } }
@MainActor public final class XCUIScreen: NSObject { public static var main: XCUIScreen { fatalError() }; public func screenshot() -> XCUIScreenshot { .init() } }
public func XCTAssertTrue(_ e: @autoclosure () throws -> Bool, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTAssertFalse(_ e: @autoclosure () throws -> Bool, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTAssertEqual<T: Equatable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTAssertEqual<T: FloatingPoint>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, accuracy: T, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTAssertNotEqual<T: Equatable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTAssertLessThan<T: Comparable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTAssertGreaterThan<T: Comparable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTAssertGreaterThanOrEqual<T: Comparable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTAssertLessThanOrEqual<T: Comparable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTAssertNil(_ e: @autoclosure () throws -> Any?, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTAssertNotNil(_ e: @autoclosure () throws -> Any?, _ m: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTFail(_ m: String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTSkipUnless(_ e: @autoclosure () throws -> Bool, _ m: @autoclosure () -> String? = nil, file: StaticString = #filePath, line: UInt = #line) throws {}
public func XCTSkipIf(_ e: @autoclosure () throws -> Bool, _ m: @autoclosure () -> String? = nil, file: StaticString = #filePath, line: UInt = #line) throws {}
public struct XCUIGestureVelocity: Sendable { public static let slow = Self(), fast = Self(), `default` = Self() }
@MainActor public protocol XCUIElementTypeQueryProvider {
}
@MainActor open class XCUIElementBase: NSObject {
    public nonisolated override init() {}
    public var buttons: XCUIElementQuery { .init() }; public var staticTexts: XCUIElementQuery { .init() }; public var otherElements: XCUIElementQuery { .init() }
    public var textFields: XCUIElementQuery { .init() }; public var textViews: XCUIElementQuery { .init() }; public var switches: XCUIElementQuery { .init() }
    public var sheets: XCUIElementQuery { .init() }; public var alerts: XCUIElementQuery { .init() }; public var navigationBars: XCUIElementQuery { .init() }
    public var scrollViews: XCUIElementQuery { .init() }; public var images: XCUIElementQuery { .init() }; public var cells: XCUIElementQuery { .init() }
    public var collectionViews: XCUIElementQuery { .init() }; public var keyboards: XCUIElementQuery { .init() }; public var keys: XCUIElementQuery { .init() }
    public var windows: XCUIElementQuery { .init() }; public var tables: XCUIElementQuery { .init() }; public var tabBars: XCUIElementQuery { .init() }
    public var toolbars: XCUIElementQuery { .init() }; public var searchFields: XCUIElementQuery { .init() }; public var sliders: XCUIElementQuery { .init() }; public var menuItems: XCUIElementQuery { .init() }
    public func descendants(matching t: XCUIElement.ElementType) -> XCUIElementQuery { .init() }
    public func children(matching t: XCUIElement.ElementType) -> XCUIElementQuery { .init() }
}
@MainActor open class XCUIElement: XCUIElementBase {
    public enum ElementType: UInt, Sendable { case any, other, button, staticText, image, textField, textView, `switch`, cell, window, sheet, alert, scrollView }
    public var exists: Bool { true }; public var isHittable: Bool { true }; public var isSelected: Bool { true }; public var isEnabled: Bool { true }
    public var label: String { "" }; public var identifier: String { "" }; public var value: Any? { nil }; public var frame: CGRect { .zero }; public var placeholderValue: String? { nil }
    public nonisolated override var debugDescription: String { "" }
    public func waitForExistence(timeout: TimeInterval) -> Bool { true }
    public func waitForNonExistence(timeout: TimeInterval) -> Bool { true }
    public func tap() {}; public func doubleTap() {}; public func press(forDuration: TimeInterval) {}
    public func press(forDuration: TimeInterval, thenDragTo: XCUIElement) {}
    public func press(forDuration: TimeInterval, thenDragTo: XCUIElement, withVelocity: XCUIGestureVelocity, thenHoldForDuration: TimeInterval) {}
    public var firstMatch: XCUIElement { self }
    public func typeText(_ t: String) {}
    public func pinch(withScale scale: CGFloat, velocity: CGFloat) {}
    public func swipeUp(velocity: XCUIGestureVelocity = .default) {}; public func swipeDown(velocity: XCUIGestureVelocity = .default) {}; public func swipeLeft(velocity: XCUIGestureVelocity = .default) {}; public func swipeRight(velocity: XCUIGestureVelocity = .default) {}
    public func coordinate(withNormalizedOffset: CGVector) -> XCUICoordinate { .init() }
    public func screenshot() -> XCUIScreenshot { .init() }
}
public struct CGVector: Equatable, Sendable { public var dx: CGFloat, dy: CGFloat; public init(dx: CGFloat, dy: CGFloat) { self.dx = dx; self.dy = dy } }
public struct XCUIAccessibilityAuditType: OptionSet, Sendable {
    public let rawValue: UInt64
    public init(rawValue: UInt64) { self.rawValue = rawValue }
    public static let all = Self([]), action = Self([]), contrast = Self([]), dynamicType = Self([]), elementDetection = Self([]), hitRegion = Self([])
    public static let parentChild = Self([]), sufficientElementDescription = Self([]), textClipped = Self([]), trait = Self([])
}
@MainActor public class XCUIAccessibilityAuditIssue: NSObject {
    public nonisolated override init() {}
    public var element: XCUIElement? { nil }; public var auditType: XCUIAccessibilityAuditType { .all }
    public var compactDescription: String { "" }; public var detailedDescription: String { "" }
}
@MainActor public final class XCUICoordinate: NSObject {
    public nonisolated override init() {}
    public func tap() {}; public func press(forDuration: TimeInterval) {}
    public func press(forDuration: TimeInterval, thenDragTo: XCUICoordinate) {}
    public func press(forDuration: TimeInterval, thenDragTo: XCUICoordinate, withVelocity: XCUIGestureVelocity, thenHoldForDuration: TimeInterval) {}
    public func withOffset(_ v: CGVector) -> XCUICoordinate { self }
    public var screenPoint: CGPoint { .zero }
}
@MainActor public final class XCUIElementQuery: XCUIElementBase {
    public subscript(key: String) -> XCUIElement { .init() }
    public var firstMatch: XCUIElement { .init() }; public var element: XCUIElement { .init() }; public var count: Int { 0 }
    public func element(boundBy i: Int) -> XCUIElement { .init() }
    public func matching(_ p: NSPredicate) -> XCUIElementQuery { self }
    public func matching(identifier: String) -> XCUIElementQuery { self }
    public func containing(_ p: NSPredicate) -> XCUIElementQuery { self }
    public var allElementsBoundByIndex: [XCUIElement] { [] }
}
@MainActor public final class XCUIApplication: XCUIElement {
    public nonisolated override init() {}
    public nonisolated init(bundleIdentifier: String) {}
    public var launchArguments: [String] { get { [] } set {} }
    public func performAccessibilityAudit(for types: XCUIAccessibilityAuditType = .all, _ handler: ((XCUIAccessibilityAuditIssue) throws -> Bool)? = nil) throws {}
    public var launchEnvironment: [String: String] { get { [:] } set {} }
    public func launch() {}; public func activate() {}; public func terminate() {}
    public enum State: UInt, Sendable { case unknown, notRunning, runningBackground, runningForeground }
    public var state: State { .runningForeground }
    public func wait(for s: State, timeout: TimeInterval) -> Bool { true }
}
@MainActor public final class XCUIDevice: NSObject { public static var shared: XCUIDevice { fatalError() }; public func press(_ b: Button) {}; public enum Button: Sendable { case home }; public enum Appearance: Sendable { case light, dark }; public enum Orientation: Sendable { case unknown, portrait, portraitUpsideDown, landscapeLeft, landscapeRight }; public var orientation: Orientation { get { .portrait } set {} }; public var appearance: Appearance { get { .dark } set {} } }
