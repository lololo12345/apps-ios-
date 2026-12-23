import SwiftUI
import Testing
import UIKit
@testable import Ronda

/// Words that come in and go away, read on a real screen once they have stopped: none may lose its last line or its last letters, wherever it
/// stands. An effect gives what it moves a size in whole pixels, and in between there may be one less than a text needs (see `AsMeasured`).
@MainActor
@Suite("Textos enteros", .serialized)
struct WordsTests {
    private enum Way: String {
        case still = "quietas"
        case bare = "con un efecto a secas"
        case column = "en una columna, con un efecto a secas"
        case measured = "con un efecto a secas y su tamaño guardado"
        case paced = "con un efecto a secas, a su paso"
        case tied = "con un efecto a secas, con el paso atado al hilo principal"
        case phrase = "frases de la app"
        case swap = "relevos de la app"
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

    /// The two things that `Passage` puts on it, one by one.
    private struct Measured: Transition {
        func body(content: Content, phase: TransitionPhase) -> some View {
            AsMeasured { content }
                .opacity(phase.isIdentity ? 1 : 0)
                .modifier(PoseEffect(y: phase.isIdentity ? 0 : 9).ignoredByLayout())
        }
    }

    /// As `paced` was before: a pace that only the main thread may give.
    private struct Tied: Transition {
        func body(content: Content, phase: TransitionPhase) -> some View {
            content
                .transaction({ $0.animation = .smooth(duration: 0.28) }, body: { $0.opacity(phase.isIdentity ? 1 : 0) })
                .transaction({ $0.animation = .smooth(duration: 0.28) }, body: { $0.modifier(PoseEffect(y: phase.isIdentity ? 0 : 9).ignoredByLayout()) })
        }
    }

    private struct Paced: Transition {
        func body(content: Content, phase: TransitionPhase) -> some View {
            content
                .paced(.smooth(duration: 0.28)) { $0.opacity(phase.isIdentity ? 1 : 0) }
                .paced(.smooth(duration: 0.28)) { $0.modifier(PoseEffect(y: phase.isIdentity ? 0 : 9).ignoredByLayout()) }
        }
    }

    private static let slot = CGSize(width: 200, height: 70)
    private static let rows = 11
    /// In two lines, and in one.
    private static let texts = ["Quien tenga el móvil en la mano, pierde", "La minoría bebe"]

    /// In the middle of a space that is a pixel or two bigger each time, as between the card and the buttons of a game.
    private struct Cell: View {
        let stage: Stage
        let way: Way
        let long: String
        let pixels: Int

        var body: some View {
            let text = stage.turned ? long : "Uno"
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                ZStack {
                    switch way {
                    case .still: Text(text)
                    case .bare: Text(text).id(text).transition(AnyTransition(Bare()))
                    case .column:
                        VStack(spacing: 0) {
                            Text("Tercera").font(.caption2)
                            Text(text)
                        }
                        .id(text)
                        .transition(AnyTransition(Bare()))
                    case .measured: Text(text).id(text).transition(AnyTransition(Measured()))
                    case .paced: Text(text).id(text).transition(AnyTransition(Paced()))
                    case .tied: Text(text).id(text).transition(AnyTransition(Tied()))
                    case .phrase: Text(text).phrase(text)
                    case .swap: Text(text).id(text).transition(.swap(calm: false))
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
                        ForEach(0..<2, id: \.self) { column in
                            Cell(stage: stage, way: way, long: WordsTests.texts[column], pixels: row + column)
                        }
                    }
                }
            }
            .padding(.top, top)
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

    /// How much is written in each place once everything has stopped: a text without its last line has about half of it.
    private func ink(_ way: Way, top: CGFloat) async throws -> [Double] {
        let stage = Stage()
        let window = UIWindow(windowScene: try Self.scene())
        window.frame = CGRect(x: 0, y: 0, width: Self.slot.width * 2, height: 12 + Self.slot.height * CGFloat(Self.rows))
        window.rootViewController = UIHostingController(rootView: Sheet(stage: stage, way: way, top: top))
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(250))
        withAnimation(.dealing) { stage.turned = true }
        try await Task.sleep(for: .milliseconds(1100))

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

