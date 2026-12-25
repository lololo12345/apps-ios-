// Minimal stand-in for SwiftUI: the signatures the apps use, so their screens can be type-checked on Linux in
// seconds. Nothing here draws or runs. When an app starts using something that is missing, add its signature.
@_exported import Foundation
@_exported import Observation
@_exported import UIKit

// MARK: Macros
@attached(accessor) @attached(peer, names: prefixed(__Key_))
public macro Entry() = #externalMacro(module: "AppleStubMacros", type: "EntryMacro")

// MARK: View
@MainActor @preconcurrency public protocol View {
    associatedtype Body: View
    @ViewBuilder @MainActor @preconcurrency var body: Self.Body { get }
}
extension Never: View { public typealias Body = Never; public var body: Never { fatalError() } }
@MainActor @preconcurrency public protocol _Primitive: View where Body == Never {}
extension _Primitive { public var body: Never { fatalError() } }
extension Optional: View where Wrapped: View { public typealias Body = Never; public var body: Never { fatalError() } }

@resultBuilder public struct ViewBuilder {
    public static func buildExpression<Content: View>(_ content: Content) -> Content { content }
    public static func buildBlock() -> EmptyView { EmptyView() }
    public static func buildBlock<Content: View>(_ content: Content) -> Content { content }
    public static func buildBlock<each Content: View>(_ content: repeat each Content) -> TupleView<(repeat each Content)> { fatalError() }
    public static func buildIf<Content: View>(_ content: Content?) -> Content? { content }
    public static func buildEither<T: View, F: View>(first: T) -> _ConditionalContent<T, F> { fatalError() }
    public static func buildEither<T: View, F: View>(second: F) -> _ConditionalContent<T, F> { fatalError() }
    public static func buildLimitedAvailability(_ content: some View) -> AnyView { AnyView(content) }
}
public struct TupleView<T>: _Primitive {}
public struct _ConditionalContent<T, F>: _Primitive {}
public struct EmptyView: _Primitive, Sendable { public nonisolated init() {} }
public struct AnyView: _Primitive { public nonisolated init(_ view: some View) {} }
public struct _Modified<Content: View>: _Primitive { nonisolated init() {} }
extension View { fileprivate nonisolated var m: some View { _Modified<EmptyView>() } }

@MainActor @preconcurrency public protocol ViewModifier {
    associatedtype Body: View
    @ViewBuilder func body(content: Content) -> Self.Body
    typealias Content = _ViewModifier_Content<Self>
}
extension ViewModifier where Body == Never { public func body(content: Content) -> Never { fatalError() } }
public struct _ViewModifier_Content<Modifier: ViewModifier>: _Primitive {}
public struct ModifiedContent<Content, Modifier> { }
extension ModifiedContent: View where Content: View, Modifier: ViewModifier { public typealias Body = Never; public var body: Never { fatalError() } }
extension View { public nonisolated func modifier<T>(_ modifier: T) -> ModifiedContent<Self, T> { fatalError() } }
public struct EmptyModifier: ViewModifier { public init() {}; public func body(content: Content) -> some View { content } }
public struct PlaceholderContentView<Value>: _Primitive {}

public protocol EquatableViewMarker {}
public struct EquatableView<Content: View & Equatable>: _Primitive {}
extension View where Self: Equatable { public nonisolated func equatable() -> EquatableView<Self> { fatalError() } }

// MARK: App
@MainActor @preconcurrency public protocol App { associatedtype Body: Scene; @SceneBuilder var body: Body { get }; init() }
extension App { public static func main() {} }
@MainActor @preconcurrency public protocol Scene { associatedtype Body: Scene; @SceneBuilder var body: Body { get } }
extension Never: Scene {}
@resultBuilder public struct SceneBuilder { public static func buildBlock<Content: Scene>(_ content: Content) -> Content { content } }
public struct WindowGroup<Content: View>: Scene { public typealias Body = Never; public var body: Never { fatalError() }; public init(@ViewBuilder content: () -> Content) {} }
public enum ScenePhase: Comparable, Sendable { case background, inactive, active }

// MARK: State
@MainActor @preconcurrency public protocol DynamicProperty { mutating func update() }
extension DynamicProperty { public mutating func update() {} }
@propertyWrapper public struct State<Value>: DynamicProperty, @unchecked Sendable {
    public init(wrappedValue value: Value) {}
    public init(initialValue value: Value) {}
    public var wrappedValue: Value { get { fatalError() } nonmutating set {} }
    public var projectedValue: Binding<Value> { fatalError() }
}
extension State where Value: ExpressibleByNilLiteral { public init() {} }
@frozen @propertyWrapper @dynamicMemberLookup public struct Binding<Value> {
    @preconcurrency public init(@_inheritActorContext get: @escaping @isolated(any) @Sendable () -> Value, @_inheritActorContext set: @escaping @isolated(any) @Sendable (Value) -> Void) {}
    public static func constant(_ value: Value) -> Binding<Value> { fatalError() }
    public var wrappedValue: Value { get { fatalError() } nonmutating set {} }
    public var projectedValue: Binding<Value> { self }
    public init(projectedValue: Binding<Value>) { self = projectedValue }
    public subscript<Subject>(dynamicMember keyPath: WritableKeyPath<Value, Subject>) -> Binding<Subject> { fatalError() }
    public func animation(_ animation: Animation? = .default) -> Binding<Value> { self }
    public func transaction(_ transaction: Transaction) -> Binding<Value> { self }
}
extension Binding: @unchecked Sendable where Value: Sendable {}
@propertyWrapper @dynamicMemberLookup public struct Bindable<Value> {
    public var wrappedValue: Value
    public var projectedValue: Bindable<Value> { self }
    public init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
    public init(_ wrappedValue: Value) { self.wrappedValue = wrappedValue }
}
extension Bindable where Value: AnyObject {
    public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<Value, Subject>) -> Binding<Subject> { fatalError() }
}
@propertyWrapper public struct Environment<Value>: DynamicProperty {
    public init(_ keyPath: KeyPath<EnvironmentValues, Value>) {}
    public var wrappedValue: Value { fatalError() }
}
extension Environment { public init(_ objectType: Value.Type) where Value: AnyObject & Observable {}; public init<T: AnyObject & Observable>(_ objectType: T.Type) where Value == T? {} }
@propertyWrapper public struct AppStorage<Value>: DynamicProperty {
    init(stub: Int) {}
    public var wrappedValue: Value { get { fatalError() } nonmutating set {} }
    public var projectedValue: Binding<Value> { fatalError() }
}
extension AppStorage where Value == Bool { public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) {} }
extension AppStorage where Value == Int { public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) {} }
extension AppStorage where Value == Double { public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) {} }
extension AppStorage where Value == String { public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) {} }
extension AppStorage where Value: RawRepresentable, Value.RawValue == String { public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) {} }
extension AppStorage where Value: RawRepresentable, Value.RawValue == Int { public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) {} }
@propertyWrapper public struct GestureState<Value>: DynamicProperty {
    public init(wrappedValue: Value) {}
    public init(wrappedValue: Value, resetTransaction: Transaction) {}
    public var wrappedValue: Value { fatalError() }
    public var projectedValue: GestureState<Value> { self }
}
@propertyWrapper public struct FocusState<Value: Hashable>: DynamicProperty {
    public init() where Value == Bool {}
    public init<T>() where Value == T?, T: Hashable {}
    public var wrappedValue: Value { get { fatalError() } nonmutating set {} }
    public var projectedValue: Binding { fatalError() }
    @propertyWrapper public struct Binding {
        init(stub: Int) {}
        public var wrappedValue: Value { get { fatalError() } nonmutating set {} }
        public var projectedValue: Binding { self }
    }
}
@propertyWrapper public struct Namespace: DynamicProperty {
    public init() {}
    public var wrappedValue: ID { fatalError() }
    public struct ID: Hashable, Sendable {}
}
@propertyWrapper public struct ScaledMetric<Value: BinaryFloatingPoint>: DynamicProperty {
    public init(wrappedValue: Value) {}
    public init(wrappedValue: Value, relativeTo textStyle: Font.TextStyle) {}
    public var wrappedValue: Value { fatalError() }
}

// MARK: Environment
public protocol EnvironmentKey { associatedtype Value; static var defaultValue: Value { get } }
public struct EnvironmentValues: Sendable {
    public init() {}
    public subscript<K: EnvironmentKey>(key: K.Type) -> K.Value { get { fatalError() } set {} }
    public var colorScheme: ColorScheme { get { .dark } set {} }
    public var colorSchemeContrast: ColorSchemeContrast { .standard }
    public var dismiss: DismissAction { fatalError() }
    public var openURL: OpenURLAction { fatalError() }
    public var requestReview: OpenURLAction { fatalError() }
    public var isEnabled: Bool { get { true } set {} }
    public var accessibilityReduceMotion: Bool { false }
    public var accessibilityReduceTransparency: Bool { false }
    public var accessibilityVoiceOverEnabled: Bool { false }
    public var scenePhase: ScenePhase { get { .active } set {} }
    public var dynamicTypeSize: DynamicTypeSize { get { .large } set {} }
    public var minimumScaleFactor: CGFloat { get { 1 } set {} }
    public var editMode: Binding<EditMode>? { get { nil } set {} }
    public var displayScale: CGFloat { get { 3 } set {} }
    public var locale: Locale { get { .current } set {} }
    public var layoutDirection: LayoutDirection { get { .leftToRight } set {} }
    public var horizontalSizeClass: UserInterfaceSizeClass? { get { nil } set {} }
    public var verticalSizeClass: UserInterfaceSizeClass? { get { nil } set {} }
    public var isLuminanceReduced: Bool { get { false } set {} }
}
public enum EditMode: Sendable { case inactive, transient, active; public var isEditing: Bool { self != .inactive } }
public enum LayoutDirection: Sendable { case leftToRight, rightToLeft }
public enum UserInterfaceSizeClass: Sendable { case compact, regular }
@MainActor @preconcurrency public struct DismissAction: Sendable { public func callAsFunction() {} }
@MainActor @preconcurrency public struct OpenURLAction: Sendable { public func callAsFunction(_ url: URL) {}; public func callAsFunction() {} }
public enum ColorSchemeContrast: CaseIterable, Sendable { case standard, increased }
public enum ColorScheme: CaseIterable, Sendable { case light, dark }
public enum DynamicTypeSize: Int, Comparable, CaseIterable, Sendable {
    case xSmall, small, medium, large, xLarge, xxLarge, xxxLarge, accessibility1, accessibility2, accessibility3, accessibility4, accessibility5
    public var isAccessibilitySize: Bool { rawValue >= Self.accessibility1.rawValue }
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}
extension View {
    public nonisolated func environment<V>(_ keyPath: WritableKeyPath<EnvironmentValues, V>, _ value: V) -> some View { m }
    public nonisolated func environment<T: AnyObject & Observable>(_ object: T?) -> some View { m }
    public nonisolated func transaction(_ transform: @escaping (inout Transaction) -> Void) -> some View { m }
    public nonisolated func transaction<V: View>(_ transform: @escaping (inout Transaction) -> Void, @ViewBuilder body: (PlaceholderContentView<Self>) -> V) -> some View { m }
    public nonisolated func transaction(value: some Equatable, _ transform: @escaping (inout Transaction) -> Void) -> some View { m }
    public nonisolated func preferredColorScheme(_ scheme: ColorScheme?) -> some View { m }
}

