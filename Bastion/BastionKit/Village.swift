import Foundation

/// How a person looks: the hero (chosen at the start) and every villager.
struct Appearance: Codable, Equatable, Hashable, Sendable {
    /// 0 man, 1 woman.
    var body = 0
    var skin = 1
    var hair = 0
    var hairColor = 0
    var outfit = 0

    static let skins = 5
    static let hairStyles = 3
    static let hairColors = 5
    static let outfits = 6

    static func random(_ rng: inout SplitMix) -> Appearance {
        Appearance(body: Int(rng.next() % 2), skin: Int(rng.next() % UInt64(skins)), hair: Int(rng.next() % UInt64(hairStyles)),
                   hairColor: Int(rng.next() % UInt64(hairColors)), outfit: Int(rng.next() % UInt64(outfits)))
    }
}

/// What a villager does all day.
enum Job: String, Codable, CaseIterable, Sendable, Identifiable {
    case woodcutter, forager, quarrier, fisher

    var id: String { rawValue }

    var name: String {
        switch self {
        case .woodcutter: "Leñador"
        case .forager: "Recolector"
        case .quarrier: "Cantero"
        case .fisher: "Pescador"
        }
    }

    var item: Item {
        switch self {
        case .woodcutter: .wood
        case .forager: .berries
        case .quarrier: .stone
        case .fisher: .fish
        }
    }
}

struct Villager: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    let name: String
    var job: Job
    let look: Appearance

    static let names = ["Lucía", "Mateo", "Elena", "Hugo", "Carmen", "Pablo", "Inés", "Diego", "Alba", "Marco", "Nora", "Bruno"]
    /// Body type that matches each name above.
    static let bodies = [1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0]
}
