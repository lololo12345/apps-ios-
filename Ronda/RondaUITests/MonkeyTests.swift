import XCTest
#if canImport(ObjectiveC)
import ObjectiveC
#endif

/// A table full of hands: fingers that land anywhere, several every second, while everything is still on its way somewhere. Nobody plays like
/// that, but whatever can close the app does so here first, and what they leave behind has to be a screen in its place (`mano-…`). They check
/// nothing else. Skipped unless somebody asks for them by their name (`.github/workflows/pruebas.yml`).
final class MonkeyTests: Walk {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["ASKED"] == "1", "Solo cuando se piden")
        try super.setUpWithError()
    }

    @MainActor
    func testHandsInHalfOfTheGames() {
        play(["neverHave", "mostLikely", "truthOrDrink", "bomb", "higherLower", "circle", "duels", "roulette", "wouldRather"])
    }

    @MainActor
    func testHandsInTheOtherHalf() {
        play(["paranoia", "charades", "impostor", "forehead", "thermometer", "jury", "finger", "confessions"])
    }

    /// The home and all that opens from it, with nothing out of reach: Hot, the settings that change the whole screen, starting all over again.
    @MainActor
    func testHandsEverywhere() {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        for (name, flags) in [("portada", []), ("otra-vez", []), ("primera-noche", ["-freshInstall"])] {
            app.launchArguments = ["-uiTesting", "-film", "-round", "30"] + flags
            launch(app)
            rest(4)
            hands(on: app, for: 100, in: name)
            app.terminate()
        }
    }

    /// Each game, opened from its tile and left to them for longer than one of its rounds lasts.
    @MainActor
    private func play(_ games: [String]) {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film", "-round", "30"]
        for game in games {
            launch(app)
            _ = app.buttons["home.settings"].waitForExistence(timeout: 30)
            rest(1)
            enter("game.normal.\(game)", in: app)
            // The bar is left alone, and whoever gets out all the same goes back in.
            hands(on: app, for: 46, in: game, above: 0.13) {
                if !app.buttons["game.close"].exists, app.buttons["home.settings"].exists { self.enter("game.normal.\(game)", in: app) }
            }
            app.terminate()
        }
    }

    // MARK: - Hands

    /// - Parameters:
    ///   - above: the part of the screen, from the top, where no finger lands.
    ///   - often: what to look at every few seconds.
    @MainActor
    private func hands(on app: XCUIApplication, for seconds: Double, in place: String, above: Double = 0.07, often: () -> Void = {}) {
        let seed = UInt64.random(in: 1...999_999)
        var luck = Luck(state: seed)
        let screen = app.windows.firstMatch.frame.size
        guard screen.height > 0 else { return XCTFail("\(place): no hay pantalla") }
        let end = Date.now.addingTimeInterval(seconds)
        var bursts = 0, quick = 0
        while Date.now < end {
            let touches = Touch.burst(on: screen, above: above, luck: &luck)
            if atOnce(touches) { quick += 1 } else { oneByOne(touches, on: app) }
            bursts += 1
            switch app.state {
            case .runningForeground: break
            case .notRunning:
                return XCTFail("\(place): se ha cerrado en la tanda \(bursts) (semilla \(seed)), después de \(touches.map(\.story).joined(separator: ", "))")
            default:
                // A link has taken them to another app.
                app.activate()
                rest(1)
            }
            if bursts.isMultiple(of: 4) { often() }
        }
        // With all of them gone, everything has to find its place.
        rest(3)
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15), "\(place): no contesta")
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = "mano-\(place)"
        picture.lifetime = .keepAlways
        add(picture)
        print("✔ \(place): \(bursts) tandas de 10 dedos, \(quick) de un tirón (semilla \(seed))")
    }

    /// With the public way of touching the screen: XCTest has a look at the whole of it before each finger.
    @MainActor
    private func oneByOne(_ touches: [Touch], on app: XCUIApplication) {
        let corner = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        for touch in touches where app.state == .runningForeground {
            let from = corner.withOffset(CGVector(dx: touch.from.x, dy: touch.from.y))
            if let to = touch.to {
                from.press(forDuration: max(touch.waits, 0.05), thenDragTo: corner.withOffset(CGVector(dx: to.x, dy: to.y)))
            } else {
                from.tap()
            }
        }
    }

    /// All of them in one go, as they come, some before the others have lifted: what the taps of XCTest end up in, which it does not offer to
    /// anybody. Should it change, they would go one by one.
    @MainActor
    private func atOnce(_ touches: [Touch]) -> Bool {
        #if canImport(ObjectiveC)
        let device: NSObject = XCUIDevice.shared
        guard device.responds(to: NSSelectorFromString("eventSynthesizer")),
              let synthesizer = device.value(forKey: "eventSynthesizer") as AnyObject?,
              let send = Runtime.method("synthesizeEvent:completion:", of: synthesizer),
              let blank = Runtime.blank("XCSynthesizedEventRecord"),
              let name = Runtime.method("initWithName:interfaceOrientation:", of: blank),
              let add = Runtime.method("addPointerEventPath:", of: blank) else { return false }
        typealias Name = @convention(c) (AnyObject, Selector, NSString, Int) -> Unmanaged<AnyObject>
        typealias Add = @convention(c) (AnyObject, Selector, AnyObject) -> Void
        typealias Send = @convention(c) (AnyObject, Selector, AnyObject, @escaping @convention(block) (Bool, NSError?) -> Void) -> Void
        let record = unsafeBitCast(name.code, to: Name.self)(blank, name.selector, "manos" as NSString, 1).takeRetainedValue()
        for touch in touches {
            guard let path = touch.path else { return false }
            unsafeBitCast(add.code, to: Add.self)(record, add.selector, path)
        }
        let done = expectation(description: "Los dedos se han ido")
        unsafeBitCast(send.code, to: Send.self)(synthesizer, send.selector, record, Runtime.whenOver(done))
        wait(for: [done], timeout: 30)
        return true
        #else
        return false
        #endif
    }
}

