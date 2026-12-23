import XCTest

/// A test that says why, when the app closes by itself in the middle of it. Of a run on GitHub nothing is left but what its tests say, and all that
/// Xcode says is that the app «is not running».
class WatchedTestCase: XCTestCase {
    private var hasSaidWhy = false

    override func record(_ issue: XCTIssue) {
        if !hasSaidWhy, Thread.isMainThread {
            // The first thing to fail may come before anybody knows that the app is gone: it looks each time, until it finds something.
            let isGone = MainActor.assumeIsolated { XCUIApplication().state == .notRunning }
            if let why = CrashReport.latest(since: testRun?.startDate ?? .distantPast, isGone: isGone) {
                hasSaidWhy = true
                print("== Por qué se ha cerrado ==\n\(why)\n== Hasta aquí ==")
                let attachment = XCTAttachment(string: why)
                attachment.name = "por-que-se-ha-cerrado"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
        }
        super.record(issue)
    }
}

/// What the Mac writes down about an app that closes by itself, in its essentials. An app of the simulator is one more program of the Mac, and so
/// is this test: it sees its disk.
private enum CrashReport {
    static func latest(since start: Date, isGone: Bool) -> String? {
        let folder = URL(fileURLWithPath: home).appendingPathComponent("Library/Logs/DiagnosticReports")
        // It takes a few seconds to get there.
        for _ in 0..<(isGone ? 12 : 1) {
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            for file in files where file.lastPathComponent.hasPrefix("Ronda-") && file.pathExtension == "ips" {
                guard let written = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, written > start,
                      let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
                return digest(of: text)
            }
            if isGone { Thread.sleep(forTimeInterval: 1) }
        }
        return isGone ? "El Mac no ha escrito nada en \(folder.path)." : nil
    }

    /// The home of whoever is using the Mac, and not that of this simulated phone, which is somewhere inside it.
    private static var home: String {
        ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] ?? NSHomeDirectory().components(separatedBy: "/Library/Developer/CoreSimulator")[0]
    }

    /// What went wrong, and what the thread it went wrong in was doing.
    private static func digest(of report: String) -> String {
        // A first line about the app, and then everything else.
        let body = report.drop { $0 != "\n" }
        guard let all = (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any] else { return String(report.prefix(8000)) }
        let images = (all["usedImages"] as? [[String: Any]] ?? []).map { $0["name"] as? String ?? "?" }
        func lines(_ frames: Any?) -> [String] {
            (frames as? [[String: Any]] ?? []).prefix(80).map { frame in
                let index = frame["imageIndex"] as? Int ?? -1
                let place = frame["symbol"] as? String ?? "+\(frame["imageOffset"] as? Int ?? 0)"
                let line = (frame["sourceLine"] as? Int).map { ":\($0)" } ?? ""
                return "  \(images.indices.contains(index) ? images[index] : "?")  \(place)\(line)"
            }
        }
        var digest = ["exception", "termination", "asi", "ktriageinfo"].compactMap { key in all[key].map { "\(key): \($0)" } }
        if let thrown = all["lastExceptionBacktrace"] { digest += ["lanzada en:"] + lines(thrown) }
        let threads = all["threads"] as? [[String: Any]] ?? [], fallen = all["faultingThread"] as? Int ?? 0
        if threads.indices.contains(fallen) { digest += ["hilo \(fallen):"] + lines(threads[fallen]["frames"]) }
        return digest.joined(separator: "\n")
    }
}
