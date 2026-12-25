import SwiftUI
import Testing
import UIKit
@testable import Ronda

/// What the screens are made of: the night painted behind them, and the order in which they come the first time.
@MainActor
@Suite("Pantallas")
struct ScreenTests {
    init() { LastWords.listen() }

    private static let screen = CGSize(width: 402, height: 874)

    /// The same night drawn by SwiftUI at full size: what the little picture has to look like once it is stretched.
    private struct FullSizeNight: View {
        let near: Color
        let far: Color
        let dark: Bool

        var body: some View {
            ZStack {
                LinearGradient(colors: [Neon.canvas, dark ? Neon.night : Neon.dawnDeep], startPoint: .top, endPoint: .bottom)
                glow(near, dark ? 0.42 : 0.32, UnitPoint(x: 0.1, y: 0.05), 0.62)
                glow(far, dark ? 0.32 : 0.26, UnitPoint(x: 0.95, y: 0.95), 0.58)
                glow(Neon.magenta, dark ? 0.15 : 0.12, UnitPoint(x: 0.95, y: 0.35), 0.45)
            }
            .frame(width: ScreenTests.screen.width, height: ScreenTests.screen.height)
            .environment(\.colorScheme, dark ? .dark : .light)
        }

        private func glow(_ color: Color, _ opacity: Double, _ center: UnitPoint, _ reach: CGFloat) -> some View {
            RadialGradient(colors: [color.opacity(opacity), color.opacity(opacity * 0.35), .clear], center: center,
                           startRadius: 0, endRadius: ScreenTests.screen.height * reach)
        }
    }

    /// The picture as it looks on the screen, in plain 8-bit pixels.
    private func pixels(_ picture: CGImage) throws -> [UInt8] {
        try pixels([(picture, Self.screen.height)])
    }

    /// Pictures laid one over another from the top of the screen, each as tall as it says, on a black sheet or a white one.
    private func pixels(_ layers: [(picture: CGImage, height: CGFloat)], onWhite: Bool = false) throws -> [UInt8] {
        let width = Int(Self.screen.width), height = Int(Self.screen.height)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                             space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.interpolationQuality = .low
        // The memory belongs to the context: it has to live until it has been copied.
        return try withExtendedLifetime(context) {
            let memory = try #require(context.data)
            if onWhite { memset(memory, 255, width * height * 4) }
            for layer in layers {
                // Core Graphics counts from the bottom.
                context.draw(layer.picture, in: CGRect(x: 0, y: Self.screen.height - layer.height, width: Self.screen.width, height: layer.height))
            }
            return Array(UnsafeBufferPointer(start: memory.assumingMemoryBound(to: UInt8.self), count: width * height * 4))
        }
    }

    @Test(arguments: [true, false]) func theNightIsASmallPictureThatLooksLikeTheRealThing(dark: Bool) throws {
        let renderer = ImageRenderer(content: FullSizeNight(near: Neon.rose, far: Neon.cyan, dark: dark))
        renderer.scale = 1
        let real = try pixels(try #require(renderer.cgImage))
        let sky = NightSky(colors: [Neon.rose, Neon.cyan], dark: dark, dim: false, size: Self.screen)
        let picture = try #require(sky.picture)
        #expect(picture.width == 67 && picture.height == 146)
        // 16 bits per colour: stretched six times over, eight would show their steps.
        #expect(picture.bitsPerComponent == 16)
        let stretched = try pixels(picture)
        var worst = 0
        for y in stride(from: 12, to: 862, by: 17) {
            for x in stride(from: 12, to: 390, by: 13) {
                let pixel = (y * 402 + x) * 4
                for channel in 0..<3 { worst = max(worst, abs(Int(real[pixel + channel]) - Int(stretched[pixel + channel]))) }
            }
        }
        #expect(worst <= 3, "La diferencia más grande es de \(worst) niveles de 255")
    }

    @Test func aNightIsPaintedOnceAndLuzTenueGlowsLess() throws {
        let sky = NightSky(colors: [Neon.violet, Neon.cyan], dark: true, dim: false, size: Self.screen)
        let first = try #require(sky.picture)
        #expect(sky.picture === first)
        // Other nights in between, and it is still there.
        for color in [Neon.lime, Neon.amber, Neon.rose] {
            _ = NightSky(colors: [color], dark: true, dim: false, size: Self.screen).picture
        }
        #expect(sky.picture === first)
        let soft = try #require(NightSky(colors: [Neon.violet, Neon.cyan], dark: true, dim: true, size: Self.screen).picture)
        let bright = try pixels(first), dim = try pixels(soft)
        #expect(dim.reduce(0) { $0 + Int($1) } < bright.reduce(0) { $0 + Int($1) })
    }

    @Test(arguments: [true, false]) func theVeilHidesWhatIsBehindTheClockAndCannotBeSeenOtherwise(dark: Bool) throws {
        let colors = [Neon.crimson, Neon.magenta]
        let night = try #require(NightSky(colors: colors, dark: dark, dim: false, size: Self.screen).picture)
        // The tallest strip there is (the island), the one with a notch and the one of a phone with a home button.
        for clock: CGFloat in [62, 47, 20] {
            let sky = NightSky(colors: colors, dark: dark, dim: false, size: Self.screen, clock: clock)
            let veil = try #require(sky.picture)
            #expect(veil.width == 67 && veil.height == sky.paintedRows)
            let height = Self.screen.height * CGFloat(sky.paintedRows) / CGFloat(sky.rows)
            let bare = try pixels(night)
            let veiled = try pixels([(night, Self.screen.height), (veil, height)])
            let overWhite = try pixels([(veil, height)], onWhite: true)
            func worst(_ one: [UInt8], _ other: (Int) -> Int, rows: Range<Int>) -> Int {
                var worst = 0
                for y in rows {
                    for x in stride(from: 6, to: 396, by: 13) {
                        let pixel = (y * 402 + x) * 4
                        for channel in 0..<3 { worst = max(worst, abs(Int(one[pixel + channel]) - other(pixel + channel))) }
                    }
                }
                return worst
            }
            // Over the night itself nothing changes; over anything else, the clock has only the night behind it.
            #expect(worst(veiled, { Int(bare[$0]) }, rows: 0..<140) <= 2)
            #expect(worst(overWhite, { Int(bare[$0]) }, rows: 0..<Int(clock * 0.6 - NightSky.pointsPerPixel)) <= 2)
            // And a little further down there is nothing in front of the list.
            #expect(worst(overWhite, { _ in 255 }, rows: Int(clock + NightSky.veilFade + 3)..<140) == 0)
        }
    }

    /// The edges of the app: how big they are, how round (`nil`: a capsule) and which way their colours go.
    enum Edge: String, CaseIterable, Sendable {
        case card, tile, section, lens, seat, row

        var size: CGSize {
            switch self {
            case .card: CGSize(width: 370, height: 392)
            case .tile: CGSize(width: 179, height: 182)
            case .section: CGSize(width: 370, height: 126)
            case .lens: CGSize(width: 178, height: 45)
            case .seat: CGSize(width: 258, height: 48)
            case .row: CGSize(width: 370, height: 60)
            }
        }

        var radius: CGFloat? {
            switch self {
            case .card: 26
            case .tile: 22
            case .section: 24
            case .row: 18
            case .lens, .seat: nil
            }
        }

        var way: (from: UnitPoint, to: UnitPoint) {
            switch self {
            case .card, .tile, .section: (.topLeading, .bottomTrailing)
            case .lens: (.top, .bottom)
            case .seat, .row: (.leading, .trailing)
            }
        }
    }

    /// The little picture of an edge, stretched, against the stroke that SwiftUI draws at full size.
    @Test(arguments: Edge.allCases) func aStretchedEdgeLooksLikeTheStrokeItReplaces(edge: Edge) throws {
        let colors = [Neon.lime.opacity(0.9), Color.white.opacity(0.22), Neon.violet.opacity(0.8)]
        func pixels(_ view: some View) throws -> [UInt8] { try self.pixels(view, size: edge.size) }
        let paint = LinearGradient(colors: colors, startPoint: edge.way.from, endPoint: edge.way.to)
        let stroke = try edge.radius.map { try pixels(RoundedRectangle(cornerRadius: $0, style: .continuous).strokeBorder(paint, lineWidth: 1.2)) }
            ?? pixels(Capsule().strokeBorder(paint, lineWidth: 1.2))
        let rim = try pixels(Rim(colors, in: edge.radius.map { .rounded($0) } ?? .capsule, lineWidth: 1.2, from: edge.way.from, to: edge.way.to))
        let (covered, average, worst) = Self.difference(stroke, rim)
        print("✔ Borde \(edge.rawValue): \(covered) píxeles, diferencia media \(average), la mayor \(worst)")
        #expect(covered > 6 * Int(edge.size.width + edge.size.height))
        #expect(average < 8, "De media se aparta \(average) niveles de 255")
    }

    /// A view drawn on nothing, three pixels for each point.
    private func pixels(_ view: some View, size: CGSize) throws -> [UInt8] {
        let width = Int(size.width) * 3, height = Int(size.height) * 3
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height).environment(\.displayScale, 3))
        renderer.scale = 3
        return try pixels(of: #require(renderer.cgImage), width: width, height: height)
    }

