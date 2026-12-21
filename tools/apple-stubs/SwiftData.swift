import SwiftUI
@_exported import Foundation
@attached(extension, conformances: PersistentModel) public macro Model() = #externalMacro(module: "AppleStubMacros", type: "ModelMacro")
public protocol PersistentModel: AnyObject, Observable, Hashable, Identifiable {}
extension PersistentModel {
    public static func == (a: Self, b: Self) -> Bool { a === b }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
    public var persistentModelID: PersistentIdentifier { fatalError() }
    public var isDeleted: Bool { false }
}
public struct PersistentIdentifier: Hashable, Sendable {}
public struct Schema: Sendable { public init(_ types: [any PersistentModel.Type]) {} }
public struct ModelConfiguration: Sendable {
    public struct CloudKitDatabase: Sendable { public static let none = Self(), automatic = Self() }
    public init(_ name: String? = nil, schema: Schema? = nil, isStoredInMemoryOnly: Bool = false, allowsSave: Bool = true, cloudKitDatabase: CloudKitDatabase = .automatic) {}
}
public final class ModelContainer: Sendable {
    public init(for schema: Schema, configurations: ModelConfiguration...) throws {}
    public init(for types: any PersistentModel.Type..., configurations: ModelConfiguration...) throws {}
    @MainActor public var mainContext: ModelContext { fatalError() }
}
public final class ModelContext {
    public init(_ container: ModelContainer) {}
    public var autosaveEnabled = true
    public var hasChanges: Bool { false }
    public func insert<T: PersistentModel>(_ model: T) {}
    public func delete<T: PersistentModel>(_ model: T) {}
    public func delete<T: PersistentModel>(model: T.Type, where predicate: Predicate<T>? = nil, includeSubclasses: Bool = true) throws {}
    public func fetch<T: PersistentModel>(_ d: FetchDescriptor<T>) throws -> [T] { [] }
    public func fetchCount<T: PersistentModel>(_ d: FetchDescriptor<T>) throws -> Int { 0 }
    public func save() throws {}
    public func transaction(block: () throws -> Void) throws {}
}
public struct FetchDescriptor<T: PersistentModel> {
    public var predicate: Predicate<T>?, sortBy: [SortDescriptor<T>], fetchLimit: Int?
    public var propertiesToFetch: [PartialKeyPath<T>] = []
    public init(predicate: Predicate<T>? = nil, sortBy: [SortDescriptor<T>] = []) { self.predicate = predicate; self.sortBy = sortBy }
}
@MainActor @propertyWrapper public struct Query<Element: PersistentModel>: @preconcurrency DynamicProperty {
    public var wrappedValue: [Element] { fatalError() }
    public init() {}
    public init(filter: Predicate<Element>? = nil, sort: [SortDescriptor<Element>] = [], animation: Animation = .default) {}
    public init<Value: Comparable>(filter: Predicate<Element>? = nil, sort: KeyPath<Element, Value>, order: SortOrder = .forward, animation: Animation = .default) {}
    public init(_ descriptor: FetchDescriptor<Element>, animation: Animation = .default) {}
}
extension View { public func modelContainer(_ c: ModelContainer) -> some View { self }; public func modelContext(_ c: ModelContext) -> some View { self } }
extension Scene { public func modelContainer(_ c: ModelContainer) -> some Scene { self } }
extension EnvironmentValues { public var modelContext: ModelContext { get { fatalError() } set {} } }
