import SwiftUI
import Testing
import UIKit
@testable import Ronda

/// Words that come in and go away, read on a real screen once they have stopped: none may lose its last line, wherever it stands. An effect gives
/// what it moves a size in whole pixels, and now and then it is one less than a text needs (see `asMeasured`).
@MainActor
@Suite("Textos enteros", .serialized)
struct WordsTests {
    private enum Way: String {
        case still = "quietas"
        case bare = "con un efecto a secas"
        case bareLine = "de una línea, con un efecto a secas"
        case kept = "con un efecto y su tamaño guardado"
        case column = "en una columna, con un efecto y su tamaño guardado"
        case phrase = "frases de la app"
        case swap = "relevos de la app"
        case number = "números que ruedan"
        case name = "nombres en una tecla"
        case long = "con una palabra más ancha que su sitio"
    }

    init() { LastWords.listen() }

    @MainActor @Observable
    fileprivate final class Stage {
        var turned = false
    }

    /// The same as `Passage`, without what keeps the size of what is inside.
    private struct Bare: Transition {
        func body(content: Content, phase: TransitionPhase) -> some View {
            content
                .opacity(phase.isIdentity ? 1 : 0)
                .modifier(PoseEffect(y: phase.isIdentity ? 0 : 9).ignoredByLayout())
        }
    }

    private struct Kept: Transition {
        func body(content: Content, phase: TransitionPhase) -> some View {
            content
                .asMeasured()
                .opacity(phase.isIdentity ? 1 : 0)
                .modifier(PoseEffect(y: phase.isIdentity ? 0 : 9).ignoredByLayout())
        }
    }

    private static let slot = CGSize(width: 200, height: 70)
    private static let rows = 11
    private static let text = "Quien tenga el móvil en la mano, pierde"
    private static let name = "Sara Martínez"
    private static let long = "Un deshumidificador"

    /// In the middle of a space that is a pixel or two bigger each time, as between the card and the buttons of a game.
    private struct Cell: View {
        let stage: Stage
        let way: Way
        let pixels: Int