// MARK: Animation
public protocol VectorArithmetic: AdditiveArithmetic { mutating func scale(by rhs: Double); var magnitudeSquared: Double { get } }
extension VectorArithmetic { public func scaled(by rhs: Double) -> Self { self } }
extension Double: VectorArithmetic { public mutating func scale(by rhs: Double) {}; public var magnitudeSquared: Double { 0 } }
extension CGFloat: VectorArithmetic { public mutating func scale(by rhs: Double) {}; public var magnitudeSquared: Double { 0 } }
public struct EmptyAnimatableData: VectorArithmetic, Sendable {
    public init() {}
    public static var zero: Self { Self() }
    public static func + (a: Self, b: Self) -> Self { a }
    public static func - (a: Self, b: Self) -> Self { a }
    public mutating func scale(by rhs: Double) {}
    public var magnitudeSquared: Double { 0 }
}
public struct AnimatablePair<First: VectorArithmetic, Second: VectorArithmetic>: VectorArithmetic {
    public var first: First, second: Second
    public init(_ first: First, _ second: Second) { self.first = first; self.second = second }
    public static var zero: Self { Self(.zero, .zero) }
    public static func + (a: Self, b: Self) -> Self { a }
    public static func - (a: Self, b: Self) -> Self { a }
    public mutating func scale(by rhs: Double) {}
    public var magnitudeSquared: Double { 0 }
}
extension AnimatablePair: Sendable where First: Sendable, Second: Sendable {}
public protocol Animatable { associatedtype AnimatableData: VectorArithmetic = EmptyAnimatableData; var animatableData: AnimatableData { get set } }
extension Animatable where AnimatableData == EmptyAnimatableData { public var animatableData: EmptyAnimatableData { get { .init() } set {} } }
public struct Animation: Equatable, Sendable {
    public static let `default` = Animation()
    public static func easeIn(duration: Double) -> Animation { .default }
    public static func easeOut(duration: Double) -> Animation { .default }
    public static func easeInOut(duration: Double) -> Animation { .default }
    public static func linear(duration: Double) -> Animation { .default }
    public static var easeIn: Animation { .default }
    public static var easeOut: Animation { .default }
    public static var easeInOut: Animation { .default }
    public static var linear: Animation { .default }
    public static var spring: Animation { .default }
    public static func spring(duration: TimeInterval = 0.5, bounce: Double = 0, blendDuration: Double = 0) -> Animation { .default }
    public static func spring(response: Double = 0.5, dampingFraction: Double = 0.825, blendDuration: TimeInterval = 0) -> Animation { .default }
    public static func interactiveSpring(response: Double = 0.15, dampingFraction: Double = 0.86, blendDuration: TimeInterval = 0.25) -> Animation { .default }
    public static var smooth: Animation { .default }
    public static func smooth(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Animation { .default }
    public static var snappy: Animation { .default }
    public static func snappy(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Animation { .default }
    public static var bouncy: Animation { .default }
    public static func bouncy(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Animation { .default }
    public static func timingCurve(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, duration: TimeInterval = 0.35) -> Animation { .default }
    public func delay(_ delay: TimeInterval) -> Animation { self }
    public func speed(_ speed: Double) -> Animation { self }
    public func repeatForever(autoreverses: Bool = true) -> Animation { self }
    public func repeatCount(_ count: Int, autoreverses: Bool = true) -> Animation { self }
}
public protocol TransactionKey { associatedtype Value; static var defaultValue: Value { get } }
public struct Transaction {
    public init() {}
    public init(animation: Animation?) {}
    public subscript<K: TransactionKey>(key: K.Type) -> K.Value { get { fatalError() } set {} }
    public var animation: Animation?
    public var disablesAnimations = false
    public var isContinuous = false
}
public struct AnimationContext<Value: VectorArithmetic> { public var isLogicallyComplete = false }
@preconcurrency public protocol CustomAnimation: Hashable, Sendable {
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V?
}
extension Animation { public init<A: CustomAnimation>(_ base: A) { self = .default } }
public struct AnimationCompletionCriteria: Hashable, Sendable { public static let logicallyComplete = Self(), removed = Self() }
@discardableResult public func withAnimation<Result>(_ animation: Animation? = .default, _ body: () throws -> Result) rethrows -> Result { try body() }
@discardableResult public func withAnimation<Result>(_ animation: Animation? = .default, completionCriteria: AnimationCompletionCriteria = .logicallyComplete, _ body: () throws -> Result, completion: @escaping () -> Void) rethrows -> Result { try body() }
@discardableResult public func withTransaction<Result>(_ transaction: Transaction, _ body: () throws -> Result) rethrows -> Result { try body() }
extension View {
    public nonisolated func animation<V: Equatable>(_ animation: Animation?, value: V) -> some View { m }
    public nonisolated func animation<V: View>(_ animation: Animation?, @ViewBuilder body: (PlaceholderContentView<Self>) -> V) -> some View { m }
}
public struct AnyTransition: Sendable {
    public static let opacity = AnyTransition(), identity = AnyTransition(), scale = AnyTransition(), slide = AnyTransition()
    public static func scale(scale: CGFloat, anchor: UnitPoint = .center) -> AnyTransition { .identity }
    public static func move(edge: Edge) -> AnyTransition { .identity }
    public static func push(from edge: Edge) -> AnyTransition { .identity }
    public static func offset(_ offset: CGSize) -> AnyTransition { .identity }
    public static func offset(x: CGFloat = 0, y: CGFloat = 0) -> AnyTransition { .identity }
    public static func modifier<E: ViewModifier>(active: E, identity: E) -> AnyTransition { .identity }
    public static func asymmetric(insertion: AnyTransition, removal: AnyTransition) -> AnyTransition { .identity }
    public func combined(with other: AnyTransition) -> AnyTransition { self }
    public func animation(_ animation: Animation?) -> AnyTransition { self }
}
@MainActor @preconcurrency public protocol Transition {
    associatedtype Body: View
    @ViewBuilder func body(content: Content, phase: TransitionPhase) -> Body
    static var properties: TransitionProperties { get }
    typealias Content = PlaceholderContentView<Self>
}
extension Transition { public static var properties: TransitionProperties { TransitionProperties() } }
public struct TransitionProperties: Sendable { public init(hasMotion: Bool = true) {}; public var hasMotion: Bool { true } }
extension AnyTransition { public init<T: Transition>(_ transition: T) { self = .identity } }
public enum TransitionPhase: Sendable { case willAppear, identity, didDisappear; public var isIdentity: Bool { self == .identity }; public var value: Double { 0 } }
public struct BlurReplaceTransition: Transition { public func body(content: Content, phase: TransitionPhase) -> some View { content } }
extension Transition where Self == BlurReplaceTransition { public static var blurReplace: BlurReplaceTransition { .init() } }
extension View {
    public nonisolated func transition(_ t: AnyTransition) -> some View { m }
    public nonisolated func transition<T: Transition>(_ transition: T) -> some View { m }
    public nonisolated func contentTransition(_ t: ContentTransition) -> some View { m }
}
public struct ContentTransition: Equatable, Sendable {
    public static let identity = Self(), opacity = Self(), interpolate = Self(), symbolEffect = Self()
    public static func numericText(countsDown: Bool = false) -> ContentTransition { .identity }
    public static func numericText(value: Double) -> ContentTransition { .identity }
    public static func symbolEffect<T: SymbolEffect & ContentTransitionSymbolEffect>(_ effect: T, options: SymbolEffectOptions = .default) -> ContentTransition { .identity }
}
@resultBuilder public struct KeyframeTrackContentBuilder<Value: Animatable> {
    public static func buildExpression<K: KeyframeTrackContent>(_ e: K) -> K where K.Value == Value { e }
    public static func buildBlock<each K: KeyframeTrackContent>(_ k: repeat each K) -> _TrackContent<Value> { fatalError() }
    public static func buildArray(_ c: [_TrackContent<Value>]) -> _TrackContent<Value> { fatalError() }
}
@resultBuilder public struct KeyframesBuilder<Value> {
    public static func buildExpression<K: Keyframes>(_ e: K) -> K where K.Value == Value { e }
    public static func buildBlock<each K: Keyframes>(_ k: repeat each K) -> _Keyframes<Value> { fatalError() }
    public static func buildExpression<K: KeyframeTrackContent>(_ e: K) -> K where K.Value == Value { e }
    public static func buildBlock<each K: KeyframeTrackContent>(_ k: repeat each K) -> _TrackContent<Value> { fatalError() }
    public static func buildFinalResult<C: KeyframeTrackContent>(_ c: C) -> KeyframeTrack<Value, Value, C> where Value: Animatable { fatalError() }
    public static func buildFinalResult<C: Keyframes>(_ c: C) -> C { c }
}
public protocol Keyframes<Value> { associatedtype Value }
public struct _Keyframes<Value>: Keyframes {}
public protocol KeyframeTrackContent<Value> { associatedtype Value: Animatable }
public struct _TrackContent<Value: Animatable>: KeyframeTrackContent {}
extension Double: Animatable { public var animatableData: Double { get { self } set {} } }
extension CGFloat: Animatable { public var animatableData: CGFloat { get { self } set {} } }
public struct KeyframeTrack<Root, Value: Animatable, Content: KeyframeTrackContent>: Keyframes {
    public init(@KeyframeTrackContentBuilder<Root> content: () -> Content) where Root == Value {}
    public init(_ keyPath: WritableKeyPath<Root, Value>, @KeyframeTrackContentBuilder<Value> content: () -> Content) {}
}
extension KeyframeTrack { public typealias _V = Root }
public struct CubicKeyframe<Value: Animatable>: KeyframeTrackContent { public init(_ to: Value, duration: TimeInterval) {} }
public struct LinearKeyframe<Value: Animatable>: KeyframeTrackContent { public init(_ to: Value, duration: TimeInterval) {} }
public struct SpringKeyframe<Value: Animatable>: KeyframeTrackContent { public init(_ to: Value, duration: TimeInterval? = nil, spring: Spring = Spring()) {} }
public struct MoveKeyframe<Value: Animatable>: KeyframeTrackContent { public init(_ to: Value) {} }
public struct Spring: Sendable { public init(duration: TimeInterval = 0.5, bounce: Double = 0) {}; public static var snappy: Spring { .init() }; public static var bouncy: Spring { .init() } }
extension View {
    public nonisolated func keyframeAnimator<Value>(initialValue: Value, trigger: some Equatable, @ViewBuilder content: @escaping @Sendable (PlaceholderContentView<Self>, Value) -> some View, @KeyframesBuilder<Value> keyframes: @escaping (Value) -> some Keyframes<Value>) -> some View { m }
    public nonisolated func keyframeAnimator<Value>(initialValue: Value, repeating: Bool = true, @ViewBuilder content: @escaping @Sendable (PlaceholderContentView<Self>, Value) -> some View, @KeyframesBuilder<Value> keyframes: @escaping (Value) -> some Keyframes<Value>) -> some View { m }
    public nonisolated func phaseAnimator<Phase: Equatable>(_ phases: some Sequence<Phase>, @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Phase) -> some View, animation: @escaping (Phase) -> Animation? = { _ in .default }) -> some View { m }
    public nonisolated func phaseAnimator<Phase: Equatable>(_ phases: some Sequence<Phase>, trigger: some Equatable, @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Phase) -> some View, animation: @escaping (Phase) -> Animation? = { _ in .default }) -> some View { m }
}

// MARK: Symbol effects
public protocol SymbolEffect: Sendable {}
public protocol DiscreteSymbolEffect: SymbolEffect {}
public protocol IndefiniteSymbolEffect: SymbolEffect {}
public protocol ContentTransitionSymbolEffect: SymbolEffect {}
public protocol TransitionSymbolEffect: SymbolEffect {}
public struct SymbolEffectOptions: Sendable {
    public static let `default` = Self(), repeating = Self(), nonRepeating = Self()
    public static func speed(_ s: Double) -> Self { .default }
    public func speed(_ s: Double) -> Self { self }
    public static func `repeat`(_ b: RepeatBehavior) -> Self { .default }
    public func `repeat`(_ b: RepeatBehavior) -> Self { self }
    public struct RepeatBehavior: Sendable { public static let continuous = Self(); public static func periodic(_ count: Int? = nil, delay: Double? = nil) -> Self { .continuous } }
}
public struct BounceSymbolEffect: DiscreteSymbolEffect, IndefiniteSymbolEffect { public var up: Self { self }; public var down: Self { self }; public var byLayer: Self { self }; public var wholeSymbol: Self { self } }
public struct WiggleSymbolEffect: DiscreteSymbolEffect, IndefiniteSymbolEffect { public var byLayer: Self { self }; public var wholeSymbol: Self { self }; public var left: Self { self }; public var right: Self { self }; public var clockwise: Self { self } }
public struct RotateSymbolEffect: DiscreteSymbolEffect, IndefiniteSymbolEffect { public var byLayer: Self { self }; public var wholeSymbol: Self { self }; public var clockwise: Self { self } }
public struct BreatheSymbolEffect: DiscreteSymbolEffect, IndefiniteSymbolEffect { public var byLayer: Self { self }; public var wholeSymbol: Self { self }; public var pulse: Self { self }; public var plain: Self { self } }
public struct PulseSymbolEffect: DiscreteSymbolEffect, IndefiniteSymbolEffect { public var byLayer: Self { self }; public var wholeSymbol: Self { self } }
public struct VariableColorSymbolEffect: DiscreteSymbolEffect, IndefiniteSymbolEffect { public var iterative: Self { self }; public var cumulative: Self { self }; public var reversing: Self { self } }
public struct ScaleSymbolEffect: IndefiniteSymbolEffect { public var up: Self { self }; public var byLayer: Self { self } }
public struct ReplaceSymbolEffect: ContentTransitionSymbolEffect { public var downUp: Self { self }; public var upUp: Self { self }; public var offUp: Self { self }; public var byLayer: Self { self }; public var magic: Self { self } }
public struct DrawOnSymbolEffect: IndefiniteSymbolEffect, TransitionSymbolEffect { public var byLayer: Self { self }; public var wholeSymbol: Self { self }; public var individually: Self { self } }
extension SymbolEffect where Self == BounceSymbolEffect { public static var bounce: Self { .init() } }
extension SymbolEffect where Self == WiggleSymbolEffect { public static var wiggle: Self { .init() } }
extension SymbolEffect where Self == RotateSymbolEffect { public static var rotate: Self { .init() } }
extension SymbolEffect where Self == BreatheSymbolEffect { public static var breathe: Self { .init() } }
extension SymbolEffect where Self == PulseSymbolEffect { public static var pulse: Self { .init() } }
extension SymbolEffect where Self == VariableColorSymbolEffect { public static var variableColor: Self { .init() } }
extension SymbolEffect where Self == ScaleSymbolEffect { public static var scale: Self { .init() } }
extension SymbolEffect where Self == ReplaceSymbolEffect { public static var replace: Self { .init() } }
extension SymbolEffect where Self == DrawOnSymbolEffect { public static var drawOn: Self { .init() } }
extension View {
    public nonisolated func symbolEffect<T: IndefiniteSymbolEffect & SymbolEffect>(_ effect: T, options: SymbolEffectOptions = .default, isActive: Bool = true) -> some View { m }
    public nonisolated func symbolEffect<T: DiscreteSymbolEffect & SymbolEffect, U: Equatable>(_ effect: T, options: SymbolEffectOptions = .default, value: U) -> some View { m }
    public nonisolated func symbolRenderingMode(_ mode: SymbolRenderingMode?) -> some View { m }
    public nonisolated func symbolVariant(_ v: SymbolVariants) -> some View { m }
}
public struct SymbolRenderingMode: Sendable { public static let hierarchical = Self(), palette = Self(), multicolor = Self(), monochrome = Self() }
public struct SymbolVariants: Sendable { public static let fill = Self(), circle = Self(), none = Self() }

// MARK: Geometry
public enum Edge: Int8, CaseIterable, Sendable { case top, leading, bottom, trailing
    public struct Set: OptionSet, Sendable { public let rawValue: Int8; public init(rawValue: Int8) { self.rawValue = rawValue }
        public static let top = Set(rawValue: 1), leading = Set(rawValue: 2), bottom = Set(rawValue: 4), trailing = Set(rawValue: 8), all = Set(rawValue: 15), horizontal = Set(rawValue: 10), vertical = Set(rawValue: 5) } }
public enum VerticalEdge: Sendable { case top, bottom }
public enum HorizontalEdge: Sendable { case leading, trailing }
public enum Axis: Int8, Sendable { case horizontal, vertical
    public struct Set: OptionSet, Sendable { public let rawValue: Int8; public init(rawValue: Int8) { self.rawValue = rawValue }; public static let horizontal = Set(rawValue: 1), vertical = Set(rawValue: 2) } }
public struct EdgeInsets: Equatable, Sendable { public init() {}; public init(top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) {} ; public var top: CGFloat { 0 }; public var bottom: CGFloat { 0 } }
public struct UnitPoint: Hashable, Sendable { public var x: CGFloat, y: CGFloat; public init(x: CGFloat, y: CGFloat) { self.x = x; self.y = y }
    public static let center = Self(x: 0, y: 0), top = center, bottom = center, leading = center, trailing = center, topLeading = center, topTrailing = center, bottomLeading = center, bottomTrailing = center, zero = center }
public struct HorizontalAlignment: Equatable, Sendable { public static let leading = Self(), center = Self(), trailing = Self() }
public protocol AlignmentID { static func defaultValue(in context: ViewDimensions) -> CGFloat }
public struct VerticalAlignment: Equatable, Sendable { init() {}; public init(_ id: any AlignmentID.Type) {}
    public static let top = Self(), center = Self(), bottom = Self(), firstTextBaseline = Self(), lastTextBaseline = Self() }
public struct Alignment: Equatable, Sendable { public init(horizontal: HorizontalAlignment, vertical: VerticalAlignment) {}
    init() {}
    public static let center = Self(), leading = Self(), trailing = Self(), top = Self(), bottom = Self(), topLeading = Self(), topTrailing = Self(), bottomLeading = Self(), bottomTrailing = Self(), leadingFirstTextBaseline = Self() }
public struct Angle: Hashable, Comparable, Sendable { public var degrees: Double; public init(degrees: Double) { self.degrees = degrees }; public init(radians: Double) { degrees = radians }; public init() { degrees = 0 }
    public var radians: Double { degrees }
    public static func degrees(_ d: Double) -> Angle { Angle(degrees: d) }
    public static func radians(_ d: Double) -> Angle { Angle(degrees: d) }
    public static let zero = Angle()
    public static func < (a: Angle, b: Angle) -> Bool { a.degrees < b.degrees }
    public static func + (a: Angle, b: Angle) -> Angle { a } ; public static func - (a: Angle, b: Angle) -> Angle { a } ; public static prefix func - (a: Angle) -> Angle { a } }
extension CGPoint { public func applying(_ m: ProjectionTransform) -> CGPoint { self } }
public struct ProjectionTransform: Equatable, Sendable {
    public var m11: CGFloat = 1, m12: CGFloat = 0, m13: CGFloat = 0, m21: CGFloat = 0, m22: CGFloat = 1, m23: CGFloat = 0, m31: CGFloat = 0, m32: CGFloat = 0, m33: CGFloat = 1
    public init() {}
    public var isIdentity: Bool { true }
    @discardableResult public mutating func invert() -> Bool { true }
    public func inverted() -> ProjectionTransform { self }
    public init(_ m: CGAffineTransform) {}
    public init(_ m: CATransform3D) {}
    public func concatenating(_ rhs: ProjectionTransform) -> ProjectionTransform { self }
}
public enum ContentMarginPlacement: Sendable { case automatic, scrollContent, scrollIndicators }
@MainActor @preconcurrency public protocol GeometryEffect: Animatable, ViewModifier where Body == Never { nonisolated func effectValue(size: CGSize) -> ProjectionTransform }
extension GeometryEffect { public func ignoredByLayout() -> _IgnoredByLayoutEffect<Self> { fatalError() } }
public struct _IgnoredByLayoutEffect<Base: GeometryEffect>: ViewModifier { public typealias Body = Never }
public protocol CoordinateSpaceProtocol { var coordinateSpace: CoordinateSpace { get } }
public enum CoordinateSpace: Equatable { case global, local, named(AnyHashable); }
public struct NamedCoordinateSpace: CoordinateSpaceProtocol, Equatable { public var coordinateSpace: CoordinateSpace { .local }; public static func named(_ name: some Hashable) -> NamedCoordinateSpace { fatalError() } }
public struct GlobalCoordinateSpace: CoordinateSpaceProtocol { public var coordinateSpace: CoordinateSpace { .global }; public init() {} }
public struct LocalCoordinateSpace: CoordinateSpaceProtocol { public var coordinateSpace: CoordinateSpace { .local }; public init() {} }
extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace { public static func named(_ name: some Hashable) -> NamedCoordinateSpace { fatalError() } }
extension CoordinateSpaceProtocol where Self == GlobalCoordinateSpace { public static var global: GlobalCoordinateSpace { .init() } }
extension CoordinateSpaceProtocol where Self == LocalCoordinateSpace { public static var local: LocalCoordinateSpace { .init() } }
public struct GeometryProxy: Sendable { public var size: CGSize { .zero }; public var safeAreaInsets: EdgeInsets { .init() }; public func frame(in space: some CoordinateSpaceProtocol) -> CGRect { .zero }; public func bounds(of space: NamedCoordinateSpace) -> CGRect? { nil } }
public struct GeometryReader<Content: View>: _Primitive { public init(@ViewBuilder content: @escaping (GeometryProxy) -> Content) {} }
extension View {
    public nonisolated func onGeometryChange<T: Equatable & Sendable>(for type: T.Type, of transform: @escaping @Sendable (GeometryProxy) -> T, action: @escaping (_ newValue: T) -> Void) -> some View { m }
    public nonisolated func onGeometryChange<T: Equatable & Sendable>(for type: T.Type, of transform: @escaping @Sendable (GeometryProxy) -> T, action: @escaping (_ oldValue: T, _ newValue: T) -> Void) -> some View { m }
    public nonisolated func coordinateSpace(_ name: NamedCoordinateSpace) -> some View { m }
    public nonisolated func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View { m }
    public nonisolated func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> some View { m }
    public nonisolated func containerRelativeFrame(_ axes: Axis.Set, alignment: Alignment = .center) -> some View { m }
    public nonisolated func padding(_ insets: EdgeInsets) -> some View { m }
    public nonisolated func padding(_ edges: Edge.Set = .all, _ length: CGFloat? = nil) -> some View { m }
    public nonisolated func padding(_ length: CGFloat) -> some View { m }
    public nonisolated func offset(_ offset: CGSize) -> some View { m }
    public nonisolated func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View { m }
    public nonisolated func position(_ p: CGPoint) -> some View { m }
    public nonisolated func position(x: CGFloat = 0, y: CGFloat = 0) -> some View { m }
    public nonisolated func rotationEffect(_ angle: Angle, anchor: UnitPoint = .center) -> some View { m }
    public nonisolated func rotation3DEffect(_ angle: Angle, axis: (x: CGFloat, y: CGFloat, z: CGFloat), anchor: UnitPoint = .center, anchorZ: CGFloat = 0, perspective: CGFloat = 1) -> some View { m }
    public nonisolated func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some View { m }
    public nonisolated func scaleEffect(_ s: CGSize, anchor: UnitPoint = .center) -> some View { m }
    public nonisolated func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some View { m }
    public nonisolated func aspectRatio(_ ratio: CGFloat? = nil, contentMode: ContentMode) -> some View { m }
    public nonisolated func fixedSize() -> some View { m }
    public nonisolated func fixedSize(horizontal: Bool, vertical: Bool) -> some View { m }
    public nonisolated func layoutPriority(_ p: Double) -> some View { m }
    public nonisolated func zIndex(_ z: Double) -> some View { m }
    public nonisolated func ignoresSafeArea(_ regions: SafeAreaRegions = .all, edges: Edge.Set = .all) -> some View { m }
    public nonisolated func safeAreaInset<V: View>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View { m }
    public nonisolated func safeAreaBar<V: View>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View { m }
    public nonisolated func alignmentGuide(_ g: HorizontalAlignment, computeValue: @escaping @Sendable (ViewDimensions) -> CGFloat) -> some View { m }
    public nonisolated func alignmentGuide(_ g: VerticalAlignment, computeValue: @escaping @Sendable (ViewDimensions) -> CGFloat) -> some View { m }
    public nonisolated func geometryGroup() -> some View { m }
}
public struct ViewDimensions: Equatable { public var width: CGFloat { 0 }; public var height: CGFloat { 0 }; public subscript(guide: HorizontalAlignment) -> CGFloat { 0 }; public subscript(guide: VerticalAlignment) -> CGFloat { 0 } }
public struct SafeAreaRegions: OptionSet, Sendable { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let all = Self(rawValue: 3), container = Self(rawValue: 1), keyboard = Self(rawValue: 2) }
public enum ContentMode: Sendable { case fit, fill }

// MARK: Shapes and styles
public protocol ShapeStyle: Sendable {
    associatedtype Resolved: ShapeStyle = Never
    nonisolated func resolve(in environment: EnvironmentValues) -> Resolved
}
extension ShapeStyle where Resolved == Never { public nonisolated func resolve(in environment: EnvironmentValues) -> Never { fatalError() } }
extension Never: ShapeStyle {}
public struct Color: ShapeStyle, Hashable, Sendable {
    public enum RGBColorSpace: Sendable { case sRGB, sRGBLinear, displayP3 }
    public nonisolated init(_ space: RGBColorSpace = .sRGB, red: Double, green: Double, blue: Double, opacity: Double = 1) {}
    public nonisolated init(hue: Double, saturation: Double, brightness: Double, opacity: Double = 1) {}
    public nonisolated init(white: Double, opacity: Double = 1) {}
    public nonisolated init(_ name: String) {}
    public nonisolated init(uiColor: UIColor) {}
    public nonisolated init(_ color: UIColor) {}
    nonisolated init() {}
    public nonisolated static let white = Color(), black = Color(), clear = Color(), primary = Color(), secondary = Color(), accentColor = Color(), red = Color(), blue = Color(), green = Color(), yellow = Color(), orange = Color(), pink = Color(), purple = Color(), gray = Color(), cyan = Color(), mint = Color(), teal = Color(), indigo = Color(), brown = Color()
    public nonisolated func opacity(_ o: Double) -> Color { self }
    public nonisolated var gradient: AnyGradient { AnyGradient() }
    public nonisolated func mix(with rhs: Color, by fraction: Double, in space: Gradient.ColorSpace = .perceptual) -> Color { self }
    public nonisolated init(_ resolved: Resolved) { self.init(red: 0, green: 0, blue: 0) }
    public struct Resolved: ShapeStyle, Hashable, Sendable {
        public var red: Float, green: Float, blue: Float, opacity: Float
        public var linearRed: Float { get { red } set { red = newValue } }
        public var linearGreen: Float { get { green } set { green = newValue } }
        public var linearBlue: Float { get { blue } set { blue = newValue } }
        public init(colorSpace: Color.RGBColorSpace = .sRGB, red: Float, green: Float, blue: Float, opacity: Float = 1) {
            (self.red, self.green, self.blue, self.opacity) = (red, green, blue, opacity)
        }
        public var cgColor: CGColor { fatalError() }
    }
    public nonisolated func resolve(in environment: EnvironmentValues) -> Resolved { Resolved(red: 0, green: 0, blue: 0, opacity: 1) }
}
@MainActor public final class ImageRenderer<Content: View> {
    public init(content: Content) {}
    public var scale: CGFloat = 1
    public var isOpaque = false
    public var proposedSize = ProposedViewSize.unspecified
    public var cgImage: CGImage? { nil }
    public var uiImage: UIImage? { nil }
}
extension Color: View { public typealias Body = Never; public var body: Never { fatalError() } }
extension UIColor { public convenience init(_ color: Color) { self.init(white: 0, alpha: 0) } }
public struct AnyGradient: ShapeStyle, Hashable, Sendable {}
public struct Gradient: Hashable, Sendable { public enum ColorSpace: Hashable, Sendable { case device, perceptual }
    public struct Stop: Hashable, Sendable { public init(color: Color, location: CGFloat) {} }
    public init(colors: [Color]) {}; public init(stops: [Stop]) {} }
public struct LinearGradient: ShapeStyle, _Primitive { public nonisolated init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {}; public nonisolated init(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) {}; public nonisolated init(gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) {} }
public struct RadialGradient: ShapeStyle, _Primitive { public nonisolated init(colors: [Color], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) {}; public nonisolated init(stops: [Gradient.Stop], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) {} }
public struct EllipticalGradient: ShapeStyle, _Primitive { public nonisolated init(colors: [Color], center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) {} }
public struct AngularGradient: ShapeStyle, _Primitive { public nonisolated init(colors: [Color], center: UnitPoint, angle: Angle = .zero) {}; public nonisolated init(colors: [Color], center: UnitPoint, startAngle: Angle, endAngle: Angle) {}; public nonisolated init(stops: [Gradient.Stop], center: UnitPoint, angle: Angle = .zero) {} }
public struct HierarchicalShapeStyle: ShapeStyle { public static let primary = Self(), secondary = Self(), tertiary = Self(), quaternary = Self() }
public struct AnyShapeStyle: ShapeStyle { public init(_ s: some ShapeStyle) {} }
public struct Material: ShapeStyle { public static let ultraThinMaterial = Self(), thinMaterial = Self(), regularMaterial = Self() }
public struct TintShapeStyle: ShapeStyle {}
public struct BackgroundStyle: ShapeStyle {}
public struct _OpacityShapeStyle<S: ShapeStyle>: ShapeStyle {}
extension ShapeStyle { public func opacity(_ o: Double) -> some ShapeStyle { _OpacityShapeStyle<Self>() } }
extension ShapeStyle where Self == HierarchicalShapeStyle { public static var primary: Self { .init() }; public static var secondary: Self { .init() }; public static var tertiary: Self { .init() }; public static var quaternary: Self { .init() } }
extension ShapeStyle where Self == Material { public static var ultraThinMaterial: Self { .init() }; public static var thinMaterial: Self { .init() }; public static var regularMaterial: Self { .init() } }
extension ShapeStyle where Self == TintShapeStyle { public static var tint: Self { .init() } }
extension ShapeStyle where Self == BackgroundStyle { public static var background: Self { .init() } }
extension ShapeStyle where Self == Color {
    public static var white: Color { .init() }; public static var black: Color { .init() }; public static var clear: Color { .init() }; public static var red: Color { .init() }; public static var blue: Color { .init() }; public static var green: Color { .init() }; public static var yellow: Color { .init() }; public static var orange: Color { .init() }; public static var pink: Color { .init() }; public static var purple: Color { .init() }; public static var gray: Color { .init() }; public static var cyan: Color { .init() }; public static var mint: Color { .init() }; public static var accentColor: Color { .init() } }

public struct StrokeStyle: Equatable, Sendable { public init(lineWidth: CGFloat = 1, lineCap: CGLineCap = .butt, lineJoin: CGLineJoin = .miter, miterLimit: CGFloat = 10, dash: [CGFloat] = [], dashPhase: CGFloat = 0) {} }
public struct FillStyle: Equatable, Sendable { public init(eoFill: Bool = false, antialiased: Bool = true) {} }
public struct Path: Equatable, Sendable, Shape {
    public nonisolated init() {}; public nonisolated init(_ rect: CGRect) {}; public nonisolated init(ellipseIn rect: CGRect) {}; public nonisolated init(_ make: (inout Path) -> Void) {}; public nonisolated init(roundedRect: CGRect, cornerRadius: CGFloat) {}
    public nonisolated func path(in rect: CGRect) -> Path { self }
    public nonisolated var cgPath: CGPath { fatalError() }
    public nonisolated mutating func move(to p: CGPoint) {}
    public nonisolated mutating func addLine(to p: CGPoint) {}
    public nonisolated mutating func addLines(_ p: [CGPoint]) {}
    public nonisolated mutating func addQuadCurve(to p: CGPoint, control: CGPoint) {}
    public nonisolated mutating func addCurve(to p: CGPoint, control1: CGPoint, control2: CGPoint) {}
    public nonisolated mutating func addArc(center: CGPoint, radius: CGFloat, startAngle: Angle, endAngle: Angle, clockwise: Bool) {}
    public nonisolated mutating func addRect(_ r: CGRect) {}
    public nonisolated mutating func addEllipse(in r: CGRect) {}
    public nonisolated mutating func addRoundedRect(in r: CGRect, cornerSize: CGSize) {}
    public nonisolated mutating func addPath(_ p: Path) {}
    public nonisolated mutating func closeSubpath() {}
    public nonisolated var boundingRect: CGRect { .zero }
}
public protocol Shape: Sendable, Animatable, View { nonisolated func path(in rect: CGRect) -> Path }
extension Shape where Body == _ShapeView<Self, AnyShapeStyle> { public var body: _ShapeView<Self, AnyShapeStyle> { fatalError() } }
public struct _ShapeView<S: Shape, F: ShapeStyle>: _Primitive {}
public struct _TransformedShape<S: Shape>: Shape { public nonisolated func path(in rect: CGRect) -> Path { Path() } }
extension Shape {
    public nonisolated func fill<S: ShapeStyle>(_ style: S, style fill: FillStyle = FillStyle()) -> _ShapeView<Self, S> { fatalError() }
    public nonisolated func fill(style: FillStyle = FillStyle()) -> _ShapeView<Self, AnyShapeStyle> { fatalError() }
    public nonisolated func stroke<S: ShapeStyle>(_ style: S, lineWidth: CGFloat = 1) -> _ShapeView<Self, S> { fatalError() }
    public nonisolated func stroke<S: ShapeStyle>(_ style: S, style stroke: StrokeStyle) -> _ShapeView<Self, S> { fatalError() }
    public nonisolated func stroke(lineWidth: CGFloat = 1) -> _ShapeView<Self, AnyShapeStyle> { fatalError() }
    public nonisolated func trim(from: CGFloat = 0, to: CGFloat = 1) -> some Shape { _TransformedShape<Self>() }
    public nonisolated func rotation(_ angle: Angle, anchor: UnitPoint = .center) -> some Shape { _TransformedShape<Self>() }
    public nonisolated func size(_ size: CGSize) -> some Shape { _TransformedShape<Self>() }
}
extension _ShapeView {
    public func fill<T: ShapeStyle>(_ style: T) -> _ShapeView<S, T> { fatalError() }
    public func stroke<T: ShapeStyle>(_ style: T, lineWidth: CGFloat = 1) -> _ShapeView<S, T> { fatalError() }
}
extension _ShapeView where S: InsettableShape {
    public func strokeBorder<T: ShapeStyle>(_ style: T, lineWidth: CGFloat = 1) -> _ShapeView<S, T> { fatalError() }
}
public protocol InsettableShape: Shape { associatedtype InsetShape: InsettableShape; nonisolated func inset(by amount: CGFloat) -> InsetShape }
extension InsettableShape {
    public nonisolated func strokeBorder<S: ShapeStyle>(_ style: S, lineWidth: CGFloat = 1, antialiased: Bool = true) -> _ShapeView<Self, S> { fatalError() }
    public nonisolated func strokeBorder<S: ShapeStyle>(_ style: S, style stroke: StrokeStyle, antialiased: Bool = true) -> _ShapeView<Self, S> { fatalError() }
    public nonisolated func strokeBorder(lineWidth: CGFloat = 1, antialiased: Bool = true) -> _ShapeView<Self, AnyShapeStyle> { fatalError() }
    public nonisolated func strokeBorder(style: StrokeStyle, antialiased: Bool = true) -> _ShapeView<Self, AnyShapeStyle> { fatalError() }
}
public enum RoundedCornerStyle: Sendable { case circular, continuous }
public struct Rectangle: InsettableShape { public nonisolated init() {}; public nonisolated func path(in r: CGRect) -> Path { Path() }; public nonisolated func inset(by a: CGFloat) -> Rectangle { self } }
public struct Circle: InsettableShape { public nonisolated init() {}; public nonisolated func path(in r: CGRect) -> Path { Path() }; public nonisolated func inset(by a: CGFloat) -> Circle { self } }
public struct Ellipse: InsettableShape { public nonisolated init() {}; public nonisolated func path(in r: CGRect) -> Path { Path() }; public nonisolated func inset(by a: CGFloat) -> Ellipse { self } }
public struct Capsule: InsettableShape { public nonisolated init(style: RoundedCornerStyle = .continuous) {}; public nonisolated func path(in r: CGRect) -> Path { Path() }; public nonisolated func inset(by a: CGFloat) -> Capsule { self } }
public struct RoundedRectangle: InsettableShape { public nonisolated init(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {}; public nonisolated init(cornerSize: CGSize, style: RoundedCornerStyle = .continuous) {}; public nonisolated func path(in r: CGRect) -> Path { Path() }; public nonisolated func inset(by a: CGFloat) -> RoundedRectangle { self } }
public struct UnevenRoundedRectangle: InsettableShape { public nonisolated init(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0, topTrailingRadius: CGFloat = 0, style: RoundedCornerStyle = .continuous) {}; public nonisolated func path(in r: CGRect) -> Path { Path() }; public nonisolated func inset(by a: CGFloat) -> Self { self } }
public struct AnyShape: Shape { public nonisolated init(_ s: some Shape) {}; public nonisolated func path(in r: CGRect) -> Path { Path() } }
extension Shape where Self == Circle { public nonisolated static var circle: Circle { .init() } }
extension Shape where Self == Capsule { public nonisolated static var capsule: Capsule { .init() } }
extension Shape where Self == Rectangle { public nonisolated static var rect: Rectangle { .init() } }
extension Shape where Self == Ellipse { public nonisolated static var ellipse: Ellipse { .init() } }
extension Shape where Self == RoundedRectangle { public nonisolated static func rect(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) -> RoundedRectangle { .init(cornerRadius: cornerRadius) } }

// MARK: Liquid Glass
public struct Glass: Equatable, Sendable { public static let regular = Glass(), clear = Glass(), identity = Glass(); public func tint(_ color: Color?) -> Glass { self }; public func interactive(_ on: Bool = true) -> Glass { self } }
public struct DefaultGlassEffectShape: Shape { public nonisolated init() {}; public nonisolated func path(in r: CGRect) -> Path { Path() } }
public struct GlassEffectContainer<Content: View>: _Primitive { public init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {} }
public struct GlassEffectTransition: Sendable { public static let matchedGeometry = Self(), materialize = Self(), identity = Self() }
extension View {
    public nonisolated func glassEffect(_ glass: Glass = .regular, in shape: some Shape = DefaultGlassEffectShape()) -> some View { m }
    public nonisolated func glassEffectID(_ id: (some Hashable & Sendable)?, in namespace: Namespace.ID) -> some View { m }
    public nonisolated func glassEffectUnion(id: (some Hashable & Sendable)?, namespace: Namespace.ID) -> some View { m }
    public nonisolated func glassEffectTransition(_ t: GlassEffectTransition) -> some View { m }
}

// MARK: Modifiers
extension View {
    public nonisolated func opacity(_ o: Double) -> some View { m }
    public nonisolated func font(_ font: Font?) -> some View { m }
    public nonisolated func fontWeight(_ w: Font.Weight?) -> some View { m }
    public nonisolated func fontDesign(_ d: Font.Design?) -> some View { m }
    public nonisolated func foregroundStyle<S: ShapeStyle>(_ style: S) -> some View { m }
    public nonisolated func foregroundStyle<A: ShapeStyle, B: ShapeStyle>(_ a: A, _ b: B) -> some View { m }
    public nonisolated func tint(_ color: Color?) -> some View { m }
    public nonisolated func tint<S: ShapeStyle>(_ tint: S) -> some View { m }
    public nonisolated func background<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { m }
    public nonisolated func background<B: View>(_ background: B, alignment: Alignment = .center) -> some View { m }
    public nonisolated func background<S: ShapeStyle>(_ style: S, ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View { m }
    public nonisolated func background<S: ShapeStyle, T: Shape>(_ style: S, in shape: T, fillStyle: FillStyle = FillStyle()) -> some View { m }
    public nonisolated func overlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { m }
    public nonisolated func overlay<O: View>(_ overlay: O, alignment: Alignment = .center) -> some View { m }
    public nonisolated func mask<M: View>(alignment: Alignment = .center, @ViewBuilder _ mask: () -> M) -> some View { m }
    public nonisolated func clipShape<S: Shape>(_ shape: S, style: FillStyle = FillStyle()) -> some View { m }
    public nonisolated func clipped(antialiased: Bool = false) -> some View { m }
    public nonisolated func cornerRadius(_ r: CGFloat) -> some View { m }
    public nonisolated func contentShape<S: Shape>(_ shape: S, eoFill: Bool = false) -> some View { m }
    public nonisolated func contentShape<S: Shape>(_ kind: ContentShapeKinds, _ shape: S, eoFill: Bool = false) -> some View { m }
    public nonisolated func shadow(color: Color = .black, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View { m }
    public nonisolated func blur(radius: CGFloat, opaque: Bool = false) -> some View { m }
    public nonisolated func drawingGroup(opaque: Bool = false) -> some View { m }
    public nonisolated func compositingGroup() -> some View { m }
    public nonisolated func blendMode(_ b: BlendMode) -> some View { m }
    public nonisolated func brightness(_ a: Double) -> some View { m }
    public nonisolated func saturation(_ a: Double) -> some View { m }
    public nonisolated func redacted(reason: RedactionReasons) -> some View { m }
    public nonisolated func hidden() -> some View { m }
    public nonisolated func id<ID: Hashable>(_ id: ID) -> some View { m }
    public nonisolated func tag<V: Hashable>(_ tag: V) -> some View { m }
    public nonisolated func disabled(_ d: Bool) -> some View { m }
    public nonisolated func allowsHitTesting(_ e: Bool) -> some View { m }
    public nonisolated func multilineTextAlignment(_ a: TextAlignment) -> some View { m }
    public nonisolated func lineLimit(_ n: Int?) -> some View { m }
    public nonisolated func lineLimit(_ r: ClosedRange<Int>) -> some View { m }
    public nonisolated func lineLimit(_ n: Int, reservesSpace: Bool) -> some View { m }
    public nonisolated func lineSpacing(_ s: CGFloat) -> some View { m }
    public nonisolated func minimumScaleFactor(_ f: CGFloat) -> some View { m }
    public nonisolated func truncationMode(_ t: Text.TruncationMode) -> some View { m }
    public nonisolated func monospacedDigit() -> some View { m }
    public nonisolated func textCase(_ c: Text.Case?) -> some View { m }
    public nonisolated func tracking(_ t: CGFloat) -> some View { m }
    public nonisolated func bold(_ on: Bool = true) -> some View { m }
    public nonisolated func dynamicTypeSize(_ s: DynamicTypeSize) -> some View { m }
    public nonisolated func dynamicTypeSize<T: RangeExpression>(_ r: T) -> some View where T.Bound == DynamicTypeSize { m }
    public nonisolated func labelsHidden() -> some View { m }
    public nonisolated func labelStyle<S: LabelStyle>(_ s: S) -> some View { m }
    public nonisolated func controlSize(_ s: ControlSize) -> some View { m }
    public nonisolated func textSelection<S: TextSelectability>(_ s: S) -> some View { m }
    public nonisolated func statusBarHidden(_ h: Bool = true) -> some View { m }
    public nonisolated func persistentSystemOverlays(_ v: Visibility) -> some View { m }
    public nonisolated func badge(_ n: Int) -> some View { m }
    public nonisolated func onAppear(perform action: (() -> Void)? = nil) -> some View { m }
    public nonisolated func onDisappear(perform action: (() -> Void)? = nil) -> some View { m }
    public nonisolated func task(priority: TaskPriority = .userInitiated, @_inheritActorContext _ action: sending @escaping @isolated(any) () async -> Void) -> some View { m }
    public nonisolated func task<T: Equatable>(id value: T, priority: TaskPriority = .userInitiated, @_inheritActorContext _ action: sending @escaping @isolated(any) () async -> Void) -> some View { m }
    public nonisolated func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping (_ oldValue: V, _ newValue: V) -> Void) -> some View { m }
    public nonisolated func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping () -> Void) -> some View { m }
    public nonisolated func onReceive<S>(_ s: S, perform: @escaping (S) -> Void) -> some View { m }
    public nonisolated func onOpenURL(perform: @escaping (URL) -> Void) -> some View { m }
    public nonisolated func onSubmit(of triggers: SubmitTriggers = .text, _ action: @escaping () -> Void) -> some View { m }
    public nonisolated func submitLabel(_ l: SubmitLabel) -> some View { m }
    public nonisolated func autocorrectionDisabled(_ d: Bool = true) -> some View { m }
    public nonisolated func textInputAutocapitalization(_ a: TextInputAutocapitalization?) -> some View { m }
    public nonisolated func keyboardType(_ t: UIKeyboardType) -> some View { m }
    public nonisolated func focused(_ c: FocusState<Bool>.Binding) -> some View { m }
    public nonisolated func focused<V: Hashable>(_ b: FocusState<V>.Binding, equals v: V) -> some View { m }
    public nonisolated func scrollIndicators(_ v: ScrollIndicatorVisibility, axes: Axis.Set = [.vertical, .horizontal]) -> some View { m }
    public nonisolated func scrollDismissesKeyboard(_ m: ScrollDismissesKeyboardMode) -> some View { self.m }
    public nonisolated func scrollBounceBehavior(_ b: ScrollBounceBehavior, axes: Axis.Set = [.vertical]) -> some View { m }
    public nonisolated func scrollContentBackground(_ v: Visibility) -> some View { m }
    public nonisolated func scrollDisabled(_ d: Bool) -> some View { m }
    public nonisolated func scrollClipDisabled(_ d: Bool = true) -> some View { m }
    public nonisolated func scrollTargetLayout(isEnabled: Bool = true) -> some View { m }
    public nonisolated func scrollTargetBehavior(_ b: some ScrollTargetBehavior) -> some View { m }
    public nonisolated func scrollPosition(id: Binding<(some Hashable)?>, anchor: UnitPoint? = nil) -> some View { m }
    public nonisolated func scrollPosition(_ p: Binding<ScrollPosition>, anchor: UnitPoint? = nil) -> some View { m }
    public nonisolated func contentMargins(_ edges: Edge.Set = .all, _ length: CGFloat?, for placement: ContentMarginPlacement = .automatic) -> some View { m }
    public nonisolated func scrollEdgeEffectStyle(_ s: ScrollEdgeEffectStyle?, for edges: Edge.Set) -> some View { m }
    public nonisolated func scrollEdgeEffectHidden(_ h: Bool = true, for edges: Edge.Set = .all) -> some View { m }
    public nonisolated func defaultScrollAnchor(_ a: UnitPoint?) -> some View { m }
    public nonisolated func onScrollPhaseChange(_ action: @escaping (_ old: ScrollPhase, _ new: ScrollPhase) -> Void) -> some View { m }
    public nonisolated func onScrollPhaseChange(_ action: @escaping (_ old: ScrollPhase, _ new: ScrollPhase, _ context: ScrollPhaseChangeContext) -> Void) -> some View { m }
    public nonisolated func onScrollGeometryChange<T: Equatable>(for type: T.Type, of transform: @escaping (ScrollGeometry) -> T, action: @escaping (_ old: T, _ new: T) -> Void) -> some View { m }
    public nonisolated func onScrollVisibilityChange(threshold: Double = 0.5, _ action: @escaping (Bool) -> Void) -> some View { m }
    public nonisolated func scrollTransition(_ c: ScrollTransitionConfiguration = .interactive, axis: Axis? = nil, transition: @escaping (EmptyVisualEffect, ScrollTransitionPhase) -> some VisualEffect) -> some View { m }
    public nonisolated func visualEffect(_ effect: @escaping @Sendable (EmptyVisualEffect, GeometryProxy) -> some VisualEffect) -> some View { m }
    public nonisolated func sensoryFeedback<T: Equatable>(_ f: SensoryFeedback, trigger: T) -> some View { m }
    public nonisolated func sensoryFeedback<T: Equatable>(_ f: SensoryFeedback, trigger: T, condition: @escaping (T, T) -> Bool) -> some View { m }
    public nonisolated func sensoryFeedback<T: Equatable>(trigger: T, _ f: @escaping (T, T) -> SensoryFeedback?) -> some View { m }
    public nonisolated func buttonStyle<S: ButtonStyle>(_ s: S) -> some View { m }
    public nonisolated func buttonStyle<S: PrimitiveButtonStyle>(_ s: S) -> some View { m }
    public nonisolated func buttonBorderShape(_ s: ButtonBorderShape) -> some View { m }
    public nonisolated func buttonRepeatBehavior(_ b: ButtonRepeatBehavior) -> some View { m }
    public nonisolated func pickerStyle<S: PickerStyle>(_ s: S) -> some View { m }
    public nonisolated func toggleStyle<S: ToggleStyle>(_ s: S) -> some View { m }
    public nonisolated func textFieldStyle<S: TextFieldStyle>(_ s: S) -> some View { m }
    public nonisolated func listStyle<S: ListStyle>(_ s: S) -> some View { m }
    public nonisolated func listRowBackground<V: View>(_ v: V?) -> some View { m }
    public nonisolated func listRowSeparator(_ v: Visibility, edges: VerticalEdge? = nil) -> some View { m }
    public nonisolated func listRowInsets(_ i: EdgeInsets?) -> some View { m }
    public nonisolated func listRowSpacing(_ s: CGFloat?) -> some View { m }
    public nonisolated func swipeActions<T: View>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> T) -> some View { m }
    public nonisolated func contextMenu<M: View>(@ViewBuilder menuItems: () -> M) -> some View { m }
    public nonisolated func navigationTitle(_ t: String) -> some View { m }
    public nonisolated func navigationTitle(_ t: Text) -> some View { m }
    public nonisolated func navigationBarTitleDisplayMode(_ mode: NavigationBarItem.TitleDisplayMode) -> some View { m }
    public nonisolated func navigationBarBackButtonHidden(_ h: Bool = true) -> some View { m }
    public nonisolated func navigationDestination<D: Hashable, C: View>(for data: D.Type, @ViewBuilder destination: @escaping (D) -> C) -> some View { m }
    public nonisolated func navigationTransition(_ s: some NavigationTransition) -> some View { m }
    public nonisolated func matchedTransitionSource(id: some Hashable, in ns: Namespace.ID) -> some View { m }
    public nonisolated func matchedTransitionSource(id: some Hashable, in ns: Namespace.ID, configuration: (EmptyMatchedTransitionSourceConfiguration) -> some MatchedTransitionSourceConfiguration) -> some View { m }
    public nonisolated func matchedGeometryEffect<ID: Hashable>(id: ID, in ns: Namespace.ID, properties: MatchedGeometryProperties = .frame, anchor: UnitPoint = .center, isSource: Bool = true) -> some View { m }
    public nonisolated func toolbar<C: ToolbarContent>(@ToolbarContentBuilder content: () -> C) -> some View { m }
    public nonisolated func toolbar<C: View>(@ViewBuilder content: () -> C) -> some View { m }
    public nonisolated func toolbar(_ v: Visibility, for bars: ToolbarPlacement...) -> some View { m }
    public nonisolated func toolbarBackground(_ v: Visibility, for bars: ToolbarPlacement...) -> some View { m }
    public nonisolated func toolbarBackgroundVisibility(_ v: Visibility, for bars: ToolbarPlacement...) -> some View { m }
    public nonisolated func toolbarColorScheme(_ c: ColorScheme?, for bars: ToolbarPlacement...) -> some View { m }
    public nonisolated func sheet<C: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View { m }
    public nonisolated func sheet<I: Identifiable, C: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> C) -> some View { m }
    public nonisolated func fullScreenCover<C: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View { m }
    public nonisolated func fullScreenCover<I: Identifiable, C: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> C) -> some View { m }
    public nonisolated func interactiveDismissDisabled(_ d: Bool = true) -> some View { m }
    public nonisolated func presentationDetents(_ d: Set<PresentationDetent>) -> some View { m }
    public nonisolated func presentationDragIndicator(_ v: Visibility) -> some View { m }
    public nonisolated func presentationBackground<S: ShapeStyle>(_ s: S) -> some View { m }
    public nonisolated func presentationBackground<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { m }
    public nonisolated func presentationCornerRadius(_ r: CGFloat?) -> some View { m }
    public nonisolated func presentationSizing(_ s: some PresentationSizing) -> some View { m }
    public nonisolated func alert<A: View>(_ title: String, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View { m }
    public nonisolated func alert<A: View, M: View>(_ title: String, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { m }
    public nonisolated func alert<A: View, M: View, T>(_ title: String, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View { m }
    public nonisolated func confirmationDialog<A: View>(_ title: String, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A) -> some View { m }
    public nonisolated func confirmationDialog<A: View, M: View>(_ title: String, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { m }
    public nonisolated func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: String? = nil) -> some View { m }
    public nonisolated func onDrag(_ data: @escaping () -> NSItemProvider) -> some View { m }
    public nonisolated func onDrag<V: View>(_ data: @escaping () -> NSItemProvider, @ViewBuilder preview: () -> V) -> some View { m }
    public nonisolated func onDrop(of types: [UTType], isTargeted: Binding<Bool>?, perform: @escaping ([NSItemProvider]) -> Bool) -> some View { m }
    public nonisolated func onDrop(of types: [UTType], delegate: any DropDelegate) -> some View { m }
    public nonisolated func tabItem<V: View>(@ViewBuilder _ label: () -> V) -> some View { m }
    public nonisolated func tabBarMinimizeBehavior(_ b: TabBarMinimizeBehavior) -> some View { m }
    public nonisolated func hoverEffect() -> some View { m }
    public nonisolated func defersSystemGestures(on edges: Edge.Set) -> some View { m }
    public nonisolated func luminanceToAlpha() -> some View { m }
    public nonisolated func projectionEffect(_ t: ProjectionTransform) -> some View { m }
    public nonisolated func textRenderer<T>(_ r: T) -> some View { m }
    public nonisolated func typesettingLanguage(_ l: Locale.Language) -> some View { m }
}
public struct ContentShapeKinds: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let interaction = Self(rawValue: 1), dragPreview = Self(rawValue: 2), contextMenuPreview = Self(rawValue: 4), accessibility = Self(rawValue: 8), hoverEffect = Self(rawValue: 16) }
public enum BlendMode: Sendable { case normal, plusLighter, screen, overlay, multiply, softLight }
public struct RedactionReasons: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let placeholder = Self(rawValue: 1) }
public enum TextAlignment: Sendable { case leading, center, trailing }
public enum Visibility: Sendable { case automatic, visible, hidden }
public enum ControlSize: Sendable { case mini, small, regular, large, extraLarge }
public struct SubmitTriggers: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let text = Self(rawValue: 1), search = Self(rawValue: 2) }
public struct SubmitLabel: Sendable { public static var done: Self { .init() }; public static var next: Self { .init() }; public static var go: Self { .init() }; public static var send: Self { .init() }; public static var search: Self { .init() }; public static var `return`: Self { .init() } }
public struct TextInputAutocapitalization: Sendable { public static var never: Self { .init() }; public static var words: Self { .init() }; public static var sentences: Self { .init() }; public static var characters: Self { .init() } }
public struct ScrollIndicatorVisibility: Sendable { public static var automatic: Self { .init() }; public static var visible: Self { .init() }; public static var hidden: Self { .init() }; public static var never: Self { .init() } }
public struct ScrollDismissesKeyboardMode: Sendable { public static var automatic: Self { .init() }; public static var immediately: Self { .init() }; public static var interactively: Self { .init() }; public static var never: Self { .init() } }
public struct ScrollBounceBehavior: Sendable { public static var automatic: Self { .init() }; public static var always: Self { .init() }; public static var basedOnSize: Self { .init() } }
public protocol ScrollTargetBehavior {}
public struct PagingScrollTargetBehavior: ScrollTargetBehavior {}
public struct ViewAlignedScrollTargetBehavior: ScrollTargetBehavior {}
extension ScrollTargetBehavior where Self == PagingScrollTargetBehavior { public static var paging: Self { .init() } }
extension ScrollTargetBehavior where Self == ViewAlignedScrollTargetBehavior { public static var viewAligned: Self { .init() } }
public struct ScrollPosition: Equatable, Sendable { public init(edge: Edge? = nil) {}; public mutating func scrollTo(edge: Edge) {}; public mutating func scrollTo(id: some Hashable, anchor: UnitPoint? = nil) {} }
public struct ScrollEdgeEffectStyle: Sendable { public static var automatic: Self { .init() }; public static var soft: Self { .init() }; public static var hard: Self { .init() } }
public enum ScrollPhase: Equatable, Sendable { case idle, tracking, interacting, decelerating, animating; public var isScrolling: Bool { self != .idle } }
public struct ScrollPhaseChangeContext { public var geometry: ScrollGeometry { .init() } }
public struct ScrollGeometry: Equatable, Sendable { public var contentOffset: CGPoint { .zero }; public var contentSize: CGSize { .zero }; public var contentInsets: EdgeInsets { .init() }; public var visibleRect: CGRect { .zero }; public var containerSize: CGSize { .zero } }
public struct ScrollTransitionConfiguration: Sendable { public static let interactive = Self(), identity = Self(), animated = Self(); public func threshold(_ t: ScrollTransitionConfiguration.Threshold) -> Self { self }; public struct Threshold: Sendable { public static let visible = Self(), centered = Self(); public static func visible(_ a: Double) -> Self { .visible } } }
@frozen public enum ScrollTransitionPhase: Sendable { case topLeading, identity, bottomTrailing; public var isIdentity: Bool { self == .identity }; public var value: Double { 0 } }
public protocol VisualEffect: Sendable, Animatable {}
public struct EmptyVisualEffect: VisualEffect { public init() {} }
extension VisualEffect {
    public func opacity(_ o: Double) -> some VisualEffect { EmptyVisualEffect() }
    public func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some VisualEffect { EmptyVisualEffect() }
    public func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some VisualEffect { EmptyVisualEffect() }
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some VisualEffect { EmptyVisualEffect() }
    public func rotationEffect(_ a: Angle, anchor: UnitPoint = .center) -> some VisualEffect { EmptyVisualEffect() }
    public func blur(radius: CGFloat) -> some VisualEffect { EmptyVisualEffect() }
}
public struct SensoryFeedback: Equatable, Sendable { public static let success = Self(), warning = Self(), error = Self(), selection = Self(), increase = Self(), decrease = Self(), impact = Self(); public static func impact(weight: Weight = .medium, intensity: Double = 1) -> Self { .impact }; public static func impact(flexibility: Flexibility, intensity: Double = 1) -> Self { .impact }; public struct Weight: Equatable, Sendable { public static let light = Self(), medium = Self(), heavy = Self() }; public struct Flexibility: Equatable, Sendable { public static let soft = Self(), rigid = Self(), solid = Self() } }
public protocol NavigationTransition {}
public struct ZoomNavigationTransition: NavigationTransition {}
extension NavigationTransition where Self == ZoomNavigationTransition { public static func zoom(sourceID: some Hashable, in ns: Namespace.ID) -> Self { .init() } }
public protocol MatchedTransitionSourceConfiguration: Sendable {}
extension MatchedTransitionSourceConfiguration {
    public func background(_ style: Color) -> some MatchedTransitionSourceConfiguration { self }
    public func clipShape(_ shape: RoundedRectangle) -> some MatchedTransitionSourceConfiguration { self }
    public func shadow(color: Color = .black, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some MatchedTransitionSourceConfiguration { self }
}
public struct EmptyMatchedTransitionSourceConfiguration: MatchedTransitionSourceConfiguration {}
public struct MatchedGeometryProperties: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let frame = Self(rawValue: 3), position = Self(rawValue: 1), size = Self(rawValue: 2) }
public struct PresentationDetent: Hashable, Sendable { public static let medium = Self(), large = Self(); public static func height(_ h: CGFloat) -> Self { .large }; public static func fraction(_ f: CGFloat) -> Self { .large } }
public protocol PresentationSizing {}
public struct SearchFieldPlacement: Sendable { public static let automatic = Self() }
public struct TabBarMinimizeBehavior: Sendable { public static let onScrollDown = Self(), never = Self(), automatic = Self() }
public struct UTType: Hashable, Sendable { public static let plainText = Self(), text = Self(), data = Self(), utf8PlainText = Self() }
public protocol DropDelegate { func performDrop(info: DropInfo) -> Bool }
public struct DropInfo { public var location: CGPoint { .zero } }
public enum DropOperation: Sendable { case cancel, forbidden, copy, move }
public struct DropProposal: Sendable { public init(operation: DropOperation) {} }

