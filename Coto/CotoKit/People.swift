import Foundation

/// How a person looks: the hunter (chosen at the start), helpers and customers.
struct HeroLook: Codable, Equatable, Hashable, Sendable {
    /// 0 man, 1 woman.
    var body = 0
    var skin = 1
    var hair = 0
    var hairColor = 0
    var outfit = 0
    /// 0 none, 1 cap, 2 wide-brim hat, 3 woolly hat.
    var hat = 1
    /// 0 none, 1 stubble, 2 full beard (men only).
    var beard = 0

    static let skins = 5
    static let hairStyles = 3
    static let hairColors = 5
    static let outfits = 6
    static let hats = 4
    static let beards = 3

    static func random(_ rng: inout SplitMix, hat: Bool = false) -> HeroLook {
        let body = rng.int(2)
        return HeroLook(body: body, skin: rng.int(skins), hair: rng.int(hairStyles), hairColor: rng.int(hairColors),
                        outfit: rng.int(outfits), hat: hat ? 1 + rng.int(hats - 1) : (rng.unit() < 0.3 ? 1 + rng.int(hats - 1) : 0),
                        beard: body == 0 ? rng.int(beards) : 0)
    }

    static let outfitNames = ["Bosque", "Caza", "Camuflaje", "Arena", "Ciruela", "Pizarra"]
    static let hatNames = ["Sin sombrero", "Gorra", "Sombrero", "Gorro de lana"]
    static let beardNames = ["Afeitado", "Barba corta", "Barba"]
}

/// A hunter for hire: hunts on their own in a zone and takes the catch to the businesses.
struct Helper: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    let name: String
    var zone: Zone
    let look: HeroLook

    static let names = ["Lucía", "Mateo", "Elena", "Hugo", "Carmen", "Pablo", "Inés", "Diego", "Alba", "Marco"]
    /// Body type that matches each name above.
    static let bodies = [1, 0, 1, 0, 1, 0, 1, 0, 1, 0]
}
