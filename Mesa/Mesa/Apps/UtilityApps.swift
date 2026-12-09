import EventKit
import SwiftUI

// MARK: - Calculator

struct CalculatorWindow: View {
    @State private var scientific = false

    private let basic: [[String]] = [["AC", "±", "%", "÷"], ["7", "8", "9", "×"], ["4", "5", "6", "−"], ["1", "2", "3", "+"], ["0", ".", "⌫", "="]]
    private let science: [[String]] = [["sin", "cos", "tan", "("], ["ln", "log", "√", ")"], ["^", "!", "π", "e"]]

    var body: some View {
        let desk = Desk.shared
        let calc = desk.calculator
        VStack(spacing: 8) {
            HStack {
                DeskSegmented(id: "calc.mode", options: [(false, "Básica"), (true, "Científica")], selection: scientific) { v in
                    withAnimation(.spring(duration: 0.35)) { scientific = v }
                }
                .frame(width: 170)
                Spacer()
                if scientific {
                    DeskButton(id: "calc.angle", title: calc.degrees ? "DEG" : "RAD") { desk.calculator.degrees.toggle() }
                }
            }
            VStack(alignment: .trailing, spacing: 2) {
                Text(calc.history.first.map { "\($0.expression) =" } ?? " ")
                    .font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
                Text(display(calc))
                    .font(.system(size: 44, weight: .light, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("calc.display")
                Text(calc.preview.map { "= \($0)" } ?? " ").font(.system(size: 14)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, 6)
            if scientific {
                keypad(science, small: true).transition(.move(edge: .top).combined(with: .opacity))
            }
            keypad(basic, small: false)
            if !calc.history.isEmpty {
                DeskScroll(id: "calc.history") {
                    VStack(alignment: .trailing, spacing: 2) {
                        ForEach(calc.history.prefix(12)) { e in
                            HStack {
                                Text(e.expression).foregroundStyle(.secondary)
                                Spacer()
                                Text(e.result).fontWeight(.semibold)
                            }
                            .font(.system(size: 12))
                        }
                    }
                }
                .frame(maxHeight: 70)
            }
        }
        .padding(12)
    }

    private func display(_ c: CalculatorState) -> String {
        if c.input.isEmpty { return "0" }
        if c.justEvaluated { return c.history.first?.result ?? c.input }
        return c.input.replacingOccurrences(of: ".", with: ",")
    }

    private func keypad(_ rows: [[String]], small: Bool) -> some View {
        VStack(spacing: 6) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(row, id: \.self) { key in CalcKey(key: key, small: small) }
                }
            }
        }
    }
}

private struct CalcKey: View {
    let key: String
    let small: Bool

    var body: some View {
        let desk = Desk.shared
        let id = "calc.key.\(key)"
        let hovered = Hovering.isHovered(id, prefix: prefixFor())
        let op = ["÷", "×", "−", "+", "="].contains(key)
        let fn = ["AC", "±", "%", "⌫"].contains(key)
        Text(key)
            .font(.system(size: small ? 15 : 22, weight: op ? .semibold : .regular, design: .rounded))
            .foregroundStyle(op ? .white : .primary)
            .frame(maxWidth: .infinity)
            .frame(height: small ? 32 : 46)
            .background(Capsule().fill(op ? AnyShapeStyle(Color(hex: 0xFF9F0A)) : AnyShapeStyle(Color.primary.opacity(fn ? 0.22 : small ? 0.08 : 0.13))))
            .brightness(hovered ? 0.08 : 0)
            .scaleEffect(hovered ? 1.03 : 1)
            .animation(.snappy(duration: 0.12), value: hovered)
            .contentShape(Rectangle())
            .hit(id, click: { _ in desk.pressCalculatorKey(key) }, hover: true)
            .accessibilityElement()
            .accessibilityIdentifier(id)
            .accessibilityAddTraits(.isButton)
    }

