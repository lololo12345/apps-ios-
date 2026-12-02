import Foundation

/// Everything that can sit on the hunter's back or on a counter.
enum Good: String, CaseIterable, Codable, Sendable, Identifiable {
    // Raw, from hunting and fishing.
    case meat, hide, fish
    // Made in the town's businesses.
    case steak, burger, coat, fishPlate

    var id: String { rawValue }

    var name: String {
        switch self {
        case .meat: "Carne"
        case .hide: "Piel"
        case .fish: "Pescado"
        case .steak: "Filete"
        case .burger: "Hamburguesa"
        case .coat: "Abrigo"
        case .fishPlate: "Pescaíto frito"
        }
    }

    var plural: String {
        switch self {
        case .meat: "piezas de carne"
        case .hide: "pieles"
        case .fish: "pescados"
        case .steak: "filetes"
        case .burger: "hamburguesas"
        case .coat: "abrigos"
        case .fishPlate: "raciones de pescaíto"
        }
    }

    var emoji: String {
        switch self {
        case .meat: "🍖"
        case .hide: "🐾"
        case .fish: "🐟"
        case .steak: "🥩"
        case .burger: "🍔"
        case .coat: "🧥"
        case .fishPlate: "🍤"
        }
    }

    var isRaw: Bool { self == .meat || self == .hide || self == .fish }

    /// What the truck pays for one raw piece.
    var truckPrice: Int {
        switch self {
        case .meat: 7
        case .hide: 12
        case .fish: 8
        default: 0
        }
    }
}

/// The businesses of the town. Each turns one raw good into a product that customers queue for.
enum StationKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case butcher, grill, tannery, beachBar

    var id: String { rawValue }

    var name: String {
        switch self {
        case .butcher: "Carnicería"
        case .grill: "Asador"
        case .tannery: "Peletería"
        case .beachBar: "Chiringuito"
        }
    }

    var symbol: String {
        switch self {
        case .butcher: "fork.knife"
        case .grill: "flame.fill"
        case .tannery: "tshirt.fill"
        case .beachBar: "fish.fill"
        }
    }

    var input: Good {
        switch self {
        case .butcher, .grill: .meat
        case .tannery: .hide
        case .beachBar: .fish
        }
    }

    var output: Good {
        switch self {
        case .butcher: .steak
        case .grill: .burger
        case .tannery: .coat
        case .beachBar: .fishPlate
        }
    }

    /// Price to open the business (the butcher's is open from the start).
    var openCost: Int {
        switch self {
        case .butcher: 0
        case .grill: 150
        case .tannery: 450
        case .beachBar: 1_200
        }
    }

    /// Base price of one product.
    var basePrice: Int {
        switch self {
        case .butcher: 6
        case .grill: 9
        case .tannery: 16
        case .beachBar: 11
        }
    }

    /// Seconds the cook needs for one product at speed level 0.
    var baseProcessTime: Double {
        switch self {
        case .butcher: 1.6
        case .grill: 2.2
        case .tannery: 3.2
        case .beachBar: 2.0
        }
    }

    /// Where the business stands in the town (the counter's centre).
    var spot: MapPoint {
        switch self {
        case .butcher: MapPoint(-7.2, 6)
        case .grill: MapPoint(-2.4, 6)
        case .tannery: MapPoint(2.4, 6)
        case .beachBar: MapPoint(7.2, 6)
        }
    }

    /// Where the hunter stands to unload, serve and pick up the money: behind the counter, on the field side.
    var workSpot: MapPoint { MapPoint(spot.x, spot.y + 1.5) }

    /// First place of the customers' queue, in front of the counter (towards the street).
    var queueSpot: MapPoint { MapPoint(spot.x, spot.y - 1.35) }

    var tagline: String {
        switch self {
        case .butcher: "Convierte la carne en filetes"
        case .grill: "Hamburguesas a la brasa"
        case .tannery: "Pieles convertidas en abrigos"
        case .beachBar: "Pescaíto frito junto al río"
        }
    }
}