    /// How many have lost their last line, or their last letters, in a good many places.
    private func cut(_ way: Way) async throws -> [Int] {
        let windows = try Self.scene().windows.filter { !$0.isHidden }
        windows.forEach { $0.isHidden = true }
        defer { windows.forEach { $0.isHidden = false } }
        var cut = [0, 0], all = 0
        for top in [0.0, 1.0 / 3, 8 + 2.0 / 3] {
            let ink = try await ink(way, top: top)
            all += Self.rows
            for column in 0..<2 {
                let written = stride(from: column, to: ink.count, by: 2).map { ink[$0] }
                let whole = try #require(written.max())
                #expect(whole > 100, "No hay nada escrito")
                cut[column] += written.count { $0 < whole * 0.93 }
            }
            print("✔ Palabras \(way.rawValue), a \(top): \(ink.map { Int($0) })")
        }
        print("✔ Palabras \(way.rawValue): cortadas \(cut[0]) de dos líneas y \(cut[1]) de una, de \(all)")
        return cut
    }

    @Test func noWordIsLostStandingStill() async throws { #expect(try await cut(.still) == [0, 0]) }
    @Test func noWordIsLostInAPhrase() async throws { #expect(try await cut(.phrase) == [0, 0]) }
    @Test func noWordIsLostTakingThePlaceOfAnother() async throws { #expect(try await cut(.swap) == [0, 0]) }

    /// What a bare effect does is iOS's own business, and here it is only written down: to know whether it still does it, and why.
    @Test func whatABareEffectDoes() async throws { _ = try await cut(.bare) }
    @Test func whatABareEffectDoesToAColumn() async throws { _ = try await cut(.column) }
    @Test func whatABareEffectDoesAtAPaceOfItsOwn() async throws { _ = try await cut(.paced) }
    @Test func whatABareEffectDoesToASizeThatIsKept() async throws { #expect(try await cut(.measured) == [0, 0]) }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["ASKED"] != nil))
    func whatAPaceTiedToTheMainThreadDoes() async throws { _ = try await cut(.tied) }

    /// What an effect gives to what is inside, measured: written down to know why, checked only in what the app counts on.
    @Test func whatAnEffectGivesToTheWordsInside() throws {
        final class Notes: @unchecked Sendable {
            private let lock = NSLock()
            private var lines: [String] = []
            func write(_ line: String) { lock.withLock { if !lines.contains(line) { lines.append(line) } } }
            var all: [String] { lock.withLock { lines } }
        }
        struct Spy: Layout {
            let notes: Notes

            func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
                subviews.first?.sizeThatFits(proposal) ?? .zero
            }

            func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
                let asked = subviews.first?.sizeThatFits(proposal) ?? .zero
                func text(_ value: CGFloat?) -> String { value.map { String(format: "%.4f", $0) } ?? "nada" }
                notes.write("pedía \(text(asked.width)) × \(text(asked.height)), le dan \(text(bounds.width)) × \(text(bounds.height)); "
                    + "propuesta \(text(proposal.width)) × \(text(proposal.height))")
                subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
            }
        }
        for effect in [false, true] {
            let notes = Notes()
            let column = VStack(spacing: 0) {
                ForEach(0..<11, id: \.self) { row in
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        if effect {
                            Spy(notes: notes) { Text(Self.texts[0]) }.modifier(PoseEffect().ignoredByLayout())
                        } else {
                            Spy(notes: notes) { Text(Self.texts[0]) }
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(width: 194 + CGFloat(row % 5) / 3, height: 66 + CGFloat(row % 7) / 3)
                }
            }
            let window = UIWindow(windowScene: try Self.scene())
            window.rootViewController = UIHostingController(rootView: column.font(.headline).multilineTextAlignment(.center).dynamicTypeSize(.large))
            window.isHidden = false
            window.layoutIfNeeded()
            window.isHidden = true
            print("✔ Dentro de \(effect ? "un efecto" : "nada"):")
            for line in notes.all { print("✔    \(line)") }
            #expect(!notes.all.isEmpty)
        }
    }
}
