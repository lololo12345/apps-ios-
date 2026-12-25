import UIKit
import XCTest

/// Hands to walk through the app without ever waiting for it to stand still, as people do. `FilmTests` is recorded on video and
/// `ProfileTests` is measured; neither checks anything, and both are skipped in every normal run.
class Walk: WatchedTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    @MainActor
    func rest(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    /// Opens the app, with the meter inside when there is one (`.github/workflows/profile.yml`, `tools/profile/meter.m`): it writes down
    /// how long the app keeps the screen waiting after each touch, and what it draws again.
    @MainActor
    func launch(_ app: XCUIApplication) {
        let environment = ProcessInfo.processInfo.environment
        if let meter = environment["METER"], let notes = environment["METER_OUT"] {
            app.launchEnvironment["DYLD_INSERT_LIBRARIES"] = meter
            app.launchEnvironment["METER_OUT"] = notes
        }
        app.launch()
    }

    /// What is about to be touched, for the meter's report; «.» when what comes next is no longer because of it (looking for the next
    /// button keeps the app busy too).
    func mark(_ name: String) {
        guard let path = ProcessInfo.processInfo.environment["METER_MARKS"] else { return }
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        guard let file = FileHandle(forWritingAtPath: path) else { return }
        file.seekToEndOfFile()
        file.write(Data("\(Date().timeIntervalSince1970) \(name)\n".utf8))
        file.closeFile()
    }

    /// - Parameter patience: how long the button may take to show up. The first one of all, as long as a busy Mac takes to open the app.
    @MainActor
    func tap(_ id: String, _ app: XCUIApplication, then seconds: Double = 1.4, patience: Double = 6) {
        let button = app.buttons[id].firstMatch
        guard button.waitForExistence(timeout: patience) else { return XCTFail("Falta \(id)") }
        mark(id)
        button.tap()
        rest(seconds)
        mark(".")
    }

    /// Down a sheet until a button can be seen whole.
    @MainActor
    func reach(_ id: String, _ app: XCUIApplication) {
        let button = app.buttons[id].firstMatch
        let screen = app.windows.firstMatch.frame
        // Each look at a long sheet takes the test a second or two: no more of them than needed.
        for _ in 0..<8 {
            if button.exists, button.frame.minY > 130, button.frame.maxY < screen.maxY - 60 { return }
            app.swipeUp(velocity: .slow)
            rest(0.8)
        }
    }

    /// Opens a game from its tile, plays it and goes back home.
    @MainActor
    func play(_ id: String, in app: XCUIApplication, _ steps: () -> Void) {
        guard enter(id, in: app) else { return }
        steps()
        tap("game.close", app, then: 1.6)
    }

    /// Opens a game from its tile, wherever it is in the list.
    @MainActor @discardableResult
    func enter(_ id: String, in app: XCUIApplication) -> Bool {
        let tile = app.buttons[id]
        let screen = app.windows.firstMatch.frame
        var swipes = 0
        while !(tile.exists && tile.frame.minY > 110 && tile.frame.maxY < screen.maxY - 40) && swipes < 10 {
            // Down the list; past the end, back up from the start.
            if swipes < 6 { app.swipeUp(velocity: .slow) } else { app.swipeDown(velocity: .fast) }
            rest(0.8)
            swipes += 1
        }
        guard tile.exists else {
            XCTFail("Falta \(id)")
            return false
        }
        // A tap on a list that is still gliding only stops it, as in any app: first it comes to rest.
        var place = tile.frame
        for _ in 0..<10 {
            rest(0.4)
            let now = tile.frame
            if now == place { break }
            place = now
        }
        guard tile.isHittable else {
            // The home is there and does not answer: what lies over it, in the log and in a picture.
            print(app.debugDescription)
            let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            picture.name = "tapada-\(id)"
            picture.lifetime = .keepAlways
            add(picture)
            XCTFail("\(id) no se deja tocar")
            return false
        }
        mark(id)
        tile.tap()
        rest(1.6)
        mark(".")
        return true
    }

    /// The first time the app opens: the age question, the pages that explain it, the players' names and, at last, the home.
    @MainActor
    func firstRun(_ app: XCUIApplication, beforeHome ready: () -> Void = {}) {
        tap("age.adult", app, then: 2, patience: 40)
        // Slowly, with the finger on it all the way: the colours of the next page come in with it.
        let finger = app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.4))
        finger.press(forDuration: 0.05, thenDragTo: finger.withOffset(CGVector(dx: -260, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0)
        rest(2)
        for _ in 0..<3 { tap("tutorial.next", app, then: 2) }
        tap("tutorial.start", app, then: 1.5)
        let field = app.textFields["players.field"]
        guard field.waitForExistence(timeout: 6) else { return XCTFail("Falta players.field") }
        field.tap()
        rest(0.8)
        for name in ["Ana", "Leo", "Sara"] {
            field.typeText(name + "\n")
            rest(0.8)
        }
        ready()
        // Long enough to see the home screen settle after its first entrance.
        tap("players.start", app, then: 7)
    }

    /// XCUITest waits for the app to stand still around every tap, and here everything must be seen moving: the wait is
    /// taken away (from the test runner, never from the app).
    /// - Parameter pause: what it waits instead, in seconds. An app with something that never stops would be waited for all day.
    @MainActor
    static func stopWaitingForStillness(pause: Double = 0) {
        #if canImport(ObjectiveC)
        guard let type = NSClassFromString("XCUIApplicationProcess") else { return }
        let atOnce: @convention(block) (AnyObject, Bool, Bool) -> Bool = { _, _, _ in
            if pause > 0 { Thread.sleep(forTimeInterval: pause) }
            return true
        }
        for name in ["waitForQuiescenceIncludingAnimationsIdle:isPreEvent:", "waitForQuiescenceIncludingAnimationsIdle:"] {
            guard let method = class_getInstanceMethod(type, NSSelectorFromString(name)) else { continue }
            method_setImplementation(method, imp_implementationWithBlock(atOnce))
        }
        #endif
    }
}

/// What something looks like, in small squares: enough to see that a part of it has stayed faded, out of its place or half-way.
struct Look {
    static let columns = 20
    let rows: Int
    /// The light of each square, from 0 to 1, row by row from the top.
    let squares: [Double]

    init?(_ picture: UIImage) {
        // Eight dots a side for each square.
        let side = 8, width = Self.columns * side
        guard let image = picture.cgImage, image.width > 0, let colors = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        rows = max(1, Self.columns * image.height / image.width)
        let height = rows * side
        guard let paper = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: colors,
                                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        paper.interpolationQuality = .medium
        paper.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let dots = paper.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        var totals = [Int](repeating: 0, count: Self.columns * rows)
        for y in 0..<height {
            for x in 0..<width {
                let dot = (y * width + x) * 4
                totals[y / side * Self.columns + x / side] += Int(dots[dot]) + Int(dots[dot + 1]) + Int(dots[dot + 2])
            }
        }
        squares = totals.map { Double($0) / Double(side * side * 3 * 255) }
    }

    /// All of it on average.
    var light: Double { squares.reduce(0, +) / Double(max(1, squares.count)) }

    /// How many squares have changed, looking only at a part of the height.
    func changes(since other: Look, from top: Double, to bottom: Double, by least: Double = 0.035) -> Int {
        guard squares.count == other.squares.count else { return squares.count }
        return squares.indices.count { index in
            let height = (Double(index / Self.columns) + 0.5) / Double(rows)
            return height > top && height < bottom && abs(squares[index] - other.squares[index]) > least
        }
    }
}
