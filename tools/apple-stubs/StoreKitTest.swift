@_exported import StoreKit
public final class SKTestSession: @unchecked Sendable {
    public init(contentsOf url: URL) throws {}
    public init(configurationFileNamed: String) throws {}
    public func resetToDefaultState() {}
    public func clearTransactions() {}
    public var disableDialogs = false, askToBuyEnabled = false, interruptedPurchasesEnabled = false, failTransactionsEnabled = false
    public enum FailureError: Sendable { case unknown, cannotConnectToHost, notConnectedToInternet, invalidSignature, cloudServiceNetworkConnectionFailed }
    public var failureError = FailureError.unknown
    public var storefront = "", locale = Locale.current
    public func allTransactions() -> [SKTestTransaction] { [] }
    public func approveAskToBuyTransaction(identifier: UInt) throws {}
    public func declineAskToBuyTransaction(identifier: UInt) throws {}
    public func refundTransaction(identifier: UInt) throws {}
    public func buyProduct(productIdentifier: String) throws {}
    @discardableResult public func buyProduct(identifier: String, options: Set<Product.PurchaseOption> = []) async throws -> Transaction { fatalError() }
    public enum StoreKitAPI: Sendable { case purchase, loadProducts }
    public enum FailError: Error, Sendable { case generic(StoreKitError), purchase(Product.PurchaseError) }
    public func setSimulatedError(_ error: StoreKitError?, forAPI: LoadProductsAPI) async throws {}
    public func setSimulatedError(_ error: PurchaseFailure?, forAPI: PurchaseAPI) async throws {}
    public struct LoadProductsAPI: Sendable { public static var loadProducts: Self { .init() } }
    public struct PurchaseAPI: Sendable { public static var purchase: Self { .init() } }
    public enum PurchaseFailure: Error, Sendable { case generic(StoreKitError), purchase(Product.PurchaseError) }
}
public final class SKTestTransaction: @unchecked Sendable { public var identifier: UInt { 0 }; public var productIdentifier: String { "" }; public var pendingAskToBuyConfirmation: Bool { false } }