    private func pixels(of picture: CGImage, width: Int, height: Int) throws -> [UInt8] {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                             space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        return try withExtendedLifetime(context) {
            let memory = try #require(context.data)
            context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
            return Array(UnsafeBufferPointer(start: memory.assumingMemoryBound(to: UInt8.self), count: width * height * 4))
        }
    }

    /// How many pixels are painted in one picture or the other, and how far apart they are, from 0 to 255: on average and at worst.
    private static func difference(_ one: [UInt8], _ other: [UInt8]) -> (covered: Int, average: Double, worst: Int) {
        var covered = 0, total = 0, worst = 0
        for pixel in stride(from: 0, to: one.count, by: 4) where one[pixel + 3] > 0 || other[pixel + 3] > 0 {
            covered += 1
            for channel in 0..<4 {
                let difference = abs(Int(one[pixel + channel]) - Int(other[pixel + channel]))
                total += difference
                worst = max(worst, difference)
            }
        }
        return (covered, Double(total) / Double(max(1, covered * 4)), worst)
    }

    /// Of a symbol painted in white on a grey sheet: how much white there is, in whole pixels, where its middle is, and how sharp it is
    /// (the more, the steeper its edges).
    private static func look(_ picture: [UInt8], side: Int) -> (ink: Double, x: Double, y: Double, edge: Double) {
        var ink = 0.0, x = 0.0, y = 0.0, edge = 0.0
        func white(_ column: Int, _ row: Int) -> Double { max(0, Double(picture[(row * side + column) * 4]) - 128) / 127 }
        for row in 1..<side {
            for column in 1..<side {
                let here = white(column, row)
                ink += here
                x += here * Double(column)
                y += here * Double(row)
                edge += pow(here - white(column - 1, row), 2) + pow(here - white(column, row - 1), 2)
            }
        }
        return (ink, x / max(1, ink), y / max(1, ink), edge / max(1, ink))
    }

    private struct Twins: Identifiable {
        let id: String
        let own: AnyView
        let living: AnyView
    }