// MARK: Accessibility
extension View {
    public nonisolated func accessibilityIdentifier(_ id: String) -> some View { m }
    public nonisolated func accessibilityLabel(_ l: String) -> some View { m }
    public nonisolated func accessibilityLabel(_ l: Text) -> some View { m }
    public nonisolated func accessibilityValue(_ l: String) -> some View { m }
    public nonisolated func accessibilityHint(_ l: String) -> some View { m }
    public nonisolated func accessibilityHidden(_ h: Bool) -> some View { m }
    public nonisolated func accessibilityHidden(_ h: Bool, isEnabled: Bool) -> some View { m }
    public nonisolated func accessibilityElement(children: AccessibilityChildBehavior = .ignore) -> some View { m }
    public nonisolated func accessibilityAddTraits(_ t: AccessibilityTraits) -> some View { m }
    public nonisolated func accessibilityRemoveTraits(_ t: AccessibilityTraits) -> some View { m }
    public nonisolated func accessibilityAction(_ kind: AccessibilityActionKind = .default, _ handler: @escaping () -> Void) -> some View { m }
    public nonisolated func accessibilityAction(named name: String, _ handler: @escaping () -> Void) -> some View { m }
    public nonisolated func accessibilityAction(named name: Text, _ handler: @escaping () -> Void) -> some View { m }
    public nonisolated func accessibilityAdjustableAction(_ handler: @escaping (AccessibilityAdjustmentDirection) -> Void) -> some View { m }
    public nonisolated func accessibilitySortPriority(_ p: Double) -> some View { m }
    public nonisolated func accessibilityInputLabels(_ l: [String]) -> some View { m }
    public nonisolated func accessibilityRepresentation<V: View>(@ViewBuilder representation: () -> V) -> some View { m }
    public nonisolated func accessibilityShowsLargeContentViewer() -> some View { m }
    public nonisolated func accessibilityActions<C: View>(@ViewBuilder _ content: () -> C) -> some View { m }
}
public struct AccessibilityChildBehavior: Hashable, Sendable { public static let ignore = Self(), contain = Self(), combine = Self() }
public struct AccessibilityTraits: SetAlgebra, Sendable {
    public init() {}
    public typealias Element = AccessibilityTraits
    public static let isButton = Self(), isHeader = Self(), isSelected = Self(), isImage = Self(), isStaticText = Self(), updatesFrequently = Self(), isToggle = Self(), allowsDirectInteraction = Self(), isModal = Self(), playsSound = Self(), startsMediaSession = Self()
    public func contains(_ m: Self) -> Bool { false }
    public func union(_ o: Self) -> Self { self }
    public func intersection(_ o: Self) -> Self { self }
    public func symmetricDifference(_ o: Self) -> Self { self }
    public mutating func insert(_ n: Self) -> (inserted: Bool, memberAfterInsert: Self) { (true, n) }
    public mutating func remove(_ m: Self) -> Self? { nil }
    public mutating func update(with n: Self) -> Self? { nil }
    public mutating func formUnion(_ o: Self) {}
    public mutating func formIntersection(_ o: Self) {}
    public mutating func formSymmetricDifference(_ o: Self) {}
}
public struct AccessibilityActionKind: Equatable, Sendable { public static let `default` = Self(), escape = Self(), magicTap = Self() }
public enum AccessibilityAdjustmentDirection: Sendable { case increment, decrement }