#if canImport(ObjectiveC)
/// What is needed to talk to the parts of XCTest that Swift does not know about.
private enum Runtime {
    static func method(_ name: String, of object: AnyObject) -> (code: IMP, selector: Selector)? {
        let selector = NSSelectorFromString(name)
        guard let method = class_getInstanceMethod(object_getClass(object), selector) else { return nil }
        return (method_getImplementation(method), selector)
    }

    /// An object that still has to be told what it is: its `init` comes next.
    static func blank(_ name: String) -> AnyObject? {
        let selector = NSSelectorFromString("alloc")
        guard let type: AnyClass = NSClassFromString(name), let method = class_getClassMethod(type, selector) else { return nil }
        typealias Alloc = @convention(c) (AnyClass, Selector) -> Unmanaged<AnyObject>
        return unsafeBitCast(method_getImplementation(method), to: Alloc.self)(type, selector).takeUnretainedValue()
    }

    /// XCTest says that it is over from a thread of its own.
    static func whenOver(_ done: XCTestExpectation) -> @convention(block) (Bool, NSError?) -> Void {
        { _, _ in done.fulfill() }
    }
}
#endif

/// A finger: where it lands and when, where it goes, if anywhere, and when it lifts.
private struct Touch {
    let from: CGPoint
    var to: CGPoint?
    let lands: Double
    /// How long it stays put before it goes, or before it lifts.
    let waits: Double
    /// How long it takes to get there.
    var travels = 0.0

    var lifts: Double { lands + waits + travels }

    var story: String {
        let start = "\(Int(from.x)),\(Int(from.y))"
        return to.map { "\(start)→\(Int($0.x)),\(Int($0.y))" } ?? start
    }

    /// Ten of them in some three seconds.
    static func burst(on screen: CGSize, above: Double, luck: inout Luck) -> [Touch] {
        var time = 0.02
        return (0..<10).map { _ in
            func anywhere(from top: Double, to bottom: Double, _ luck: inout Luck) -> CGPoint {
                CGPoint(x: screen.width * luck.number(0.05, 0.95), y: screen.height * luck.number(top, bottom))
            }
            // Below that, a finger on its way up leaves the app.
            let lowest = 0.93
            let kind = luck.number(0, 100), place = anywhere(from: above, to: lowest, &luck)
            var touch: Touch
            switch kind {
            case ..<44:
                touch = Touch(from: place, lands: time, waits: luck.number(0.02, 0.12))
            case ..<74:
                // Where the big buttons are.
                touch = Touch(from: anywhere(from: 0.76, to: lowest, &luck), lands: time, waits: luck.number(0.02, 0.12))
            case ..<79:
                // The corners, with what closes and what explains.
                let left = luck.number(0, 1) < 0.5
                touch = Touch(from: CGPoint(x: screen.width * (left ? 0.09 : 0.91), y: screen.height * max(above, 0.085)), lands: time, waits: 0.05)
            case ..<93:
                touch = Touch(from: place, to: anywhere(from: above, to: lowest, &luck), lands: time, waits: 0.02, travels: luck.number(0.08, 0.35))
            default:
                // One that holds before it goes: it lifts tiles and lenses.
                touch = Touch(from: place, to: anywhere(from: above, to: lowest, &luck), lands: time, waits: luck.number(0.5, 0.8),
                              travels: luck.number(0.2, 0.6))
            }
            // Now and then, with another hand still there.
            time = luck.number(0, 1) < 0.2 ? time + 0.04 : touch.lifts + luck.number(0.03, 0.4)
            return touch
        }
    }

    #if canImport(ObjectiveC)
    /// The same, as XCTest writes it down.
    var path: AnyObject? {
        guard let blank = Runtime.blank("XCPointerEventPath"),
              let land = Runtime.method("initForTouchAtPoint:offset:", of: blank),
              let move = Runtime.method("moveToPoint:atOffset:", of: blank),
              let lift = Runtime.method("liftUpAtOffset:", of: blank) else { return nil }
        typealias Land = @convention(c) (AnyObject, Selector, CGPoint, Double) -> Unmanaged<AnyObject>
        typealias Move = @convention(c) (AnyObject, Selector, CGPoint, Double) -> Void
        typealias Lift = @convention(c) (AnyObject, Selector, Double) -> Void
        let finger = unsafeBitCast(land.code, to: Land.self)(blank, land.selector, from, lands).takeRetainedValue()
        if let to {
            for step in 1...8 {
                let share = Double(step) / 8
                let point = CGPoint(x: from.x + (to.x - from.x) * share, y: from.y + (to.y - from.y) * share)
                unsafeBitCast(move.code, to: Move.self)(finger, move.selector, point, lands + waits + travels * share)
            }
        }
        unsafeBitCast(lift.code, to: Lift.self)(finger, lift.selector, lifts)
        return finger
    }
    #endif
}

/// Chance that can be repeated: the same number to start with gives the same fingers.
private struct Luck {
    var state: UInt64

    mutating func number(_ low: Double, _ high: Double) -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        mixed ^= mixed >> 31
        return low + (high - low) * Double(mixed >> 11) / 9_007_199_254_740_992
    }
}