    /// The icons that the system moves by itself against the ones SwiftUI draws, side by side on a real screen: the same symbol, as big and in
    /// the same place. Those of the tiles of the home, in white and with their shadow, and those that go with the words of a headline, in the
    /// bar of a game and on the big buttons.
    @Test func anIconTheSystemMovesLooksLikeAnyOther() async throws {
        let side: CGFloat = 46, letters = side * 0.44, columns = 4
        var twins = GameKind.allCases.map { kind in
            let symbol = Image(systemName: kind.symbol).font(.system(size: letters, weight: .bold))
            return Twins(id: "\(kind.symbol) en su ficha",
                         own: AnyView(symbol.foregroundStyle(Color.white).background { symbol.foregroundStyle(Color.black.opacity(0.2)).offset(y: 1) }),
                         living: AnyView(LivingSymbol(symbol: kind.symbol, size: letters, weight: .bold, ink: .white, shadow: true,
                                                      gesture: kind.iconMotion, plays: 0)))
        }
        twins += (GameKind.allCases.map(\.symbol) + [
            "arrow.clockwise", "arrow.counterclockwise", "arrow.down", "arrow.right", "arrow.up", "arrow.uturn.left", "arrow.uturn.right",
            "bolt.fill", "checklist", "checkmark", "checkmark.seal.fill", "exclamationmark.bubble.fill", "eye.fill", "eye.slash.fill", "flame.fill",
            "hand.draw.fill", "hand.point.up.fill", "hand.point.up.left.fill", "hand.raised.fill", "lock.open.fill", "megaphone.fill",
            "paperplane.fill", "party.popper.fill", "pencil", "pencil.line", "play.fill", "plus", "scope", "shuffle", "sparkles"
        ]).enumerated().map { place, symbol in
            Twins(id: "\(symbol) \(place)", own: AnyView(Image(systemName: symbol).foregroundStyle(Color.white)),
                  living: AnyView(LivingIcon(symbol: symbol, ink: .white, gesture: .fitting(symbol), plays: 0)))
        }
        // The flames that go with other words: the little picker of Mis cartas, a streak, the warning of Hot.
        let words: [(name: String, font: Font, size: CGFloat, weight: UIImage.SymbolWeight, style: Font.TextStyle)] = [
            ("selector pequeño", .subheadline.weight(.semibold), 15, .semibold, .subheadline), ("racha", .subheadline.weight(.bold), 15, .bold, .subheadline),
            ("aviso", .title3.weight(.bold), 20, .bold, .title3)
        ]
        twins += words.map { word in
            Twins(id: "llama de \(word.name)", own: AnyView(Image(systemName: "flame.fill").font(word.font).foregroundStyle(Color.white)),
                  living: AnyView(LivingIcon(symbol: "flame.fill", ink: .white, size: word.size, weight: word.weight, growsWith: word.style,
                                             gesture: .flicker, plays: 0).font(word.font)))
        }
        twins += ["flame", "flame.fill"].map { symbol in
            Twins(id: "\(symbol) en su fila", own: AnyView(Image(systemName: symbol).font(.system(size: 14, weight: .bold)).foregroundStyle(Color.white)),
                  living: AnyView(LivingSymbol(symbol: symbol, size: 14, weight: .bold, ink: .white, gesture: .flicker, plays: 0)))
        }
        let rows = stride(from: 0, to: twins.count, by: columns).map { Array(twins[$0..<min($0 + columns, twins.count)]) }
        let sheet = VStack(alignment: .leading, spacing: 0) {
            ForEach(rows, id: \.first?.id) { row in
                HStack(spacing: 0) {
                    ForEach(row) { twin in
                        twin.own.frame(width: side, height: side)
                        twin.living.frame(width: side, height: side)
                    }
                }
            }
        }

        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: side * 2 * CGFloat(columns), height: side * CGFloat(rows.count))
        window.rootViewController = UIHostingController(rootView: sheet.font(.headline).dynamicTypeSize(.large)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background { Color(red: 0.5, green: 0.5, blue: 0.5) }.ignoresSafeArea())
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(400))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.preferredRange = .standard
        let picture = try #require(UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }.cgImage)

        let pixels = Int(side) * 3
        for (index, twin) in twins.enumerated() {
            func look(at place: Int) throws -> (ink: Double, x: Double, y: Double, edge: Double) {
                let cell = CGRect(x: place * pixels, y: index / columns * pixels, width: pixels, height: pixels)
                return try Self.look(self.pixels(of: #require(picture.cropping(to: cell)), width: pixels, height: pixels), side: pixels)
            }
            let own = try look(at: index % columns * 2), living = try look(at: index % columns * 2 + 1)
            let x = living.x - own.x, y = living.y - own.y
            print(String(format: "✔ Icono %@: %.0f y %.0f píxeles, a %.2f, %.2f; nitidez %.0f %%", twin.id as NSString, own.ink, living.ink, x, y,
                         100 * living.edge / max(0.001, own.edge)))
            #expect(own.ink > 200 && abs(living.ink - own.ink) < 0.08 * own.ink, "\(twin.id) pinta \(Int(living.ink)) píxeles, y SwiftUI \(Int(own.ink))")
            #expect(abs(x) < 1.5 && abs(y) < 1.5, "\(twin.id) está a \(x), \(y) píxeles de su sitio")
        }
    }

    /// In a group, those behind jump after the one in front: each of the two pictures has only its own people, and both of them the ink
    /// that was asked for. Together they are the whole group.
    @Test func aGroupIsPaintedInTwoParts() throws {
        let group = SymbolSketch(symbol: "person.3.fill", size: 20, ink: Color.Resolved(red: 1, green: 0, blue: 0), scale: 3)
        var amount: [IconPart: Double] = [:]
        for part in [IconPart.whole, .front, .behind] {
            var drawing: SymbolSketch.Drawing?
            let time = ContinuousClock().measure { drawing = group.only(part).drawing }
            let painted = try #require(drawing), picture = painted.picture
            let pixels = try pixels(of: picture, width: picture.width, height: picture.height)
            func total(_ channel: Int) -> Double {
                var sum = 0
                for pixel in stride(from: channel, to: pixels.count, by: 4) { sum += Int(pixels[pixel]) }
                return Double(sum) / 255
            }
            let ink = total(3), red = total(0), green = total(1)
            amount[part] = ink
            print("✔ Grupo, \(part): \(Int(ink)) píxeles de tinta en \(picture.width) × \(picture.height), \(Int(red)) rojos y \(Int(green)) verdes, pintados en \(time)")
            #expect(red > 0.95 * ink && green < 0.05 * ink, "\(part) no lleva su tinta")
            #expect(painted.figure == group.room.figure)
        }
        let whole = try #require(amount[.whole]), front = try #require(amount[.front]), behind = try #require(amount[.behind])
        #expect(front > 0.15 * whole && behind > 0.3 * whole && abs(front + behind - whole) < 0.05 * whole, "\(front) y \(behind) de \(whole)")
    }

    /// Written down for the system, a gesture goes through the same poses that SwiftUI would give it, and starts and ends at rest.
    @Test(arguments: IconGesture.allCases) func aGestureIsWrittenDownWhole(gesture: IconGesture) throws {
        let size = CGSize(width: 27, height: 22)
        let script = gesture.script(of: size)
        let poses = try #require(script.values as? [NSValue]).map(\.caTransform3DValue)
        #expect(script.duration == gesture.duration && poses.count > 60)
        #expect(poses.first.map(CATransform3DIsIdentity) == true && poses.last.map(CATransform3DIsIdentity) == true)
        for (step, pose) in poses.enumerated() {
            let drawn = gesture.transform(at: Double(step) / Double(poses.count - 1), of: size)
            // The same corner in the same place, measured from the middle.
            let corner = CGPoint.zero.applying(drawn)
            let layered = CGPoint(x: -size.width / 2, y: -size.height / 2).applying(CATransform3DGetAffineTransform(pose))
            #expect(hypot(layered.x + size.width / 2 - corner.x, layered.y + size.height / 2 - corner.y) < 0.001, "\(gesture) en el paso \(step)")
        }
        // Those behind in a group start later, and are back in time too.
        let late = try #require(IconGesture.crowd.script(of: size, lag: IconGesture.followersLag).values as? [NSValue]).map(\.caTransform3DValue)
        #expect(late.first.map(CATransform3DIsIdentity) == true && late.last.map(CATransform3DIsIdentity) == true)
    }

    /// It plays when it is told to once more, not for having been put there, and never with the movement reduced.
    @Test func anIconOfTheHomePlaysOnceForEachCue() {
        let icon = LivingSymbolView(frame: .zero)
        icon.wear(SymbolSketch(symbol: "eye.fill", size: 20, scale: 3), inTwo: false)
        icon.count(4, gesture: .blink)
        #expect(!icon.isMoving)
        icon.count(5, gesture: nil)
        #expect(!icon.isMoving)
        icon.count(5, gesture: .blink)
        #expect(!icon.isMoving)
        icon.count(6, gesture: .blink)
        #expect(icon.isMoving)
    }

    /// The plate under an icon, painted once, against the four gradients it is made of, one over another.
    @Test(arguments: [false, true]) func aPlatePaintedOnceLooksLikeItsLightsOneOverAnother(dim: Bool) throws {
        let colors = [Neon.lime, Neon.violet]
        let size: CGFloat = 46
        let paint = LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
        func shine(_ strength: Double) -> LinearGradient {
            LinearGradient(colors: [.white.opacity(strength), .clear], startPoint: .top, endPoint: .center)
        }
        let badge = ZStack {
            Circle()
                .fill(RadialGradient(colors: [colors[0].opacity(dim ? 0.18 : 0.5), .clear], center: .center, startRadius: size * 0.35, endRadius: size * 0.8))
                .frame(width: size * 1.6, height: size * 1.6)
                .offset(y: size * 0.08)
            Circle().fill(paint).frame(width: size, height: size)
            Circle().fill(shine(0.45)).padding(size * 0.06).frame(width: size, height: size)
            Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1).frame(width: size, height: size)
        }
        let canvas = CGSize(width: 90, height: 90)
        let round = try Self.difference(pixels(badge, size: canvas), pixels(IconPlate(.badge, side: size, colors: colors).environment(\.dimLights, dim), size: canvas))
        print("✔ Insignia: \(round.covered) píxeles, diferencia media \(round.average), la mayor \(round.worst)")
        #expect(round.covered > 138 * 138)
        #expect(round.average < 3, "De media se aparta \(round.average) niveles de 255")

        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let tile = shape.fill(paint).overlay { shape.fill(shine(0.35)) }.overlay { shape.strokeBorder(.white.opacity(0.3), lineWidth: 0.8) }
            .frame(width: 30, height: 30)
        let small = CGSize(width: 40, height: 40)
        let square = try Self.difference(pixels(tile, size: small), pixels(IconPlate(.tile, side: 30, colors: colors).environment(\.dimLights, dim), size: small))
        print("✔ Ficha de Ajustes: \(square.covered) píxeles, diferencia media \(square.average), la mayor \(square.worst)")
        #expect(square.covered > 80 * 90)
        #expect(square.average < 3, "De media se aparta \(square.average) niveles de 255")
    }

    /// The colours of what is painted by hand, against the ones SwiftUI blends: with nothing over them, and as they fade away.
    @Test func paintedColoursAreBlendedTheWayTheSystemDoes() throws {
        let size = CGSize(width: 96, height: 8)
        for colors in [[Neon.cyan, Neon.violet], [Neon.lime, Neon.magenta], [Neon.lime.opacity(0.9), .white.opacity(0.22), Neon.violet.opacity(0.8)], [Neon.amber, .clear]] {
            let system = try pixels(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing), size: size)
            let picture = try #require(Easel.paint(width: 288, height: 24, scale: 3) { easel in
                easel.fill(Path(CGRect(origin: .zero, size: size)), colors, to: CGPoint(x: size.width, y: 0))
            })
            let painted = try pixels(Image(decorative: picture, scale: 3), size: size)
            let away = Self.difference(system, painted)
            print("✔ Mezcla de \(colors.count): diferencia media \(away.average), la mayor \(away.worst)")
            #expect(away.average < 2 && away.worst < 12, "De media se aparta \(away.average) niveles de 255; donde más, \(away.worst)")
        }
    }

    /// Turning a card over: while it faces away it is off the screen, and none of its turns is one that cannot be undone, which
    /// SwiftUI draws flat and whole, as if the card had not turned at all.
    @Test(arguments: [130.0, 160.0]) func aCardThatFacesAwayIsNotThere(width: Double) {
        let card = CGSize(width: width, height: width * 1.45)
        for angle in stride(from: -180.0, through: 180.0, by: 0.25) {
            let turned = FlipEffect(angle: angle).effectValue(size: card)
            var back = turned
            let canBeUndone = back.invert()
            #expect(canBeUndone, "\(angle)°")
            #expect((turned.m31 > 10_000) == (abs(angle) >= FlipEffect.edge), "\(angle)°")
        }
        #expect(FlipEffect(angle: 0).effectValue(size: card) == ProjectionTransform())
    }

    /// Whatever comes in or grows does it around its own centre, and once in its place it is drawn as if nothing had moved it.
    @Test func whatComesInGrowsAroundItsCentreAndEndsInItsPlace() {
        let size = CGSize(width: 300, height: 80)
        #expect(PoseEffect().effectValue(size: size) == ProjectionTransform())
        #expect(PoseEffect(x: 12, y: -7).effectValue(size: size) == ProjectionTransform(CGAffineTransform(translationX: 12, y: -7)))
        let centre = CGPoint(x: 150, y: 40).applying(PoseEffect(x: 480, y: 14, scale: 0.92).effectValue(size: size))
        #expect(abs(centre.x - 630) < 0.001 && abs(centre.y - 54) < 0.001)
        var half = PoseEffect()
        half.animatableData = PoseEffect(x: 10, y: 20, stretch: CGSize(width: 2, height: 3)).animatableData
        #expect(half.x == 10 && half.y == 20 && half.stretch == CGSize(width: 2, height: 3))
    }

    /// The places of the options come from the width of the track, not from measuring them: they fill it from end to end, all alike, and
    /// the finger chooses the one it is on, or the last one on its side when it goes past the end.
    @Test(arguments: [1, 2, 3, 5]) func theOptionsOfAPickerFillItsTrack(count: Int) {
        let row = LensRow(size: CGSize(width: 337, height: 40), count: count, spacing: 4)
        let places = (0..<count).map(row.option)
        #expect(abs(places[0].minX) < 0.01 && abs(places[count - 1].maxX - 337) < 0.01)
        for (index, place) in places.enumerated() {
            #expect(abs(place.width - places[0].width) < 0.01 && place.height == 40)
            if index > 0 { #expect(abs(place.minX - places[index - 1].maxX - 4) < 0.01) }
            for x in [place.minX + 0.5, place.midX, place.maxX - 0.5] { #expect(row.nearest(to: x) == index) }
        }
        #expect(row.nearest(to: -80) == 0 && row.nearest(to: 900) == count - 1)
        // Asked before anyone knows how wide it is.
        #expect(LensRow(size: .zero, count: count, spacing: 4).nearest(to: 30) == 0)
    }

    /// The beat of a countdown starts and ends at the size of the number, and never jumps.
    @Test func aBeatStartsAndEndsWhereTheNumberIs() {
        #expect(BeatEffect.scale(at: 0) == 1 && BeatEffect.scale(at: 3) == 1)
        let beat = stride(from: 0.0, to: 1.0, by: 0.005).map { BeatEffect.scale(at: 2 + $0) }
        #expect(abs((beat.max() ?? 0) - 1.22) < 0.001)
        #expect(abs((beat.min() ?? 0) - 0.96) < 0.001)
        #expect(zip(beat, beat.dropFirst()).allSatisfy { abs($0 - $1) < 0.02 })
        #expect(abs((beat.last ?? 0) - 1) < 0.001)
    }

    /// The colours of the welcome pages go along with the finger, and a scene starts only when its page comes to rest.
    @Test func theTutorialGoesFromOnePageToTheNextWithTheFinger() {
        let place = TutorialPlace()
        #expect(place.share(of: 0) == 1 && place.share(of: 1) == 0)
        // Magenta asks for white words, and cyan for dark ones.
        #expect(place.ink == 0)
        place.moved(to: 0.5)
        #expect(place.share(of: 0) == 1 && place.share(of: 1) == 0.5 && place.share(of: 2) == 0)
        #expect(abs(place.ink - 0.5) < 0.001)
        #expect(place.page == 1 && place.rest == 0)
        place.moved(to: 0.999)
        #expect(place.page == 1 && place.rest == 1 && place.ink == 1)
        // Pulled beyond either end, nothing goes further than the page there is.
        place.moved(to: -0.3)
        #expect(place.way == 0 && place.page == 0 && place.rest == 0)
        place.moved(to: 3.25)
        #expect(!place.isLast && place.end == 0.25)
        place.moved(to: 4.2)
        #expect(place.isLast && place.way == 4 && place.end == 1 && place.share(of: 4) == 1 && place.share(of: 5) == 0)
    }

    /// The ring of a countdown is told only once where it starts: it has to be the time that is really left.
    @Test func theRingStartsWhereTheClockIs() {
        let start = Date(timeIntervalSinceReferenceDate: 1000), end = start.addingTimeInterval(60)
        func share(_ seconds: Double, draining: Bool) -> Double {
            TimedRingView.share(at: start.addingTimeInterval(seconds), start: start, end: end, draining: draining)
        }
        #expect(share(0, draining: true) == 1 && share(15, draining: true) == 0.75 && share(60, draining: true) == 0)
        #expect(share(0, draining: false) == 0 && share(15, draining: false) == 0.25 && share(60, draining: false) == 1)
        // Before its time and after it.
        #expect(share(-5, draining: true) == 1 && share(90, draining: true) == 0 && share(90, draining: false) == 1)
        #expect(TimedRingView.share(at: start, start: start, end: start, draining: true) == 0)
    }

    /// The light round a card goes away by itself, and where nothing may move it stays on the card, still.
    @Test func theLightOfACardSetsOffAndGoesAwayByItself() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let rim = TurningLightView(lineWidth: 2)
        rim.wear([UIColor.systemPink.cgColor])
        rim.frame = CGRect(x: 0, y: 0, width: 300, height: 260)
        window.addSubview(rim)
        #expect(!rim.isMoving && rim.glow == 1)
        rim.turns = true
        // What moves it knows when to stop: underneath, it is already gone.
        #expect(rim.isMoving && rim.glow == 0)
        // The app goes away, and the system forgets it: it sets off again on the way back.
        rim.isAway = true
        rim.layer.sublayers?.forEach { $0.removeAllAnimations() }
        #expect(!rim.isMoving)
        rim.isAway = false
        #expect(rim.isMoving && rim.glow == 0)
        rim.turns = false
        #expect(!rim.isMoving && rim.glow == 1)
        // One that keeps still has nowhere to go back to.
        rim.isAway = true
        rim.isAway = false
        #expect(!rim.isMoving && rim.glow == 1)
        rim.removeFromSuperview()
    }

    @Test func theFirstEveningGoesThroughEveryPageOnceAndEndsAtHome() {
        let name = "ronda.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        let session = PartySession(defaults: defaults, uiTesting: false)
        #expect(session.pagesAhead == [.age, .tutorial, .players, .home])
        session.ageStatus = .adult
        #expect(session.pagesAhead == [.tutorial, .players, .home])
        session.tutorialSeen = true
        #expect(session.pagesAhead == [.players, .home])
        for player in ["Ana", "Leo"] { #expect(session.addPlayer(named: player)) }
        #expect(session.pagesAhead == [.players, .home])
        session.setupDone = true
        #expect(session.pagesAhead == [.home])
        // Somebody leaves and only one is left: back to who is playing.
        session.removePlayer(session.players[0])
        #expect(session.pagesAhead == [.players, .home])
    }

    /// «Fallo…» in one line, «¡Acierto!…» in two, nothing before the first card: what is around them must not move.
    @Test func theRoomOfTheLongestTextIsThereFromTheStart() {
        func height(_ text: String, leaving free: CGFloat = 800) -> CGFloat {
            let room = RoomFor {
                Text("¡Acierto! Caballo de Espadas. El bote sube a 10 sorbos.").font(.headline)
            } content: {
                Text(text).font(.headline).phrase(text)
            }
            return UIHostingController(rootView: room).sizeThatFits(in: CGSize(width: 320, height: free)).height
        }
        let empty = height("")
        #expect(empty > 30, "Two lines of headline")
        #expect(height("Fallo.") == empty)
        #expect(height("¡Acierto! Caballo de Bastos. El bote sube a 1 sorbo.") == empty)
        // With no room to spare, only as much as the words need.
        let line = height("Fallo.", leaving: 10)
        #expect(line > 15 && line < empty)
        #expect(height("¡Acierto! Caballo de Bastos. El bote sube a 1 sorbo.", leaving: 10) == empty)
    }

    /// The result of a round is as tall as its answers; when there are too many for the screen, it takes what there is and they scroll.
    @Test func theResultOfARoundNeverOutgrowsTheScreen() {
        func height(_ count: Int, leaving free: CGFloat) -> CGFloat {
            // More than half a row each.
            let answers = (0..<count).map { ForeheadAnswer(word: "Un gato con botas de agua \($0)", correct: true) }
            let result = ForeheadSummary(player: "Ana", answers: answers, seconds: 60, lexicon: Lexicon(soberMode: false), colors: [Neon.violet, Neon.cyan])
            return UIHostingController(rootView: result).sizeThatFits(in: CGSize(width: 370, height: free)).height
        }
        let few = height(4, leaving: 2000)
        #expect(few > 180 && few < 400)
        #expect(abs(height(4, leaving: 560) - few) < 1)
        #expect(height(6, leaving: 2000) > few + 20, "One more row")
        let whole = height(40, leaving: 2000), squeezed = height(40, leaving: 560)
        #expect(whole > 800 && squeezed <= 560.5 && squeezed > 480)
    }

    /// Each answer keeps its own width, several to a row while they fit and every row in the middle. The longest takes a whole one.
    @Test func answersShareARowWhileTheyFit() {
        let sizes = [100, 100, 100, 300, 50, 60].map { CGSize(width: $0, height: 32) }
        let places = Flow.places(sizes, in: 320, spacing: 8)
        #expect(places.map(\.minY) == [0, 0, 0, 40, 80, 80])
        #expect(places.map(\.minX) == [2, 110, 218, 10, 101, 159])
        #expect(places.map(\.size) == sizes)
        #expect(Flow.places([], in: 320, spacing: 8).isEmpty)
        // Wider than all there is: alone, and none is lost.
        #expect(Flow.places([CGSize(width: 400, height: 60), CGSize(width: 40, height: 32)], in: 320, spacing: 8).map(\.minY) == [0, 68])
    }

    /// The longest word of a phrase says how big its letters can be. The first check is for SwiftUI: if one day it stops breaking them in two,
    /// `WholeWords` is not needed.
    @Test func noWordIsBrokenInTwo() {
        func height(_ words: some View, width: CGFloat = 320, height: CGFloat = 2000) -> CGFloat {
            let card = words.font(.system(size: 54, weight: .black, design: .rounded)).multilineTextAlignment(.center).minimumScaleFactor(0.4)
            return UIHostingController(rootView: card).sizeThatFits(in: CGSize(width: width, height: height)).height
        }
        let line = height(Text("Un"))
        #expect(height(Text("Un deshumidificador")) > line * 2.7, "SwiftUI ya no parte las palabras")
        let whole = height(WholeWords("Un deshumidificador"))
        #expect(whole > line * 1.1 && whole < line * 1.7, "Two lines, smaller: \(whole) of \(line)")
        #expect(height(WholeWords("Deshumidificador")) < line * 0.85, "One line, smaller")
        // With room for all of them, a text like any other.
        for phrase in ["Un explorador", "Un gato con botas de agua", "Un tanga"] {
            #expect(abs(height(WholeWords(phrase, fits: 4)) - height(Text(phrase))) < 0.5, "\(phrase)")
        }
        // Little height is still a reason to be smaller.
        let squeezed = height(WholeWords("Un deshumidificador en el salón de la abuela"), height: 100)
        #expect(squeezed > 60 && squeezed <= 100.5, "\(squeezed)")
    }

    @Test func onlyAPhraseWithALongWordNeedsLookingAfter() {
        #expect(WholeWords.mayBreak("Un velocirraptor", fits: 10))
        #expect(!WholeWords.mayBreak("Un guitarrista que te dedica la canción", fits: 11))
        #expect(!WholeWords.mayBreak("", fits: 3))
    }

    /// Big letters and two long ends had squeezed the thermometer's dial out of its card, and with it the secret point.
    @Test func theDialKeepsItsShapeWhenThereIsNoRoom() {
        let dial = ThermoDial(colors: [Neon.cyan, Neon.crimson], target: 40, needle: ThermoNeedle(), showsNeedle: false, interactive: false)
        let size = UIHostingController(rootView: dial.frame(maxWidth: 340)).sizeThatFits(in: CGSize(width: 300, height: 20))
        #expect(abs(size.height - 150) < 1, "\(size)")
    }

    /// Side by side, the one whose words have to shrink is as tall as the other.
    @Test(arguments: [DynamicTypeSize.large, .accessibility2]) func twoButtonsInARowAreJustAsTall(letters: DynamicTypeSize) {
        func height(_ title: String) -> CGFloat {
            let button = BigButton(title: title, symbol: "checkmark", tint: Neon.lime) {}
            return UIHostingController(rootView: button.dynamicTypeSize(letters)).sizeThatFits(in: CGSize(width: 175, height: 400)).height
        }
        #expect(abs(height("Sí") - height("¡La ha acertado!")) < 1)
    }

    // MARK: - Numbers that roll

    @Test func aNumberIsCutIntoDigitsThatKeepTheirPlace() {
        #expect(RollPiece.pieces(of: "37").map(\.text) == ["3", "7"])
        // The units and the tens change; the words after them stay as they are.
        let before = Set(RollPiece.pieces(of: "19 cartas").map(\.id)), after = Set(RollPiece.pieces(of: "20 cartas").map(\.id))
        #expect(before.intersection(after).count == 1)
        // The units are still the units with one digit less.
        #expect(RollPiece.pieces(of: "10").last?.id == RollPiece.pieces(of: "0").last?.id)
        #expect(Set(RollPiece.pieces(of: "Reyes: 1/4").map(\.id)).intersection(RollPiece.pieces(of: "Reyes: 2/4").map(\.id)).count == 3)
        for text in ["", "0", "11", "1.111", "Reyes: 4/4", " 12 ", "1 jugador · añade al menos otro"] {
            let pieces = RollPiece.pieces(of: text)
            #expect(Set(pieces.map(\.id)).count == pieces.count, "Two pieces of «\(text)» look like the same one")
            #expect(pieces.map(\.text).joined().replacingOccurrences(of: "\u{A0}", with: " ") == text)
        }
    }

    /// In pieces it takes the same room as in one: no space is lost on the way. Without room for all of it, it shrinks, and nothing is cut.
    @Test(arguments: ["37 cartas", "Reyes: 2/4", "Si fallas, bebes 12 sorbos"]) func aNumberThatRollsTakesTheRoomOfItsText(text: String) {
        func size(_ view: some View, width: CGFloat = 1000) -> CGSize {
            UIHostingController(rootView: view.font(.headline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.5))
                .sizeThatFits(in: CGSize(width: width, height: 1000))
        }
        let plain = size(Text(text)), rolling = size(Rolling(text, value: 1))
        #expect(abs(plain.width - rolling.width) < 3)
        #expect(abs(plain.height - rolling.height) < 1)
        let narrow = size(Rolling(text, value: 1), width: plain.width * 0.7)
        #expect(narrow.width <= plain.width * 0.7 + 1)
        #expect(narrow.width > plain.width * 0.6)
        #expect(narrow.height < rolling.height)
    }

    // MARK: - The home, a few tiles at a time

    @Test func theHomeStartsWithAScreenfulOfTilesAndTheRestFollow() async {
        let supply = TileSupply()
        #expect(supply.count(in: .normal) == TileSupply.screenful, "Before anybody says anything: that is the first picture of the app")
        supply.need(.normal)
        #expect(supply.sections == [.normal])
        let games = [PartyMode.normal: GameKind.games(for: .normal).count, .hot: GameKind.games(for: .hot).count]
        // Somebody opens a game before it starts: nothing else is made meanwhile.
        let task = Task { await supply.fill([.normal, .hot], games: games, pause: .seconds(60)) }
        task.cancel()
        await task.value
        #expect(supply.count(in: .normal) == TileSupply.screenful)
        #expect(supply.sections == [.normal])
        await supply.fill([.normal, .hot], games: games, pause: .zero)
        #expect(supply.sections == [.normal, .hot])
        for mode in PartyMode.allCases { #expect(supply.count(in: mode) >= games[mode] ?? 0) }
    }

    /// With a finger on the screen the next tiles wait for it to go; not for ever, though: it may be holding another one near the edge.
    @Test func theRestOfTheTilesMakeWayForAFinger() async {
        let games = [PartyMode.normal: TileSupply.screenful + 2 * TileSupply.batch]
        var looks = 0
        let patient = TileSupply()
        patient.need(.normal)
        await patient.fill([.normal], games: games, pause: .zero) {
            looks += 1
            return looks > 5
        }
        #expect(looks == 7, "Six for the first ones and one for the rest")
        #expect(patient.count(in: .normal) >= TileSupply.screenful + 2 * TileSupply.batch)
        looks = 0
        let tired = TileSupply()
        tired.need(.normal)
        await tired.fill([.normal], games: games, pause: .zero) {
            looks += 1
            return false
        }
        #expect(looks < 100 && tired.count(in: .normal) >= TileSupply.screenful + 2 * TileSupply.batch)
    }

    /// Whatever can wait does, from the moment a finger lands until a while after the last one has gone.
    @Test func whatCanWaitKnowsAboutEveryFinger() async throws {
        let fingers = Fingers()
        fingers.changed(to: 1)
        #expect(!fingers.areAway(for: .zero))
        fingers.changed(to: 2)
        fingers.changed(to: 1)
        #expect(!fingers.areAway(for: .zero), "One of them is still there")
        fingers.changed(to: 0)
        #expect(!fingers.areAway(for: .seconds(30)))
        try await Task.sleep(for: .milliseconds(30))
        #expect(fingers.areAway(for: .milliseconds(20)))
    }

    /// The post hears of the fingers from the window it is in, without taking them from anybody.
    @Test func thePostListensToItsWindow() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let before = window.gestureRecognizers?.count ?? 0
        let post = FingerWatch.Post(frame: .zero)
        window.addSubview(post)
        let listeners = window.gestureRecognizers ?? []
        #expect(listeners.count == before + 1)
        #expect(listeners.last.map { !$0.cancelsTouchesInView && !$0.delaysTouchesBegan && !$0.delaysTouchesEnded } == true)
        post.removeFromSuperview()
        #expect((window.gestureRecognizers?.count ?? 0) == before)
    }

    @Test func aSectionHasAScreenfulOfTilesAsSoonAsItIsNeeded() {
        let supply = TileSupply()
        supply.start(.hot)
        #expect(supply.count(in: .hot) == 0)
        supply.need(.hot)
        #expect(supply.count(in: .hot) == TileSupply.screenful)
        // Asked for again, whatever is there stays there.
        supply.start(.hot)
        #expect(supply.count(in: .hot) == TileSupply.screenful)
        supply.complete(.hot)
        supply.need(.hot)
        #expect(supply.count(in: .hot) >= GameKind.allCases.count)
    }

    /// The first tiles fill the tallest iPhone there is, and something more, from where the grid starts.
    @Test func aScreenfulOfTilesIsMoreThanAScreen() {
        let row = GameTile.height + 2 * GameTile.padding + 12
        #expect(CGFloat(TileSupply.screenful / 2) * row > 956 - 230)
    }

    /// The small titles of the cards are written in the colours of their game, and they have to be read: by day on a card that is not quite
    /// white, and at night on one of the same colour, only darker.
    @Test func theColoursOfEveryGameCanBeRead() {
        func light(_ color: Color) -> Float {
            let ink = color.resolve(in: EnvironmentValues())
            return 0.2126 * ink.linearRed + 0.7152 * ink.linearGreen + 0.0722 * ink.linearBlue
        }
        for color in Set(GameKind.allCases.flatMap { $0.gradient(for: .normal) + $0.gradient(for: .hot) }) {
            #expect(0.89 / (light(color.byDay) + 0.05) > 4.4, "\(color)")
            // The lightest of the dark ones, the crimson card, has 0.06 of light.
            #expect((light(color.byNight) + 0.05) / 0.11 > 4.2, "\(color)")
            #expect(light(color.byNight) >= light(color) - 0.001, "\(color)")
        }
    }

    /// The symbols read in the background as Ronda opens: a name with a typo would be looked up for nothing, and the real one would
    /// still have to be found when it is drawn.
    @Test func everySymbolOnTheShelfExists() {
        for name in SymbolShelf.names { #expect(UIImage(systemName: name) != nil, "\(name) is not a symbol") }
        #expect(Set(SymbolShelf.names).count == SymbolShelf.names.count)
        #expect(GameKind.allCases.allSatisfy { SymbolShelf.names.contains($0.symbol) })
    }
}

/// Two quick fingers on the home: iOS closes the app if a game has to make room for another before it has come to rest (`HomeRoute`).
@MainActor
@Suite("Una cosa detrás de otra", .serialized)
struct HomeRouteTests {
    private let never = ActiveGame(kind: .neverHave, mode: .normal), bomb = ActiveGame(kind: .bomb, mode: .normal)

    @Test func whatIsTouchedAsAGameLeavesWaitsForItToHaveGone() async {
        let route = HomeRoute()
        route.open(never)
        #expect(route.game == never)
        route.close()
        route.open(bomb)
        #expect(route.game == nil)
        route.gone()
        #expect(await comesTrue { route.game == bomb })
        // The same one again, and a sheet.
        route.close()
        route.open(bomb)
        route.open(.settings)
        route.gone()
        #expect(await comesTrue { route.sheet == .settings })
        #expect(route.game == nil)
    }

    /// Closed with a finger, a game only says that it is leaving once it has left.
    @Test func aTileTouchedJustBeforeTheGameHasGoneCountsToo() async {
        let route = HomeRoute()
        route.open(never)
        route.open(bomb)
        #expect(route.game == never)
        // In either order.
        route.gone()
        route.close()
        #expect(await comesTrue { route.game == bomb })
    }

    /// Two tiles at once, and only one opens: the other does not come up by itself when that game is over.
    @Test func aTileTouchedAsAGameOpensIsForgotten() async throws {
        let route = HomeRoute()
        route.open(never)
        route.open(bomb)
        try await Task.sleep(for: .seconds(1))
        route.close()
        route.gone()
        try await Task.sleep(for: .milliseconds(200))
        #expect(route.game == nil && route.sheet == nil)
        route.open(bomb)
        #expect(route.game == bomb)
    }

    /// «¡Aquí!» gives way to «Siguiente» in the same place: the second tap of a double tap must not skip the result.
    @Test func twoTapsInARowCountOnce() {
        let first = ContinuousClock.now + .seconds(1)
        #expect(BigButtonGate.open(cooldown: 0.35, now: first))
        #expect(!BigButtonGate.open(cooldown: 0.35, now: first + .milliseconds(200)))
        #expect(BigButtonGate.open(cooldown: 0.35, now: first + .milliseconds(400)))
    }

    /// Should iOS never say that it has gone, the home opens again all the same; and what comes late closes nothing.
    @Test func theHomeNeverStaysShut() async throws {
        let route = HomeRoute()
        route.open(never)
        route.close()
        route.open(bomb)
        try await Task.sleep(for: .milliseconds(500))
        #expect(route.game == nil)
        #expect(await comesTrue { route.game == bomb })
        route.gone()
        try await Task.sleep(for: .milliseconds(200))
        #expect(route.game == bomb)
    }

    /// With several fingers on a game that closes, iOS left its screen up, empty, and nothing in the home answered any more.
    @Test func anEmptyScreenLeftOverTheHomeIsTakenAway() async throws {
        let root = try #require(UIApplication.shared.frontWindow?.rootViewController)
        let route = HomeRoute(), left = UIViewController()
        route.open(never)
        left.modalPresentationStyle = .overFullScreen
        root.present(left, animated: false)
        #expect(root.presentedViewController === left)
        route.close()
        #expect(await comesTrue { root.presentedViewController == nil })
    }

    /// And somebody has touched another tile meanwhile: its game comes in all the same.
    @Test func aGameThatCannotComeInOverAnEmptyScreenTriesAgain() async throws {
        // Whoever was watching in the test before sees that there is nothing left, and goes.
        try await Task.sleep(for: .milliseconds(600))
        let root = try #require(UIApplication.shared.frontWindow?.rootViewController)
        let route = HomeRoute(), left = UIViewController()
        left.modalPresentationStyle = .overFullScreen
        root.present(left, animated: false)
        route.open(bomb)
        #expect(await comesTrue { root.presentedViewController == nil })
        #expect(await comesTrue { route.game == nil })
        #expect(await comesTrue { route.game == bomb })
    }

    private func comesTrue(_ check: () -> Bool) async -> Bool {
        for _ in 0..<300 {
            if check() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return check()
    }
}

/// What opens from the home is made once beforehand, while nobody touches anything (`Rehearsal`).
@MainActor
@Suite("Ensayos")
struct RehearsalTests {
    /// Nobody has played and nothing has been written down: a screen in no window doesn't know that it has been made.
    @Test func aRehearsalLeavesNoTrace() throws {
        let name = "ronda.tests.rehearsal.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let session = PartySession(defaults: defaults, uiTesting: false)
        for player in ["Ana", "Leo", "Sara", "Hugo"] { #expect(session.addPlayer(named: player)) }
        session.ageStatus = .adult
        let tips = TipJar(defaults: defaults, uiTesting: true, testStore: nil)
        func written() -> [String]? {
            // A new session waits for whatever the others are still writing.
            _ = PartySession(defaults: defaults, uiTesting: false)
            return defaults.persistentDomain(forName: name)?.keys.sorted()
        }
        let ledger = session.ledger, turn = session.turn.current, kept = written()

        let games = GameKind.allCases.map { ActiveGame(kind: $0, mode: $0.belongs(to: .normal) ? .normal : .hot) }
        let pieces = Rehearsal.pieces(games: games)
        // Every game and every sheet, each one once. What they all share goes ahead, and then the first game before anything else.
        #expect(Set(pieces.map(\.name)).count == pieces.count)
        #expect(pieces.map(\.name).prefix(5) == ["botón", "carta", "barra", "cartas propias", "juego \(games[0].kind.rawValue)"])
        #expect(games.allSatisfy { game in pieces.contains { $0.name == "juego \(game.kind.rawValue)" } })
        for piece in pieces { Rehearsal.rehearse(piece, session: session, tips: tips) }

        #expect(session.ledger == ledger && session.turn.current == turn && session.players.count == 4)
        #expect(written() == kept)
    }

    /// Games deal their first card as they appear, and clocks start with a task of their screen: neither happens here.
    @Test func whatIsRehearsedNeverAppears() async throws {
        let session = PartySession(defaults: .standard, uiTesting: true), tips = TipJar(defaults: .standard, uiTesting: true, testStore: nil)
        var seen: [String] = []
        let piece = Rehearsal.Piece("prueba que mira") {
            Text(verbatim: "hola").onAppear { seen.append("aparece") }.task { seen.append("empieza") }
        }
        Rehearsal.rehearse(piece, session: session, tips: tips)
        try await Task.sleep(for: .milliseconds(250))
        #expect(seen.isEmpty)
    }

    /// With a finger on the screen it waits, and as soon as something opens it stops.
    @Test func aRehearsalWaitsForAGoodMoment() async {
        let session = PartySession(defaults: .standard, uiTesting: true), tips = TipJar(defaults: .standard, uiTesting: true, testStore: nil)
        var made: [String] = [], looks = 0
        let pieces = ["una", "otra"].map { name in Rehearsal.Piece("prueba \(name)") { Self.noted { made.append(name) } } }
        await Rehearsal.run(pieces, session: session, tips: tips) {
            looks += 1
            return looks > 3
        }
        #expect(made == ["una", "otra"] && looks == 5)
        // What has been rehearsed once is not made again.
        await Rehearsal.run(pieces, session: session, tips: tips) { true }
        #expect(made == ["una", "otra"])
        let late = Task { await Rehearsal.run([Rehearsal.Piece("prueba tarde") { Self.noted { made.append("tarde") } }], session: session, tips: tips) { true } }
        late.cancel()
        await late.value
        #expect(made == ["una", "otra"])
    }

    private static func noted(_ note: () -> Void) -> some View {
        note()
        return Text(verbatim: "hola")
    }
}