// MARK: Text
public struct Font: Hashable, Sendable {
    public enum TextStyle: CaseIterable, Sendable { case largeTitle, title, title2, title3, headline, subheadline, body, callout, footnote, caption, caption2 }
    public struct Weight: Hashable, Sendable { public static let ultraLight = Self(), thin = Self(), light = Self(), regular = Self(), medium = Self(), semibold = Self(), bold = Self(), heavy = Self(), black = Self() }
    public enum Design: Hashable, Sendable { case `default`, rounded, serif, monospaced }
    public static let largeTitle = Font(), title = Font(), title2 = Font(), title3 = Font(), headline = Font(), subheadline = Font(), body = Font(), callout = Font(), footnote = Font(), caption = Font(), caption2 = Font()
    public static func system(size: CGFloat, weight: Weight? = nil, design: Design? = nil) -> Font { .body }
    public static func system(_ style: TextStyle, design: Design? = nil, weight: Weight? = nil) -> Font { .body }
    public static func custom(_ name: String, size: CGFloat) -> Font { .body }
    public func weight(_ w: Weight) -> Font { self }
    public func bold() -> Font { self }
    public func italic() -> Font { self }
    public func monospacedDigit() -> Font { self }
    public func monospaced() -> Font { self }
    public func leading(_ l: Leading) -> Font { self }
    public enum Leading: Sendable { case standard, tight, loose }
}
public struct LocalizedStringKey: ExpressibleByStringInterpolation, Equatable, Sendable { public init(stringLiteral value: String) {}; public init(_ value: String) {} }
public struct Text: _Primitive, Equatable, Sendable {
    public enum TruncationMode: Sendable { case head, tail, middle }
    public enum Case: Sendable { case uppercase, lowercase }
    @_disfavoredOverload public nonisolated init<S: StringProtocol>(_ content: S) {}
    public nonisolated init(_ key: LocalizedStringKey) {}
    public nonisolated init(verbatim: String) {}
    @_disfavoredOverload public nonisolated init(_ a: AttributedString) {}
    public nonisolated init(_ image: Image) {}
    public nonisolated init(_ date: Date, style: DateStyle) {}
    public nonisolated init(timerInterval: ClosedRange<Date>, pauseTime: Date? = nil, countsDown: Bool = true, showsHours: Bool = true) {}
    public nonisolated init<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String {}
    public struct DateStyle: Equatable, Sendable { public static let timer = Self(), relative = Self(), time = Self(), date = Self(), offset = Self() }
    public nonisolated func font(_ f: Font?) -> Text { self }
    public nonisolated func fontWeight(_ w: Font.Weight?) -> Text { self }
    public nonisolated func bold() -> Text { self }
    public nonisolated func italic() -> Text { self }
    public nonisolated func foregroundStyle<S: ShapeStyle>(_ s: S) -> Text { self }
    public nonisolated func foregroundColor(_ c: Color?) -> Text { self }
    public nonisolated func monospacedDigit() -> Text { self }
    public nonisolated func tracking(_ t: CGFloat) -> Text { self }
    public nonisolated func kerning(_ t: CGFloat) -> Text { self }
    public nonisolated func strikethrough(_ on: Bool = true, color: Color? = nil) -> Text { self }
    public nonisolated func underline(_ on: Bool = true, color: Color? = nil) -> Text { self }
    public nonisolated func baselineOffset(_ o: CGFloat) -> Text { self }
    public nonisolated static func + (a: Text, b: Text) -> Text { a }
}
public struct Image: _Primitive, Equatable, Sendable {
    public nonisolated init(systemName: String) {}
    public nonisolated init(systemName: String, variableValue: Double?) {}
    public nonisolated init(_ name: String) {}
    public nonisolated init(uiImage: UIImage) {}
    public nonisolated init(decorative cgImage: CGImage, scale: CGFloat) {}
    public nonisolated func resizable(capInsets: EdgeInsets = EdgeInsets(), resizingMode: ResizingMode = .stretch) -> Image { self }
    public enum ResizingMode: Sendable { case tile, stretch }
    public nonisolated func renderingMode(_ m: TemplateRenderingMode?) -> Image { self }
    public nonisolated func interpolation(_ i: Interpolation) -> Image { self }
    public nonisolated func symbolRenderingMode(_ m: SymbolRenderingMode?) -> Image { self }
    public enum TemplateRenderingMode: Sendable { case template, original }
    public enum Interpolation: Sendable { case none, low, medium, high }
}
extension View { public nonisolated func scaledToFit() -> some View { m }; public nonisolated func scaledToFill() -> some View { m }; public nonisolated func imageScale(_ s: Int) -> some View { m }; public nonisolated func strikethrough(_ on: Bool = true, color: Color? = nil) -> some View { m }; public nonisolated func underline(_ on: Bool = true, color: Color? = nil) -> some View { m } }

