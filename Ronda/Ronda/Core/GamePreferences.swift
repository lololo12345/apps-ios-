import Foundation

/// Ajustes → Castigos: how hard every penalty in the app hits. Applied in one place (the lexicon shows the scaled
/// number, the session records the scaled number), so what a card says is always what lands on the scoreboard.
enum PenaltyLevel: String, CaseIterable, Identifiable, Codable, Sendable {
    case soft
    case normal
    case strong

    var id: String { rawValue }

    var title: String {
        switch self {
        case .soft: "Suave"
        case .normal: "Normal"
        case .strong: "A tope"
        }
    }

    var detail: String {
        switch self {
        case .soft: "La mitad de sorbos en todos los juegos."
        case .normal: "Los sorbos de siempre."
        case .strong: "El doble de sorbos en todos los juegos."
        }
    }

    /// 1 → 1 / 1 / 2, 2 → 1 / 2 / 4, 3 → 2 / 3 / 6. Never below one: a penalty is always something.
    func apply(_ count: Int) -> Int {
        guard count > 0 else { return count }
        switch self {
        case .soft: return max(1, (count + 1) / 2)
        case .normal: return count
        case .strong: return count * 2
        }
    }

    private static let pattern: NSRegularExpression? = {
        let verbs = [
            "bebe", "beben", "bebéis", "bebed", "bebes", "bebas", "beba", "bebo", "beber", "bebería",
            "suma", "suman", "sumáis", "sumad", "sumas", "sumes", "sume", "sumo", "sumar",
            "reparte", "repartes", "reparten", "repartid", "repartís", "repartir", "repartirá", "reparto",
        ].joined(separator: "|")
        // Shots are never multiplied: only sips, points and «tragos».
        let units = "(?:sorbos?|puntos?|tragos?)"
        return try? NSRegularExpression(
            pattern: "\\b(?:\(verbs)) (\\d+)( \(units)\\b)?|\\b(\\d+)( \(units)\\b)",
            options: [.caseInsensitive]
        )
    }()

    /// Rewrites the amounts written in a card («bebe 2», «3 sorbos», «reparte 4») for this level, keeping the
    /// noun in agreement («1 sorbo» → «2 sorbos»). Numbers that are not penalties («60 segundos») stay as they are.
    func scaleAmounts(in text: String) -> String {
        // Only texts with a digit can hold an amount: the rest skip the regular expression.
        guard self != .normal, text.utf8.contains(where: { $0 >= 48 && $0 <= 57 }), let regex = Self.pattern else { return text }
        let source = text as NSString
        var result = text
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: source.length))
        // From the end, so earlier ranges stay valid while replacing.
        for match in matches.reversed() {
            let numberGroup = match.range(at: 1).location != NSNotFound ? 1 : 3
            let unitGroup = numberGroup + 1
            let numberRange = match.range(at: numberGroup)
            guard let number = Int(source.substring(with: numberRange)) else { continue }
            let scaled = apply(number)
            var replacement = String(scaled)
            var replaceRange = numberRange
            let unitRange = match.range(at: unitGroup)
            if unitRange.location != NSNotFound {
                let unit = source.substring(with: unitRange)
                let singular = unit.hasSuffix("s") ? String(unit.dropLast()) : unit
                replacement += scaled == 1 ? singular : singular + "s"
                replaceRange = NSRange(location: numberRange.location, length: unitRange.location + unitRange.length - numberRange.location)
            }
            guard let swiftRange = Range(replaceRange, in: result) else { continue }
            result.replaceSubrange(swiftRange, with: replacement)
        }
        return result
    }
}

/// Ajustes → Tiempo de las rondas (Mímica and En la frente).
enum RoundLength: Int, CaseIterable, Identifiable, Codable, Sendable {
    case short = 30
    case normal = 60
    case long = 90

    var id: Int { rawValue }
    var seconds: Double { Double(rawValue) }
    var title: String { "\(rawValue) s" }
}

/// Ajustes → Mecha de la Bomba.
enum FuseLength: String, CaseIterable, Identifiable, Codable, Sendable {
    case short
    case normal
    case long

    var id: String { rawValue }

    var title: String {
        switch self {
        case .short: "Corta"
        case .normal: "Normal"
        case .long: "Larga"
        }
    }

    /// Seconds the fuse can burn: the bomb goes off at a random moment inside the range.
    var range: ClosedRange<Double> {
        switch self {
        case .short: 8...20
        case .normal: BombFuse.durationRange
        case .long: 30...60
        }
    }
}

/// Ajustes → Pantalla → Animaciones: how fast every transition runs, or none at all.
enum MotionSpeed: String, CaseIterable, Identifiable, Codable, Sendable {
    case normal
    case fast
    case off

    var id: String { rawValue }

    var title: String {
        switch self {
        case .normal: "Normales"
        case .fast: "Rápidas"
        case .off: "Sin"
        }
    }

    /// How many times faster than normal the animations run with «Rápidas».
    static let fastFactor = 1.6
}

/// Ajustes → Icono de la app: the main icon and the alternates bundled with the app. iOS only lets an app switch to
/// icons it carries inside (listed in the build setting ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES): never to an
/// image picked on the phone.
enum AppIconChoice: String, CaseIterable, Identifiable, Sendable {
    /// The toasting cocktail glasses (main icon).
    case cocktails
    case roulette
    case cupAndDice
    case shots
    case bottle
    case king
    case cards
    case beer
    case bottleCap
    case dice
    case disco
    case beerPong
    /// The first icon: two neon tumblers clinking.
    case classic

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cocktails: "Copas"
        case .roulette: "Ruleta"
        case .cupAndDice: "Vaso y dados"
        case .shots: "Chupitos"
        case .bottle: "Botella"
        case .king: "El rey"
        case .cards: "Cartas"
        case .beer: "Jarra"
        case .bottleCap: "Chapa"
        case .dice: "Dado"
        case .disco: "Disco"
        case .beerPong: "Beer pong"
        case .classic: "Clásico"
        }
    }

    /// The asset names after «AppIcon» (the icon set) and «Icono» (its preview).
    private var assetName: String {
        switch self {
        case .cocktails: "Copas"
        case .roulette: "Ruleta"
        case .cupAndDice: "VasoDados"
        case .shots: "Chupitos"
        case .bottle: "Botella"
        case .king: "Rey"
        case .cards: "Cartas"
        case .beer: "Jarra"
        case .bottleCap: "Chapa"
        case .dice: "Dado"
        case .disco: "Disco"
        case .beerPong: "BeerPong"
        case .classic: "Clasico"
        }
    }

    /// Name of the alternate icon set in the asset catalog; nil for the main icon.
    var iconName: String? {
        self == .cocktails ? nil : "AppIcon" + assetName
    }

    /// Small copy of the icon shown in Ajustes (an app icon set cannot be loaded as an image).
    var preview: String {
        "Icono" + assetName
    }

    init(iconName: String?) {
        self = Self.allCases.first { $0.iconName == iconName } ?? .cocktails
    }
}
