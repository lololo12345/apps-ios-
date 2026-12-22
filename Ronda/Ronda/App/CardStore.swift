import Foundation
import SwiftData

/// Where the group's own cards live (Ajustes → Mis cartas). Opening the store reads the disk, and only Ajustes and four
/// games need it: it is opened in the background as the app starts, instead of keeping the first screen waiting.
enum CardStore {
    static let container: ModelContainer = {
        let schema = Schema([CustomCard.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: LaunchOptions.isUITesting, cloudKitDatabase: .none)
        if let container = try? ModelContainer(for: schema, configurations: configuration) { return container }
        // Custom cards are a nice-to-have: if the store cannot be opened, keep playing with an in-memory one.
        // An in-memory store with a static schema cannot fail.
        return try! ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
    }()

    /// Opens the store off the main thread. Whoever needs it before it is ready waits for this same opening: a static
    /// constant is only ever made once.
    ///
    /// Then, with the launch out of the way, it asks for a few cards. The first question is the slow one, because that is when the store
    /// learns how to read them, and neither the first game nor Mis cartas should be the one that waits for it.
    static func warmUp() {
        Task.detached(priority: .userInitiated) {
            let store = container
            try? await Task.sleep(for: .seconds(1))
            _ = CustomCard.texts(for: .neverHave, mode: .normal, in: ModelContext(store))
        }
    }
}