        var body: some View {
            let text = stage.turned ? WordsTests.text : "Uno", name = stage.turned ? WordsTests.name : "Ana"
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                ZStack {
                    switch way {
                    case .still: Text(text)
                    case .bare: Text(text).id(text).transition(AnyTransition(Bare()))
                    case .bareLine: Text(name).id(name).transition(AnyTransition(Bare()))
                    case .kept: Text(text).id(text).transition(AnyTransition(Kept()))
                    case .column:
                        VStack(spacing: 0) {
                            Text("Tercera").font(.caption2)
                            Text(text)
                        }
                        .id(text)
                        .transition(AnyTransition(Kept()))
                    case .phrase: Text(text).phrase(text)
                    case .swap: Text(text).id(text).transition(.swap(calm: false))
                    case .number: Rolling(stage.turned ? "37 cartas" : "12 cartas", value: stage.turned ? 37 : 12)
                    case .name: Text(name).lineLimit(1).givesWayToTheFinger()
                    case .long:
                        let word = stage.turned ? WordsTests.long : "Un gato"
                        WholeWords(word, fits: 6)
                            .font(.system(size: 30, weight: .black, design: .rounded))
                            .minimumScaleFactor(0.4)
                            .lineLimit(3)
                            .id(word)
                            .transition(.swap(calm: false))
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(width: 194 + CGFloat(pixels % 5) / 3, height: 66 + CGFloat(pixels % 7) / 3)
            .frame(width: WordsTests.slot.width, height: WordsTests.slot.height, alignment: .topLeading)
        }
    }

    private struct Sheet: View {
        let stage: Stage
        let way: Way
        let top: CGFloat

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0..<WordsTests.rows, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<2, id: \.self) { column in Cell(stage: stage, way: way, pixels: row + 3 * column) }
                    }
                }
            }
            .padding(.top, top)
            // As far to the right as down, less than a point: a line that is not wide enough depends on where it starts.
            .padding(.leading, top.truncatingRemainder(dividingBy: 1))
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.white)
            .dynamicTypeSize(.large)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background { Color.black }
            .ignoresSafeArea()
        }
    }

    private static func scene() throws -> UIWindowScene {
        try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    }

    /// How much is written in each place once everything has stopped: a text without its last line has about half of it, and a name that ends in «…»
    /// some letters less.
    private func ink(_ way: Way, top: CGFloat) async throws -> [Double] {
        let stage = Stage()
        let window = UIWindow(windowScene: try Self.scene())
        window.frame = CGRect(x: 0, y: 0, width: Self.slot.width * 2, height: 22 + Self.slot.height * CGFloat(Self.rows))
        window.rootViewController = UIHostingController(rootView: Sheet(stage: stage, way: way, top: top))
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        withAnimation(.dealing) { stage.turned = true }
        try await Task.sleep(for: .milliseconds(900))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        let size = window.bounds.size
        let picture = try #require(UIGraphicsImageRenderer(size: size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }.cgImage)
        let width = Int(size.width), height = Int(size.height)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        return try withExtendedLifetime(context) {
            let memory = try #require(context.data).assumingMemoryBound(to: UInt8.self)
            context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
            return (0..<Self.rows * 2).map { place in
                let left = place % 2 * Int(Self.slot.width), above = Int(top.rounded()) + place / 2 * Int(Self.slot.height)
                var ink = 0.0
                for row in above..<min(height, above + Int(Self.slot.height)) {
                    for column in left..<left + Int(Self.slot.width) { ink += Double(memory[(row * width + column) * 4]) / 255 }
                }
                return ink
            }
        }
    }

    /// How many have lost their last line, in a good many places.
    private func cut(_ way: Way) async throws -> Int {
        let windows = try Self.scene().windows.filter { !$0.isHidden }
        windows.forEach { $0.isHidden = true }
        defer { windows.forEach { $0.isHidden = false } }
        var places: [String] = [], all = 0
        for top in way == .still ? [0.0] : [0.0, 1.0 / 3, 2.0 / 3, 8 + 2.0 / 3, 59.0 / 3] {
            let ink = try await ink(way, top: top)
            let whole = try #require(ink.max())
            #expect(whole > 100, "No hay nada escrito")
            all += ink.count
            places += ink.indices.filter { ink[$0] < whole * 0.93 }.map { "\($0) a \(String(format: "%.2f", top)) (\(Int(ink[$0])) de \(Int(whole)))" }
        }
        print("✔ Palabras \(way.rawValue): \(places.count) cortadas de \(all) \(places)")
        return places.count
    }

    @Test func noWordIsLostStandingStill() async throws { #expect(try await cut(.still) == 0) }
    @Test func noWordIsLostInAPhrase() async throws { #expect(try await cut(.phrase) == 0) }
    @Test func noWordIsLostTakingThePlaceOfAnother() async throws { #expect(try await cut(.swap) == 0) }
    @Test func noWordIsLostWithItsSizeKept() async throws { #expect(try await cut(.kept) == 0) }
    @Test func noWordIsLostInAColumn() async throws { #expect(try await cut(.column) == 0) }
    @Test func noNumberIsCutAsItRolls() async throws { #expect(try await cut(.number) == 0) }
    @Test func noNameIsCutOnItsKey() async throws { #expect(try await cut(.name) == 0) }
    @Test func noLongWordIsLost() async throws { #expect(try await cut(.long) == 0) }

    /// What a bare effect does is iOS's own business, and here it is only written down: whether it still does it (2 of 110, on iOS 26.5).
    @Test func whatABareEffectDoes() async throws { _ = try await cut(.bare) }
    @Test func whatABareEffectDoesToALine() async throws { _ = try await cut(.bareLine) }
}
