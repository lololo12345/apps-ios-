import SwiftUI
import Testing
import UIKit
@testable import Ronda

/// What the screens are made of: the night painted behind them, and the order in which they come the first time.
@MainActor
@Suite("Pantallas")
struct ScreenTests {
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
        let width = Int(Self.screen.width), height = Int(Self.screen.height)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                             space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.interpolationQuality = .low
        context.draw(picture, in: CGRect(origin: .zero, size: Self.screen))
        // The memory belongs to the context: it has to live until it has been copied.
        return try withExtendedLifetime(context) {
            let memory = try #require(context.data)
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
}
