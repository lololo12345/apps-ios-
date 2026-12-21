import SwiftUI
@_exported import Foundation
public struct Product: Identifiable, Hashable, Sendable {
    public let id: String
    public var displayName: String { "" }
    public var description: String { "" }
    public var displayPrice: String { "" }
    public var price: Decimal { 0 }
    public enum PurchaseResult: Sendable { case success(VerificationResult<Transaction>), userCancelled, pending }
    public enum PurchaseError: Error, Sendable { case invalidQuantity, productUnavailable, purchaseNotAllowed, ineligibleForOffer, invalidOfferIdentifier, invalidOfferPrice, invalidOfferSignature, missingOfferParameters }
    public struct PurchaseOption: Hashable, Sendable {}
    public static func products<C: Collection>(for ids: C) async throws -> [Product] where C.Element == String { [] }
    @MainActor public func purchase(options: Set<PurchaseOption> = []) async throws -> PurchaseResult { .pending }
}
public enum VerificationResult<Signed> { public enum VerificationError: Error, Sendable { case invalid }; case unverified(Signed, VerificationError), verified(Signed); public var unsafePayloadValue: Signed { fatalError() }; public var payloadValue: Signed { get throws { fatalError() } } }
extension VerificationResult: Sendable where Signed: Sendable {}
public struct Transaction: Identifiable, Hashable, Sendable {
    public let id: UInt64
    public var productID: String { "" }
    public var revocationDate: Date? { nil }
    public var purchaseDate: Date { .now }
    public func finish() async {}
    public struct Transactions: AsyncSequence, Sendable { public typealias Element = VerificationResult<Transaction>; public struct AsyncIterator: AsyncIteratorProtocol, Sendable { public mutating func next() async -> Element? { nil } }; public func makeAsyncIterator() -> AsyncIterator { .init() } }
    public static var updates: Transactions { .init() }
    public static var unfinished: Transactions { .init() }
    public static var all: Transactions { .init() }
    public static var currentEntitlements: Transactions { .init() }
}
public enum StoreKitError: Error, Sendable { case unknown, userCancelled, networkError(URLError), systemError(any Error), notAvailableInStorefront, notEntitled, unsupported }
@MainActor @preconcurrency public struct PurchaseAction: Sendable { public func callAsFunction(_ p: Product, options: Set<Product.PurchaseOption> = []) async throws -> Product.PurchaseResult { .pending } }
@MainActor @preconcurrency public struct RequestReviewAction: Sendable { public func callAsFunction() {} }
extension EnvironmentValues { public var purchase: PurchaseAction { fatalError() } }
public enum AppStore { public static var canMakePayments: Bool { true }; public static func sync() async throws {} }