// MARK: Containers
public struct ProposedViewSize: Equatable, Sendable {
    public var width: CGFloat?
    public var height: CGFloat?
    public static let zero = Self(width: 0, height: 0), unspecified = Self(width: nil, height: nil), infinity = Self(width: .infinity, height: .infinity)
    public init(width: CGFloat?, height: CGFloat?) { self.width = width; self.height = height }
    public init(_ size: CGSize) { width = size.width; height = size.height }
    public func replacingUnspecifiedDimensions(by size: CGSize = CGSize(width: 10, height: 10)) -> CGSize { size }
}
public protocol LayoutValueKey { associatedtype Value; static var defaultValue: Value { get } }
public struct LayoutSubview: Equatable {
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { .zero }
    public func dimensions(in proposal: ProposedViewSize) -> ViewDimensions { ViewDimensions() }
    public func place(at position: CGPoint, anchor: UnitPoint = .topLeading, proposal: ProposedViewSize) {}
    public subscript<K: LayoutValueKey>(key: K.Type) -> K.Value { K.defaultValue }
    public var priority: Double { 0 }
}
public struct LayoutSubviews: Equatable, RandomAccessCollection, Sendable {
    public typealias SubSequence = LayoutSubviews
    public var startIndex: Int { 0 }
    public var endIndex: Int { 0 }
    public subscript(index: Int) -> LayoutSubview { LayoutSubview() }
    public subscript(bounds: Range<Int>) -> LayoutSubviews { self }
}
public protocol Layout: Animatable {
    associatedtype Cache = Void
    typealias Subviews = LayoutSubviews
    func makeCache(subviews: Subviews) -> Cache
    func updateCache(_ cache: inout Cache, subviews: Subviews)
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache)
}
extension Layout {
    public func updateCache(_ cache: inout Cache, subviews: Subviews) {}
    public func callAsFunction<V: View>(@ViewBuilder _ content: () -> V) -> some View { _Modified<EmptyView>() }
}
extension Layout where Cache == () { public func makeCache(subviews: Subviews) {} }
extension View { public nonisolated func layoutValue<K: LayoutValueKey>(key: K.Type, value: K.Value) -> some View { m } }
public struct VStack<Content: View>: _Primitive { public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {} }
public struct HStack<Content: View>: _Primitive { public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {} }
public struct ZStack<Content: View>: _Primitive { public init(alignment: Alignment = .center, @ViewBuilder content: () -> Content) {} }
public struct LazyVStack<Content: View>: _Primitive { public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> Content) {} }
public struct LazyHStack<Content: View>: _Primitive { public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {} }
public struct PinnedScrollableViews: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let sectionHeaders = Self(rawValue: 1) }
public struct GridItem: Sendable { public enum Size: Sendable { case fixed(CGFloat), flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity), adaptive(minimum: CGFloat, maximum: CGFloat = .infinity) }; public init(_ size: Size = .flexible(), spacing: CGFloat? = nil, alignment: Alignment? = nil) {} }
public struct LazyVGrid<Content: View>: _Primitive { public init(columns: [GridItem], alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {} }
public struct Grid<Content: View>: _Primitive { public init(alignment: Alignment = .center, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {} }
public struct GridRow<Content: View>: _Primitive { public init(alignment: VerticalAlignment? = nil, @ViewBuilder content: () -> Content) {} }
public struct ScrollView<Content: View>: _Primitive { public init(_ axes: Axis.Set = .vertical, @ViewBuilder content: () -> Content) {} }
public struct ScrollViewProxy { public func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint? = nil) {} }
public struct ScrollViewReader<Content: View>: _Primitive { public init(@ViewBuilder content: @escaping (ScrollViewProxy) -> Content) {} }
public struct Group<Content>: Sendable {}
extension Group: View where Content: View { public typealias Body = Never; public var body: Never { fatalError() }; public init(@ViewBuilder content: () -> Content) {} }
@MainActor public struct Subview: _Primitive, Identifiable { public struct ID: Hashable, Sendable {}; public nonisolated var id: ID { ID() } }
public struct SubviewsCollection: RandomAccessCollection { public var startIndex: Int { 0 }; public var endIndex: Int { 0 }; public subscript(i: Int) -> Subview { fatalError() } }
extension SubviewsCollection: View { public typealias Body = Never; public var body: Never { fatalError() } }
extension Group { public init<Base: View, Result: View>(subviews view: Base, @ViewBuilder transform: @escaping (SubviewsCollection) -> Result) where Content == _SubviewsResult<Result> {} }
public struct _SubviewsResult<R: View>: _Primitive {}
public struct ViewThatFits<Content: View>: _Primitive { public init(in axes: Axis.Set = [.horizontal, .vertical], @ViewBuilder content: () -> Content) {} }
public struct Spacer: _Primitive { public nonisolated init(minLength: CGFloat? = nil) {} }
public struct Divider: _Primitive { public nonisolated init() {} }
public struct List<Selection, Content: View>: _Primitive { public init(@ViewBuilder content: () -> Content) where Selection == Never {} }
public struct Form<Content: View>: _Primitive { public init(@ViewBuilder content: () -> Content) {} }
public struct Section<Parent, Content, Footer>: _Primitive {}
extension Section where Parent: View, Content: View, Footer: View { public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent, @ViewBuilder footer: () -> Footer) {} }
extension Section where Parent == EmptyView, Content: View, Footer == EmptyView { public init(@ViewBuilder content: () -> Content) {} }
extension Section where Parent: View, Content: View, Footer == EmptyView { public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent) {} }
extension Section where Parent == EmptyView, Content: View, Footer: View { public init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {} }
extension Section where Parent == Text, Content: View, Footer == EmptyView { public init(_ title: String, @ViewBuilder content: () -> Content) {} }
@MainActor @preconcurrency public protocol DynamicViewContent: View {}
public struct ForEach<Data: RandomAccessCollection, ID: Hashable, Content> {}
extension ForEach: View where Content: View { public typealias Body = Never; public var body: Never { fatalError() } }
extension ForEach: DynamicViewContent where Content: View {}
extension ForEach where Content: View {
    public init(_ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder content: @escaping (Data.Element) -> Content) {}
}
extension ForEach where ID == Data.Element.ID, Content: View, Data.Element: Identifiable {
    public init(_ data: Data, @ViewBuilder content: @escaping (Data.Element) -> Content) {}
}
extension ForEach where Data == Range<Int>, ID == Int, Content: View {
    public init(_ data: Range<Int>, @ViewBuilder content: @escaping (Int) -> Content) {}
}
extension DynamicViewContent {
    public func onDelete(perform: ((IndexSet) -> Void)?) -> some DynamicViewContent { ForEach<Range<Int>, Int, EmptyView>(0..<1) { _ in EmptyView() } }
    public func onMove(perform: ((IndexSet, Int) -> Void)?) -> some DynamicViewContent { ForEach<Range<Int>, Int, EmptyView>(0..<1) { _ in EmptyView() } }
}
public struct NavigationStack<Data, Root: View>: _Primitive { public init(@ViewBuilder root: () -> Root) where Data == Never {}; public init<D>(path: Binding<[D]>, @ViewBuilder root: () -> Root) where Data == [D] {} }
public struct NavigationLink<Label: View, Destination: View>: _Primitive { public init(@ViewBuilder destination: () -> Destination, @ViewBuilder label: () -> Label) {}; public init<P: Hashable>(value: P?, @ViewBuilder label: () -> Label) where Destination == Never {} }
public struct NavigationBarItem: Sendable { public enum TitleDisplayMode: Sendable { case automatic, inline, large } }
public struct ToolbarPlacement: Sendable { public static let navigationBar = Self(), tabBar = Self(), bottomBar = Self(), automatic = Self() }
@MainActor @preconcurrency public protocol ToolbarContent { associatedtype Body: ToolbarContent; @ToolbarContentBuilder var body: Body { get } }
extension Never: ToolbarContent {}
@resultBuilder public struct ToolbarContentBuilder { public static func buildExpression<C: ToolbarContent>(_ c: C) -> C { c }; public static func buildBlock<C: ToolbarContent>(_ c: C) -> C { c }; public static func buildBlock<each C: ToolbarContent>(_ c: repeat each C) -> _TupleToolbar { fatalError() }; public static func buildIf<C: ToolbarContent>(_ c: C?) -> C? { c } }
extension Optional: ToolbarContent where Wrapped: ToolbarContent { public typealias Body = Never; public var body: Never { fatalError() } }
public struct _TupleToolbar: ToolbarContent { public typealias Body = Never; public var body: Never { fatalError() } }
public struct ToolbarItemPlacement: Sendable { public static let automatic = Self(), principal = Self(), topBarLeading = Self(), topBarTrailing = Self(), confirmationAction = Self(), cancellationAction = Self(), primaryAction = Self(), destructiveAction = Self(), bottomBar = Self(), keyboard = Self() }
public struct ToolbarItem<Content: View>: ToolbarContent { public typealias Body = Never; public var body: Never { fatalError() }; public init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> Content) {} }
public struct ToolbarItemGroup<Content: View>: ToolbarContent { public typealias Body = Never; public var body: Never { fatalError() }; public init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> Content) {} }
public struct ToolbarSpacer: ToolbarContent { public typealias Body = Never; public var body: Never { fatalError() }; public init(_ s: SpacerSizing = .flexible, placement: ToolbarItemPlacement = .automatic) {}; }
public struct SpacerSizing: Sendable { public static let fixed = Self(), flexible = Self() }
public protocol TimelineSchedule { }
public struct AnimationTimelineSchedule: TimelineSchedule { public init(minimumInterval: Double? = nil, paused: Bool = false) {} }
public struct PeriodicTimelineSchedule: TimelineSchedule {}
public struct EveryMinuteTimelineSchedule: TimelineSchedule {}
extension TimelineSchedule where Self == AnimationTimelineSchedule { public static var animation: Self { .init() }; public static func animation(minimumInterval: Double? = nil, paused: Bool = false) -> Self { .init() } }
extension TimelineSchedule where Self == PeriodicTimelineSchedule { public static func periodic(from: Date, by: TimeInterval) -> Self { .init() } }
extension TimelineSchedule where Self == EveryMinuteTimelineSchedule { public static var everyMinute: Self { .init() } }
public struct TimelineViewDefaultContext { public var date: Date { .now } }
public struct TimelineView<Schedule: TimelineSchedule, Content: View>: _Primitive { public init(_ s: Schedule, @ViewBuilder content: @escaping (TimelineViewDefaultContext) -> Content) {} }
public struct GraphicsContext {
    public var opacity: Double = 1
    public var blendMode: BlendMode = .normal
    public struct Shading: Sendable { public static func color(_ c: Color) -> Shading { .init() }; public static func style<S: ShapeStyle>(_ s: S) -> Shading { .init() }; public static func linearGradient(_ g: Gradient, startPoint: CGPoint, endPoint: CGPoint) -> Shading { .init() }; public static func radialGradient(_ g: Gradient, center: CGPoint, startRadius: CGFloat, endRadius: CGFloat) -> Shading { .init() } }
    public struct ResolvedText { public func measure(in s: CGSize) -> CGSize { s } }
    public struct ResolvedImage { public var size: CGSize { .zero } }
    public func fill(_ p: Path, with s: Shading, style: FillStyle = FillStyle()) {}
    public func stroke(_ p: Path, with s: Shading, lineWidth: CGFloat = 1) {}
    public func stroke(_ p: Path, with s: Shading, style: StrokeStyle) {}
    public mutating func translateBy(x: CGFloat, y: CGFloat) {}
    public mutating func rotate(by a: Angle) {}
    public mutating func scaleBy(x: CGFloat, y: CGFloat) {}
    public mutating func clip(to p: Path) {}
    public func resolve(_ t: Text) -> ResolvedText { .init() }
    public func resolve(_ i: Image) -> ResolvedImage { .init() }
    public func draw(_ t: Text, at p: CGPoint, anchor: UnitPoint = .center) {}
    public func draw(_ t: ResolvedText, at p: CGPoint, anchor: UnitPoint = .center) {}
    public func draw(_ i: ResolvedImage, at p: CGPoint, anchor: UnitPoint = .center) {}
    public func draw(_ i: ResolvedImage, in r: CGRect) {}
    public func drawLayer(content: (inout GraphicsContext) -> Void) {}
}
public struct Canvas<Symbols: View>: _Primitive { public init(opaque: Bool = false, rendersAsynchronously: Bool = false, renderer: @escaping (inout GraphicsContext, CGSize) -> Void) where Symbols == EmptyView {} }

