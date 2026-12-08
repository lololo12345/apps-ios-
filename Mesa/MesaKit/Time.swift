import Foundation

/// Month grid for the calendar window and the `cal` command (weeks start on Monday, as in Spain).
enum MonthGrid {
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.locale = Locale(identifier: "es_ES")
        return c
    }

    /// 42 cells (6 weeks); nil = padding before the 1st or after the last day.
    static func days(for date: Date, calendar: Calendar = MonthGrid.calendar) -> [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: date),
              let count = calendar.range(of: .day, in: .month, for: date)?.count else { return [] }
        let weekday = calendar.component(.weekday, from: interval.start)      // 1 = Sunday
        let lead = (weekday - calendar.firstWeekday + 7) % 7
        var cells: [Date?] = Array(repeating: nil, count: lead)
        for d in 0..<count { cells.append(calendar.date(byAdding: .day, value: d, to: interval.start)) }
        while cells.count < 42 { cells.append(nil) }
        return cells
    }

    static let weekdaySymbols = ["L", "M", "X", "J", "V", "S", "D"]

    static func title(for date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "LLLL 'de' yyyy"
        return f.string(from: date).sentenceCased
    }

    static func text(for date: Date) -> [String] {
        let cal = calendar
        var lines = ["   " + title(for: date), weekdaySymbols.map { " \($0)" }.joined(separator: " ")]
        let cells = days(for: date, calendar: cal)
        for week in 0..<6 {
            let row = cells[(week * 7)..<(week * 7 + 7)]
            guard row.contains(where: { $0 != nil }) else { continue }
            lines.append(row.map { d in
                guard let d else { return "  " }
                return String(format: "%2d", cal.component(.day, from: d))
            }.joined(separator: " "))
        }
        return lines
    }
}

extension String {
    /// «domingo, 15 de noviembre» → «Domingo, 15 de noviembre» (never .capitalized).
    var sentenceCased: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}

/// Cities for the world clock.
struct WorldCity: Codable, Hashable, Identifiable, Sendable {
    let name: String
    let timeZone: String
    var id: String { name }

    static let catalog: [WorldCity] = [
        WorldCity(name: "Madrid", timeZone: "Europe/Madrid"),
        WorldCity(name: "Londres", timeZone: "Europe/London"),
        WorldCity(name: "Nueva York", timeZone: "America/New_York"),
        WorldCity(name: "Ciudad de México", timeZone: "America/Mexico_City"),
        WorldCity(name: "Buenos Aires", timeZone: "America/Argentina/Buenos_Aires"),
        WorldCity(name: "Bogotá", timeZone: "America/Bogota"),
        WorldCity(name: "Los Ángeles", timeZone: "America/Los_Angeles"),
        WorldCity(name: "Tokio", timeZone: "Asia/Tokyo"),
        WorldCity(name: "Sídney", timeZone: "Australia/Sydney"),
        WorldCity(name: "Dubái", timeZone: "Asia/Dubai"),
        WorldCity(name: "Canarias", timeZone: "Atlantic/Canary"),
        WorldCity(name: "París", timeZone: "Europe/Paris"),
    ]

    static let defaults = ["Madrid", "Nueva York", "Tokio", "Buenos Aires"]

    /// "+1 h", "−6 h" or "Misma hora" compared with `reference`.
    func offsetText(from reference: TimeZone = .current, at date: Date = .now) -> String {
        guard let tz = TimeZone(identifier: timeZone) else { return "" }
        let diff = Double(tz.secondsFromGMT(for: date) - reference.secondsFromGMT(for: date)) / 3600
        if diff == 0 { return "Misma hora" }
        let value = diff == diff.rounded() ? String(Int(abs(diff))) : String(format: "%.1f", abs(diff)).replacingOccurrences(of: ".", with: ",")
        return (diff > 0 ? "+" : "−") + value + " h"
    }

    func hourMinute(at date: Date = .now) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.timeZone = TimeZone(identifier: timeZone)
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }
}

/// Stopwatch with laps. Times are measured from `Date`s so it keeps running while the app is busy.
struct Stopwatch: Codable, Sendable {
    private(set) var startedAt: Date?
    private(set) var accumulated: TimeInterval = 0
    private(set) var laps: [TimeInterval] = []

    var isRunning: Bool { startedAt != nil }

    func elapsed(at now: Date = .now) -> TimeInterval {
        accumulated + (startedAt.map { now.timeIntervalSince($0) } ?? 0)
    }

    mutating func start(at now: Date = .now) { if startedAt == nil { startedAt = now } }

    mutating func stop(at now: Date = .now) {
        guard let s = startedAt else { return }
        accumulated += now.timeIntervalSince(s)
        startedAt = nil
    }

    mutating func lap(at now: Date = .now) {
        let total = elapsed(at: now)
        laps.insert(total - laps.reduce(0, +), at: 0)
    }

    mutating func reset() {
        startedAt = nil
        accumulated = 0
        laps = []
    }

    static func format(_ t: TimeInterval, hundredths: Bool = true) -> String {
        let total = max(0, t)
        let m = Int(total) / 60, s = Int(total) % 60, cs = Int((total - floor(total)) * 100)
        if m >= 60 { return String(format: "%d:%02d:%02d", m / 60, m % 60, s) }
        return hundredths ? String(format: "%02d:%02d,%02d", m, s, cs) : String(format: "%02d:%02d", m, s)
    }
}

/// Countdown timer; also drives the Pomodoro cycle (25 min work / 5 break, long break every 4).
struct Countdown: Codable, Sendable {
    var duration: TimeInterval = 300
    private(set) var endsAt: Date?
    private(set) var remainingWhenPaused: TimeInterval?

    var isRunning: Bool { endsAt != nil }
    var isPaused: Bool { remainingWhenPaused != nil }

    func remaining(at now: Date = .now) -> TimeInterval {
        if let e = endsAt { return max(0, e.timeIntervalSince(now)) }
        return remainingWhenPaused ?? duration
    }

    func progress(at now: Date = .now) -> Double {
        guard duration > 0 else { return 0 }
        return 1 - remaining(at: now) / duration
    }

    func isFinished(at now: Date = .now) -> Bool { endsAt.map { $0 <= now } ?? false }

    mutating func start(at now: Date = .now) {
        endsAt = now.addingTimeInterval(remainingWhenPaused ?? duration)
        remainingWhenPaused = nil
    }

    mutating func pause(at now: Date = .now) {
        guard endsAt != nil else { return }
        remainingWhenPaused = remaining(at: now)
        endsAt = nil
    }

    mutating func reset() {
        endsAt = nil
        remainingWhenPaused = nil
    }
}

struct Pomodoro: Codable, Sendable {
    enum Phase: String, Codable, Sendable {
        case focus, shortBreak, longBreak

        var title: String {
            switch self {
            case .focus: "Concentración"
            case .shortBreak: "Descanso"
            case .longBreak: "Descanso largo"
            }
        }

        var minutes: Double {
            switch self {
            case .focus: 25
            case .shortBreak: 5
            case .longBreak: 15
            }
        }
    }

    var phase: Phase = .focus
    var completedFocus = 0
    var timer = Countdown(duration: 25 * 60)

    /// Moves to the next phase; returns it so the desktop can announce it.
    @discardableResult
    mutating func advance() -> Phase {
        if phase == .focus {
            completedFocus += 1
            phase = completedFocus % 4 == 0 ? .longBreak : .shortBreak
        } else {
            phase = .focus
        }
        timer = Countdown(duration: phase.minutes * 60)
        return phase
    }
}