    @Environment(\.hitPrefix) private var prefix
    private func prefixFor() -> String { prefix }
}

// MARK: - Clock

struct ClockWindow: View {
    let window: DesktopWindow
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 12) {
            DeskSegmented(id: "clock.tab", options: [(0, "Reloj mundial"), (1, "Cronómetro"), (2, "Temporizador"), (3, "Pomodoro")], selection: tab) { t in
                withAnimation(.smooth) { tab = t }
            }
            .frame(maxWidth: 480)
            Group {
                switch tab {
                case 0: WorldClockPane()
                case 1: StopwatchPane()
                case 2: TimerPane()
                default: PomodoroPane()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
        }
        .padding(14)
    }
}

private struct WorldClockPane: View {
    var body: some View {
        let desk = Desk.shared
        DeskScroll(id: "clock.world") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 16)], spacing: 16) {
                ForEach(desk.settings.worldCities, id: \.self) { name in
                    if let city = WorldCity.catalog.first(where: { $0.name == name }) {
                        VStack(spacing: 6) {
                            // Only the clock face ticks; the grid, its scroll and its click targets stay put.
                            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                                AnalogClock(date: ctx.date, timeZone: TimeZone(identifier: city.timeZone))
                            }
                            .frame(width: 96, height: 96)
                            Text(city.name).font(.system(size: 13, weight: .semibold))
                            TimelineView(ClockSchedule(seconds: false)) { ctx in
                                Text("\(city.hourMinute(at: ctx.date)) · \(city.offsetText(at: ctx.date))").font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                        }
                        .padding(10)
                        .hit("clock.city.\(name)", rightClick: {
                            [MenuEntry(title: "Quitar \(name)", symbol: "minus.circle", destructive: true) { desk.settings.worldCities.removeAll { $0 == name } }]
                        })
                    }
                }
                let missing = WorldCity.catalog.filter { !desk.settings.worldCities.contains($0.name) }
                if let next = missing.first {
                    VStack(spacing: 8) {
                        Image(systemName: "plus").font(.system(size: 26, weight: .semibold))
                            .frame(width: 96, height: 96)
                            .background(Circle().fill(Color.primary.opacity(0.07)))
                        Text("Añadir \(next.name)").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    .hit("clock.add", click: { _ in withAnimation(.snappy) { desk.settings.worldCities.append(next.name) } }, hover: true)
                }
            }
            .padding(4)
        }
    }
}

private struct StopwatchPane: View {
    var body: some View {
        let clock = Desk.shared.clock
        VStack(spacing: 14) {
            // 30 updates a second are plenty for hundredths (no one reads them faster).
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !clock.stopwatch.isRunning)) { ctx in
                Text(Stopwatch.format(clock.stopwatch.elapsed(at: ctx.date)))
                    .font(.system(size: 64, weight: .thin, design: .rounded))
                    .monospacedDigit()
            }
            HStack(spacing: 10) {
                DeskButton(id: "sw.lap", title: clock.stopwatch.isRunning ? "Vuelta" : "Reiniciar", enabled: clock.stopwatch.elapsed() > 0) {
                    if clock.stopwatch.isRunning { clock.stopwatch.lap() } else { clock.stopwatch.reset() }
                }
                DeskButton(id: "sw.start", title: clock.stopwatch.isRunning ? "Parar" : "Iniciar", tint: clock.stopwatch.isRunning ? .red : .green, prominent: true) {
                    if clock.stopwatch.isRunning { clock.stopwatch.stop() } else { clock.stopwatch.start() }
                }
            }
            DeskScroll(id: "sw.laps") {
                VStack(spacing: 4) {
                    ForEach(Array(clock.stopwatch.laps.enumerated()), id: \.offset) { i, lap in
                        HStack {
                            Text("Vuelta \(clock.stopwatch.laps.count - i)")
                            Spacer()
                            Text(Stopwatch.format(lap)).monospacedDigit()
                        }
                        .font(.system(size: 13))
                        .foregroundStyle(lap == clock.stopwatch.laps.min() && clock.stopwatch.laps.count > 1 ? .green : lap == clock.stopwatch.laps.max() && clock.stopwatch.laps.count > 1 ? .red : .primary)
                        Divider()
                    }
                }
                .frame(maxWidth: 320)
            }
        }
    }
}