// MARK: Controls
@MainActor @preconcurrency public protocol ButtonStyle { associatedtype Body: View; @ViewBuilder func makeBody(configuration: Configuration) -> Body; typealias Configuration = ButtonStyleConfiguration }
@MainActor @preconcurrency public protocol PrimitiveButtonStyle { }
public struct ButtonStyleConfiguration { public struct Label: _Primitive {}; public let label: Label; public let isPressed: Bool; public let role: ButtonRole? }
public struct ButtonRole: Equatable, Sendable { public static let destructive = Self(), cancel = Self(), confirm = Self(), close = Self() }
public struct GlassButtonStyle: PrimitiveButtonStyle { public init(_ glass: Glass = .regular) {} }
public struct GlassProminentButtonStyle: PrimitiveButtonStyle {}
public struct PlainButtonStyle: PrimitiveButtonStyle {}
public struct BorderedButtonStyle: PrimitiveButtonStyle {}
public struct BorderedProminentButtonStyle: PrimitiveButtonStyle {}
public struct BorderlessButtonStyle: PrimitiveButtonStyle {}
extension PrimitiveButtonStyle where Self == GlassButtonStyle { public static var glass: Self { .init() }; public static func glass(_ g: Glass) -> Self { .init() } }
extension PrimitiveButtonStyle where Self == GlassProminentButtonStyle { public static var glassProminent: Self { .init() } }
extension PrimitiveButtonStyle where Self == PlainButtonStyle { public static var plain: Self { .init() } }
extension PrimitiveButtonStyle where Self == BorderedButtonStyle { public static var bordered: Self { .init() } }
extension PrimitiveButtonStyle where Self == BorderedProminentButtonStyle { public static var borderedProminent: Self { .init() } }
extension PrimitiveButtonStyle where Self == BorderlessButtonStyle { public static var borderless: Self { .init() } }
public struct ButtonBorderShape: Equatable, Sendable { public static let circle = Self(), capsule = Self(), automatic = Self(), roundedRectangle = Self(); public static func roundedRectangle(radius: CGFloat) -> Self { .capsule } }
public struct ButtonRepeatBehavior: Sendable { public static let enabled = Self(), disabled = Self(), automatic = Self() }
public struct Button<Label: View>: _Primitive {
    public init(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> Label) {}
    public init(role: ButtonRole?, action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> Label) {}
}
extension Button where Label == Text {
    public init(_ title: String, action: @escaping @MainActor () -> Void) {}
    public init(_ title: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {}
}
extension Button where Label == SwiftUI.Label<Text, Image> {
    public init(_ title: String, systemImage: String, action: @escaping @MainActor () -> Void) {}
    public init(_ title: String, systemImage: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {}
}
public struct Label<Title: View, Icon: View>: _Primitive { public init(@ViewBuilder title: () -> Title, @ViewBuilder icon: () -> Icon) {} }
extension Label where Title == Text, Icon == Image { @_disfavoredOverload public init<S: StringProtocol>(_ title: S, systemImage: String) {}; public init(_ key: LocalizedStringKey, systemImage: String) {} }
@MainActor @preconcurrency public protocol LabelStyle {}
public struct IconOnlyLabelStyle: LabelStyle {}
public struct TitleAndIconLabelStyle: LabelStyle {}
extension LabelStyle where Self == IconOnlyLabelStyle { public static var iconOnly: Self { .init() } }
extension LabelStyle where Self == TitleAndIconLabelStyle { public static var titleAndIcon: Self { .init() } }
@MainActor @preconcurrency public protocol PickerStyle {}
@MainActor @preconcurrency public protocol ToggleStyle {}
public struct SwitchToggleStyle: ToggleStyle {}
extension ToggleStyle where Self == SwitchToggleStyle { public static var `switch`: Self { .init() } }
@MainActor @preconcurrency public protocol TextFieldStyle {}
@MainActor @preconcurrency public protocol ListStyle {}
public struct PlainListStyle: ListStyle {}
public struct InsetGroupedListStyle: ListStyle {}
extension ListStyle where Self == PlainListStyle { public static var plain: Self { .init() } }
extension ListStyle where Self == InsetGroupedListStyle { public static var insetGrouped: Self { .init() } }
public struct Toggle<Label: View>: _Primitive { public init(isOn: Binding<Bool>, @ViewBuilder label: () -> Label) {} }
extension Toggle where Label == Text { public init(_ title: String, isOn: Binding<Bool>) {} }
public struct Slider<Label: View, ValueLabel: View>: _Primitive { public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where Label == EmptyView, ValueLabel == EmptyView {}; public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where Label == EmptyView, ValueLabel == EmptyView, V.Stride: BinaryFloatingPoint {} }
public struct Stepper<Label: View>: _Primitive { public init<V: Strideable>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label) {} }
public struct Picker<Label: View, Selection: Hashable, Content: View>: _Primitive { public init(selection: Binding<Selection>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {} }
extension Picker where Label == Text { public init(_ title: String, selection: Binding<Selection>, @ViewBuilder content: () -> Content) {} }
public struct Menu<Label: View, Content: View>: _Primitive { public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {} }
public struct TextField<Label: View>: _Primitive {}
extension TextField where Label == Text { @_disfavoredOverload public init<S: StringProtocol>(_ title: S, text: Binding<String>, axis: Axis) {}; public init<S: StringProtocol>(_ title: S, text: Binding<String>, prompt: Text? = nil) {}; public init(_ title: LocalizedStringKey, text: Binding<String>, axis: Axis) {} }
public struct TextEditor: _Primitive { public init(text: Binding<String>) {} }
public struct ProgressView<Label: View, Value: View>: _Primitive { public init() where Label == EmptyView, Value == EmptyView {}; public init<V: BinaryFloatingPoint>(value: V?, total: V = 1.0) where Label == EmptyView, Value == EmptyView {}; public init(_ t: String) where Label == Text, Value == EmptyView {} }
public struct ContentUnavailableView<Label: View, Description: View, Actions: View>: _Primitive { public init(@ViewBuilder label: () -> Label, @ViewBuilder description: () -> Description = { EmptyView() }, @ViewBuilder actions: () -> Actions = { EmptyView() }) {} }
extension ContentUnavailableView where Label == SwiftUI.Label<Text, Image>, Description == Text?, Actions == EmptyView { public init(_ title: String, systemImage: String, description: Text? = nil) {} }
public protocol TextSelectability {}
public struct EnabledTextSelectability: TextSelectability {}
extension TextSelectability where Self == EnabledTextSelectability { public static var enabled: Self { .init() } }
public struct Link<Label: View>: _Primitive { public init(destination: URL, @ViewBuilder label: () -> Label) {} }
extension Link where Label == Text { public init(_ title: String, destination: URL) {} }
public struct ShareLink<Label: View>: _Primitive { public init(item: String, @ViewBuilder label: () -> Label) {} }
public struct Tab<Value, Content: View>: _Primitive {
    public init(_ title: String, systemImage: String, value: Value, @ViewBuilder content: () -> Content) where Value: Hashable {}
    public init(_ title: String, systemImage: String, @ViewBuilder content: () -> Content) where Value == Never {}
}
public struct TabView<Selection, Content: View>: _Primitive { public init(selection: Binding<Selection>, @ViewBuilder content: () -> Content) {} }
public struct EditButton: _Primitive { public init() {} }

// MARK: Gestures
@MainActor @preconcurrency public protocol Gesture<Value> { associatedtype Value; associatedtype Body: Gesture; var body: Body { get } }
extension Never: Gesture { public typealias Value = Never }
public struct _GestureStub<Value>: Gesture { public typealias Body = Never; public var body: Never { fatalError() } }
extension Gesture {
    public func onEnded(_ action: @escaping (Value) -> Void) -> _GestureStub<Value> { fatalError() }
    public func updating<S>(_ state: GestureState<S>, body: @escaping (Value, inout S, inout Transaction) -> Void) -> _GestureStub<Value> { fatalError() }
    public func simultaneously<O: Gesture>(with other: O) -> _GestureStub<Void> { fatalError() }
    public func sequenced<O: Gesture>(before other: O) -> _GestureStub<Void> { fatalError() }
}
extension Gesture where Value: Equatable { public func onChanged(_ action: @escaping (Value) -> Void) -> _GestureStub<Value> { fatalError() } }
public struct DragGesture: Gesture { public typealias Body = Never; public var body: Never { fatalError() }
    public struct Value: Equatable, Sendable { public var time: Date { .now }; public var location: CGPoint { .zero }; public var startLocation: CGPoint { .zero }; public var translation: CGSize { .zero }; public var velocity: CGSize { .zero }; public var predictedEndTranslation: CGSize { .zero }; public var predictedEndLocation: CGPoint { .zero } }
    public init(minimumDistance: CGFloat = 10, coordinateSpace: some CoordinateSpaceProtocol = LocalCoordinateSpace.local) {} }
public struct TapGesture: Gesture { public typealias Body = Never; public typealias Value = Void; public var body: Never { fatalError() }; public init(count: Int = 1) {} }
public struct SpatialTapGesture: Gesture { public typealias Body = Never; public var body: Never { fatalError() }; public struct Value: Equatable, Sendable { public var location: CGPoint { .zero } }; public init(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol = LocalCoordinateSpace.local) {} }
public struct LongPressGesture: Gesture { public typealias Body = Never; public typealias Value = Bool; public var body: Never { fatalError() }; public init(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10) {} }
public struct GestureMask: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let all = Self(rawValue: 3), gesture = Self(rawValue: 1), subviews = Self(rawValue: 2), none: GestureMask = [] }
extension View {
    public nonisolated func gesture<T: Gesture>(_ g: T, including mask: GestureMask = .all) -> some View { m }
    public nonisolated func gesture(_ r: some UIGestureRecognizerRepresentable) -> some View { m }
    public nonisolated func simultaneousGesture<T: Gesture>(_ g: T, including mask: GestureMask = .all) -> some View { m }
    public nonisolated func highPriorityGesture<T: Gesture>(_ g: T, including mask: GestureMask = .all) -> some View { m }
    public nonisolated func onTapGesture(count: Int = 1, perform: @escaping () -> Void) -> some View { m }
    public nonisolated func onTapGesture(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol = LocalCoordinateSpace.local, perform: @escaping (CGPoint) -> Void) -> some View { m }
    public nonisolated func onLongPressGesture(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10, perform: @escaping () -> Void, onPressingChanged: ((Bool) -> Void)? = nil) -> some View { m }
}

// MARK: UIKit bridges
@MainActor @preconcurrency public protocol UIViewRepresentable: View where Body == Never {
    associatedtype UIViewType: UIView
    associatedtype Coordinator = Void
    func makeUIView(context: Context) -> UIViewType
    func updateUIView(_ uiView: UIViewType, context: Context)
    func makeCoordinator() -> Coordinator
    static func dismantleUIView(_ uiView: UIViewType, coordinator: Coordinator)
    typealias Context = UIViewRepresentableContext<Self>
}
extension UIViewRepresentable { public var body: Never { fatalError() }; public static func dismantleUIView(_ uiView: UIViewType, coordinator: Coordinator) {} }
extension UIViewRepresentable where Coordinator == Void { public func makeCoordinator() {} }
@MainActor @preconcurrency public protocol UIViewControllerRepresentable: View where Body == Never {
    associatedtype UIViewControllerType: UIViewController
    func makeUIViewController(context: Context) -> UIViewControllerType
    func updateUIViewController(_ uiViewController: UIViewControllerType, context: Context)
    typealias Context = UIViewControllerRepresentableContext<Self>
}
extension UIViewControllerRepresentable { public var body: Never { fatalError() } }
@MainActor @preconcurrency public struct UIViewControllerRepresentableContext<R: UIViewControllerRepresentable> {}
@MainActor @preconcurrency public struct UIViewRepresentableContext<R: UIViewRepresentable> { public var coordinator: R.Coordinator { fatalError() }; public var environment: EnvironmentValues { fatalError() }; public var transaction: Transaction { fatalError() } }
@MainActor @preconcurrency public protocol UIGestureRecognizerRepresentable {
    associatedtype UIGestureRecognizerType: UIGestureRecognizer
    associatedtype Coordinator = Void
    typealias Context = UIGestureRecognizerRepresentableContext<Self>
    func makeUIGestureRecognizer(context: Context) -> UIGestureRecognizerType
    func updateUIGestureRecognizer(_ recognizer: UIGestureRecognizerType, context: Context)
    func handleUIGestureRecognizerAction(_ recognizer: UIGestureRecognizerType, context: Context)
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator
    typealias CoordinateSpaceConverter = UIGestureRecognizerRepresentableCoordinateSpaceConverter
}
extension UIGestureRecognizerRepresentable { public func updateUIGestureRecognizer(_ recognizer: UIGestureRecognizerType, context: Context) {}; public func handleUIGestureRecognizerAction(_ recognizer: UIGestureRecognizerType, context: Context) {} }
extension UIGestureRecognizerRepresentable where Coordinator == Void { public func makeCoordinator(converter: CoordinateSpaceConverter) {} }
@MainActor @preconcurrency public struct UIGestureRecognizerRepresentableContext<R: UIGestureRecognizerRepresentable> { public var coordinator: R.Coordinator { fatalError() }; public var converter: UIGestureRecognizerRepresentableCoordinateSpaceConverter { fatalError() } }
@MainActor @preconcurrency public struct UIGestureRecognizerRepresentableCoordinateSpaceConverter { public var localLocation: CGPoint { .zero }; public var localTranslation: CGPoint? { nil }; public var localVelocity: CGPoint? { nil }; public func location(in s: some CoordinateSpaceProtocol) -> CGPoint { .zero } }
@MainActor open class UIHostingController<Content: View>: UIViewController { public init(rootView: Content) { super.init() }; public func sizeThatFits(in size: CGSize) -> CGSize { size } }