private struct TimerPane: View {
    var body: some View {
        let clock = Desk.shared.clock
        VStack(spacing: 14) {
            // Only ticks while the countdown runs.
            TimelineView(.animation(minimumInterval: 0.25, paused: !clock.countdown.isRunning)) { ctx in
                ZStack {
                    Circle().stroke(Color.primary.opacity(0.1), lineWidth: 10)
                    Circle().trim(from: 0, to: 1 - clock.countdown.progress(at: ctx.date))
                        .stroke(Color.orange.gradient, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(Stopwatch.format(clock.countdown.remaining(at: ctx.date), hundredths: false))
                        .font(.system(size: 44, weight: .light, design: .rounded)).monospacedDigit()
                }
                .frame(width: 190, height: 190)
            }
            HStack(spacing: 8) {
                ForEach([1, 3, 5, 10, 15, 25], id: \.self) { m in
                    DeskButton(id: "timer.\(m)", title: "\(m) min", enabled: !clock.countdown.isRunning) {
                        clock.countdown = Countdown(duration: Double(m) * 60)
                    }
                }
            }
            HStack(spacing: 10) {
                DeskButton(id: "timer.reset", title: "Cancelar", enabled: clock.countdown.isRunning || clock.countdown.isPaused) { clock.countdown.reset() }
                DeskButton(id: "timer.start", title: clock.countdown.isRunning ? "Pausa" : clock.countdown.isPaused ? "Reanudar" : "Iniciar", tint: .orange, prominent: true) {
                    if clock.countdown.isRunning { clock.countdown.pause() } else { clock.countdown.start() }
                }
            }
        }
    }
}

private struct PomodoroPane: View {
    var body: some View {
        let clock = Desk.shared.clock
        let p = clock.pomodoro
        let tint: Color = p.phase == .focus ? .red : .green
        VStack(spacing: 14) {
            Text(p.phase.title).font(.system(size: 18, weight: .semibold)).foregroundStyle(tint)
            TimelineView(.animation(minimumInterval: 0.5, paused: !p.timer.isRunning)) { ctx in
                ZStack {
                    Circle().stroke(tint.opacity(0.15), lineWidth: 14)
                    Circle().trim(from: 0, to: p.timer.progress(at: ctx.date))
                        .stroke(tint.gradient, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack {
                        Text(Stopwatch.format(p.timer.remaining(at: ctx.date), hundredths: false))
                            .font(.system(size: 46, weight: .light, design: .rounded)).monospacedDigit()
                        Text("🍅 × \(p.completedFocus)").font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 210, height: 210)
            }
            HStack(spacing: 10) {
                DeskButton(id: "pomo.skip", title: "Saltar") { clock.pomodoro.advance() }
                DeskButton(id: "pomo.start", title: p.timer.isRunning ? "Pausa" : "Empezar", tint: tint, prominent: true) {
                    if clock.pomodoro.timer.isRunning { clock.pomodoro.timer.pause() } else { clock.pomodoro.timer.start() }
                }
            }
            Text("25 min de trabajo, 5 de descanso y uno largo cada 4. Te aviso con una notificación.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Calendar

@Observable
@MainActor
final class CalendarWindowModel {
    var month = Date()
    var selected = Date()
}

struct CalendarWindow: View {
    let window: DesktopWindow

    var body: some View {
        let desk = Desk.shared
        let m = desk.model(window.id) { CalendarWindowModel() }
        let cal = MonthGrid.calendar
        let cells = MonthGrid.days(for: m.month)
        HStack(spacing: 0) {
            VStack(spacing: 8) {
                HStack {
                    Text(MonthGrid.title(for: m.month)).font(.system(size: 20, weight: .bold))
                    Spacer()
                    DeskButton(id: "cal.prev", symbol: "chevron.left") { shift(m, -1) }
                    DeskButton(id: "cal.today", title: "Hoy") { withAnimation(.smooth) { m.month = .now; m.selected = .now } }
                    DeskButton(id: "cal.next", symbol: "chevron.right") { shift(m, 1) }
                }
                Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                    GridRow {
                        ForEach(MonthGrid.weekdaySymbols, id: \.self) { d in
                            Text(d).font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                        }
                    }
                    ForEach(0..<6, id: \.self) { week in
                        GridRow {
                            ForEach(0..<7, id: \.self) { d in
                                dayCell(cells[week * 7 + d], m: m, cal: cal, index: week * 7 + d)
                            }
                        }
                    }
                }
                if !desk.services.calendarAccess {
                    HStack {
                        Image(systemName: "calendar.badge.exclamationmark").foregroundStyle(.orange)
                        Text("Da permiso para ver tus eventos del iPhone.").font(.system(size: 12))
                        Spacer()
                        DeskButton(id: "cal.access", title: "Permitir", tint: AppID.calendar.tint, prominent: true) {
                            Task { await desk.services.requestCalendar() }
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.1)))
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 8) {
                Text(DeskDate.long(m.selected)).font(.system(size: 15, weight: .bold))
                let events = desk.services.events(on: m.selected)
                if events.isEmpty {
                    Text("Sin eventos").font(.system(size: 13)).foregroundStyle(.secondary)
                } else {
                    ForEach(events, id: \.eventIdentifier) { e in
                        HStack(alignment: .top, spacing: 8) {
                            RoundedRectangle(cornerRadius: 2).fill(Color(cgColor: e.calendar.cgColor)).frame(width: 4)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.title ?? "Evento").font(.system(size: 13, weight: .semibold))
                                Text(e.isAllDay ? "Todo el día" : "\(DeskDate.time(e.startDate)) – \(DeskDate.time(e.endDate))")
                                    .font(.system(size: 11)).foregroundStyle(.secondary)
                                if let loc = e.location, !loc.isEmpty { Text(loc).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
                            }
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                    }
                }
                Spacer()
            }
            .padding(14)
            .frame(width: 240)
            .frame(maxHeight: .infinity)
            .background(Color.primary.opacity(0.03))
        }
        .task { if desk.services.calendarAccess { desk.services.loadEvents(around: m.month) } }
    }

    private func shift(_ m: CalendarWindowModel, _ months: Int) {
        withAnimation(.smooth) {
            m.month = MonthGrid.calendar.date(byAdding: .month, value: months, to: m.month) ?? m.month
        }
        Desk.shared.services.loadEvents(around: m.month)
    }

    @ViewBuilder
    private func dayCell(_ date: Date?, m: CalendarWindowModel, cal: Calendar, index: Int) -> some View {
        if let date {
            let isToday = cal.isDateInToday(date)
            let isSelected = cal.isDate(date, inSameDayAs: m.selected)
            let hasEvents = !Desk.shared.services.events(on: date).isEmpty
            VStack(spacing: 3) {
                Text("\(cal.component(.day, from: date))")
                    .font(.system(size: 14, weight: isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? .white : .primary)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(isToday ? AppID.calendar.tint : .clear))
                Circle().fill(hasEvents ? AppID.calendar.tint : .clear).frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 8).fill(isSelected ? Color.primary.opacity(0.1) : .clear))
            .contentShape(Rectangle())
            .hit("cal.day.\(index)", click: { _ in m.selected = date }, hover: true)
        } else {
            Color.clear.frame(maxWidth: .infinity, minHeight: 44)
        }
    }
}

// MARK: - Weather

struct WeatherWindow: View {
    var body: some View {
        let desk = Desk.shared
        let s = desk.services
        Group {
            if let w = s.weather {
                let now = WeatherReport.describe(w.code)
                DeskScroll(id: "weather.scroll") {
                    VStack(spacing: 16) {
                        VStack(spacing: 2) {
                            Text(w.city).font(.system(size: 26, weight: .semibold))
                            Text("\(Int(w.temperature.rounded()))°").font(.system(size: 76, weight: .thin, design: .rounded))
                            Label(now.text, systemImage: now.symbol).symbolRenderingMode(.multicolor).font(.system(size: 16, weight: .medium))
                            Text("Sensación \(Int(w.apparent.rounded()))° · Viento \(Int(w.wind)) km/h · Humedad \(Int(w.humidity)) %")
                                .font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                        HStack(spacing: 14) {
                            ForEach(Array(w.hours.enumerated()), id: \.offset) { _, h in
                                VStack(spacing: 6) {
                                    Text(String(h.time.suffix(5).prefix(2)) + " h").font(.system(size: 11)).foregroundStyle(.secondary)
                                    Image(systemName: WeatherReport.describe(h.code).symbol).symbolRenderingMode(.multicolor).font(.system(size: 18))
                                    Text("\(Int(h.temperature.rounded()))°").font(.system(size: 13, weight: .semibold))
                                }
                            }
                        }
                        .padding(12)
                        .deskGlass(16, tint: AppID.weather.tint)
                        VStack(spacing: 6) {
                            ForEach(Array(w.days.enumerated()), id: \.offset) { i, d in
                                HStack {
                                    Text(dayName(d.date, index: i)).font(.system(size: 13, weight: .medium)).frame(width: 90, alignment: .leading)
                                    Image(systemName: WeatherReport.describe(d.code).symbol).symbolRenderingMode(.multicolor).frame(width: 30)
                                    Text("\(Int(d.low))°").foregroundStyle(.secondary).frame(width: 36)
                                    TemperatureBar(low: d.low, high: d.high, min: w.days.map(\.low).min() ?? 0, max: w.days.map(\.high).max() ?? 30)
                                    Text("\(Int(d.high))°").frame(width: 36)
                                }
                                .font(.system(size: 13))
                            }
                        }
                        .padding(12)
                        .deskGlass(16, tint: AppID.weather.tint)
                        HStack {
                            Text("Datos: Open-Meteo").font(.system(size: 11)).foregroundStyle(.secondary)
                            Spacer()
                            DeskButton(id: "weather.refresh", symbol: "arrow.clockwise", title: "Actualizar") {
                                Task { await s.loadWeather(city: desk.settings.weatherCity) }
                            }
                        }
                    }
                    .padding(18)
                }
            } else if let error = s.weatherError {
                DeskEmpty(symbol: "wifi.exclamationmark", title: "Sin datos", message: error)
            } else {
                ProgressView("Cargando el tiempo…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(LinearGradient(colors: [Color(hex32: 0x2563EB).opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
        .task { if s.weather == nil || s.weather?.city != desk.settings.weatherCity { await s.loadWeather(city: desk.settings.weatherCity) } }
    }

    private func dayName(_ iso: String, index: Int) -> String {
        if index == 0 { return "Hoy" }
        guard let d = DateFormats.date(iso, "yyyy-MM-dd") else { return iso }
        return DateFormats.string(d, "EEEE").sentenceCased
    }
}

private struct TemperatureBar: View {
    let low: Double, high: Double, min: Double, max: Double

    var body: some View {
        GeometryReader { geo in
            let span = Swift.max(1, max - min)
            let x0 = (low - min) / span * geo.size.width
            let x1 = (high - min) / span * geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.1))
                Capsule().fill(LinearGradient(colors: [.cyan, .yellow, .orange], startPoint: .leading, endPoint: .trailing))
                    .frame(width: Swift.max(6, x1 - x0))
                    .offset(x: x0)
            }
        }
        .frame(height: 5)
    }
}
