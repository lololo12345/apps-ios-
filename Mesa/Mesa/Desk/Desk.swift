import AudioToolbox
import SwiftUI
import UIKit

/// Panels and full-screen layers drawn over the desktop.
enum DeskOverlay: Equatable {
    case launcher, spotlight, missionControl, controlCenter, notificationCenter, shortcuts, about, wallpaperPicker
}

/// Where typed text goes.
enum FocusTarget: Equatable {
    case spotlight
    case noteBody(UUID)
    case noteSearch
    case browserAddress(UUID)
    case webPage(UUID)
    case terminal(UUID)
    case reminderNew
    case rename(UUID)
    case slideTitle
    case slideBullets
    case quickNote
    case textDoc(UUID)
    case mapSearch(UUID)
    case sheetCell(UUID)
    case contactSearch(UUID)
    case radioSearch(UUID)
    case computerName
}

struct ContextMenuState: Equatable {
    let location: CGPoint
    let entries: [MenuEntry]
    let id = UUID()

    static func == (a: ContextMenuState, b: ContextMenuState) -> Bool { a.id == b.id }
}

/// The whole desktop: windows, apps' data, settings, pointer input and keyboard routing.
/// One instance, shared by the iPhone (controller) and the external display (desktop).
@Observable
@MainActor
final class Desk {
    static let shared = Desk()

    // MARK: Saved state

    var wm = WindowManager() {
        didSet {
            let next = WindowSummary(wm)
            if next.windowCount < windows.windowCount { releaseClosedWindows() }
            if next != windows { windows = next }
        }
    }
    /// Read this (not `wm`) from views that don't move with the windows: it stays the same during a drag.
    private(set) var windows = WindowSummary()
    var settings = DeskSettings() { didSet { applyTrackpadSettings() } }
    var notes: [Note] = Note.samples
    var reminders: [Reminder] = Reminder.samples
    var items: [DesktopItem] = []
    var deck = SlideDeck.sample
    var bookmarks: [Bookmark] = Bookmark.defaults
    var history: [HistoryEntry] = []
    var calculator = CalculatorState()
    var bestScores: [String: Int] = [:]
    var quickNote = ""
    var strokes: [Stroke] = []

    // MARK: Live state

    /// Size of the desktop canvas in points.
    private(set) var size = CGSize(width: 1280, height: 720)
    var externalConnected = false {
        didSet { if externalConnected != oldValue { updateIdleTimer() } }
    }
    var externalName = ""
    var previewOpen = false {
        didSet { if previewOpen != oldValue { updateIdleTimer() } }
    }

    /// While the desktop is on screen the iPhone must not lock by itself: watching a video or reading on
    /// the monitor without touching the phone would otherwise send Mesa to the background after a minute
    /// or two, and the monitor would freeze. Back to normal as soon as the monitor and the preview close.
    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = externalConnected || previewOpen
    }
    var overlay: DeskOverlay?
    var contextMenu: ContextMenuState?
    /// Index of the open menu-bar menu (-1 = the Mesa menu).
    var openMenu: Int?
    var switcherIndex: Int?
    var focus: FocusTarget?
    var selectAllPending = false
    var searchText = "" {
        didSet { if searchText != oldValue, spotlightIndex != 0 { spotlightIndex = 0 } }
    }
    /// Result picked with ↑/↓ in Spotlight (↩ opens it).
    var spotlightIndex = 0
    var notifications: [DesktopNotification] = []
    var banner: DesktopNotification?
    var snapPreview: SnapZone?
    var selection: Set<UUID> = []
    var rubberBand: CGRect?
    var locked = false
    var screenshotFlash = false
    /// File shown in the Vista rápida panel (space bar on a selected desktop file).
    var quickLookFile: String?
    var renameText = ""
    var draggingItem: UUID?
    var dockHidden = false
    /// The menu bar slides away when «Ocultar la barra de menús» is on and the pointer is not near it.
    var menuBarHidden = false
    /// Where the pointer is along the Dock while it is near it (nil = far away): drives the magnification.
    var dockFocus: Double?
    struct ClickRipple: Identifiable { let id = UUID(); let point: CGPoint }
    /// Rings drawn where the user clicked («Mostrar los clics»).
    var clickRipples: [ClickRipple] = []

    func showClick(at p: CGPoint) {
        guard settings.showClicks else { return }
        let r = ClickRipple(point: p)
        clickRipples.append(r)
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            self?.clickRipples.removeAll { $0.id == r.id }
        }
    }
    /// The pointer grows for a moment after a shake (to find it on a big screen).
    var pointerBoost = false
    /// Window being dragged and the desktop it would land on in Mission Control.
    var missionDragTarget: Int?
    var reminderDraft = ""
    var noteSearch = ""
    var spaceSwitchDirection: Edge = .trailing

    @ObservationIgnored let hits = HitRegistry()
    @ObservationIgnored let pointer = PointerState()
    @ObservationIgnored let hover = HoverFlags()
    @ObservationIgnored var appStates: [UUID: AnyObject] = [:]
    @ObservationIgnored var routerStorage: InputRouter?
    @ObservationIgnored var booted = false
    @ObservationIgnored private(set) var trackpad = TrackpadMath()
    @ObservationIgnored private var lastSaved: Data?
    @ObservationIgnored private var saving = false
    @ObservationIgnored private var lastActivity = Date()
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults
    let clock = ClockModel()
    let services = DeskServices()

    private static let saveKey = "mesa.desk.snapshot"

    init(defaults: UserDefaults = LaunchOptions.defaults) {
        self.defaults = defaults
        if !LaunchOptions.isUITesting, let data = defaults.data(forKey: Self.saveKey), let snap = DeskSnapshot.decode(data) {
            apply(snap)
            lastSaved = data
        } else {
            quickNote = DeskSnapshot().quickNote
        }
        applyTrackpadSettings()
        if items.isEmpty { items = DeskSnapshot.starterItems(in: iconArea) }
        if !settings.restoreSession { wm.closeAll() }
        windows = WindowSummary(wm)
        watchPowerState()
        startTicker()
    }

    // MARK: Geometry

    static let menuBarHeight: CGFloat = 28

    var dockThickness: CGFloat { settings.dockIconSize + 22 }

    /// Space windows may use: the screen minus the menu bar and the dock.
    var usableArea: DRect {
        let top = Double(Self.menuBarHeight)
        let dock = settings.dockAutoHide ? 6 : Double(dockThickness) + 10
        var r = DRect(x: 0, y: top, width: size.width, height: size.height - top)
        switch settings.dockEdge {
        case .bottom: r.height -= dock
        case .left: r.x += dock; r.width -= dock
        case .right: r.width -= dock
        }
        return r
    }

    /// Where desktop icons live (they fill columns from the right; widgets sit on the left).
    var iconArea: DRect {
        let a = usableArea
        return DRect(x: a.x + 8, y: a.y + 8, width: a.width - 16, height: a.height - 16)
    }

    func setSize(_ new: CGSize) {
        guard new.width > 100, new.height > 100, abs(new.width - size.width) > 0.5 || abs(new.height - size.height) > 0.5 else { return }
        size = new
        wm.area = usableArea
        wm.fitAll()
        pointer.location = CGPoint(x: min(pointer.location.x, new.width - 1), y: min(pointer.location.y, new.height - 1))
        for i in items.indices where !DRect(x: 0, y: 0, width: new.width, height: new.height).contains(items[i].position) {
            items[i].position = IconGrid.snap(items[i].position, in: iconArea, taken: items.map(\.position))
        }
    }

    private func applyTrackpadSettings() {
        trackpad.speed = settings.trackpadSpeed
        trackpad.acceleration = settings.trackpadAcceleration
        trackpad.naturalScroll = settings.naturalScroll
        // Only when it really moved (Dock size/edge, menu bar): writing `wm` redraws every window, and this runs
        // on every settings change — dozens of times a second while a slider is dragged.
        let area = usableArea
        if wm.area != area { wm.area = area }
    }

    /// The iPhone's Low Power Mode, kept up to date (Ajustes → Cristal → Ahorro de energía → Automático).
    var systemLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @ObservationIgnored private var powerObserver: NSObjectProtocol?
    @ObservationIgnored private var wallpaperSlot: Int?

    /// Whether the desktop runs light: no live blur, quick fades instead of motion, no Dock magnification.
    /// In «Automático» it also kicks in while the iPhone is hot (long sessions on a monitor, charging, summer):
    /// lighter drawing lets it cool down instead of the system throttling everything.
    var savesPower: Bool {
        settings.savesPower(systemLowPower: systemLowPower || services.thermal == .serious || services.thermal == .critical)
    }

    /// Animations are shortened to quick fades when the user asked for less motion or to save power.
    var calmMotion: Bool { settings.reduceMotion || savesPower }

    private func watchPowerState() {
        powerObserver = NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { _ in
            let low = ProcessInfo.processInfo.isLowPowerModeEnabled
            Task { @MainActor in
                let desk = Desk.shared
                if desk.systemLowPower != low { desk.systemLowPower = low }
            }
        }
    }

    /// «Cambiar el fondo»: steps to the next preset when the hour (or day) changes; never replaces a photo.
    private func rotateWallpaperIfNeeded() {
        let slot = settings.wallpaperRotation.slot(for: Date())
        defer { wallpaperSlot = slot }
        guard let slot, let previous = wallpaperSlot, previous != slot, settings.wallpaperFile == nil else { return }
        withAnimation(.smooth(duration: 1.2)) {
            settings.wallpaper = WallpaperRotation.next(after: settings.wallpaper, count: Wallpaper.presets.count)
        }
    }

    // MARK: Persistence

    var snapshot: DeskSnapshot {
        var s = DeskSnapshot()
        s.windows = wm
        s.settings = settings
        s.notes = notes
        s.reminders = reminders
        s.items = items
        s.deck = deck
        s.bookmarks = bookmarks
        s.history = Array(history.prefix(200))
        s.calculator = calculator
        s.bestScores = bestScores
        s.quickNote = quickNote
        s.strokes = strokes
        return s
    }

    private func apply(_ s: DeskSnapshot) {
        wm = s.windows
        settings = s.settings
        notes = s.notes
        reminders = s.reminders
        items = s.items
        deck = s.deck
        bookmarks = s.bookmarks
        history = s.history
        calculator = s.calculator
        bestScores = s.bestScores
        quickNote = s.quickNote
        strokes = s.strokes
    }

    /// The periodic save: the snapshot is taken here (cheap) and turned into data off the main thread,
    /// so the desktop never stutters while saving. Skipped while something is being dragged.
    private func saveInBackground() {
        guard !LaunchOptions.isUITesting, !pointer.pressed, !saving else { return }
        saving = true
        let snap = snapshot
        Task.detached(priority: .utility) {
            let data = DeskSnapshot.encode(snap)
            await MainActor.run {
                let desk = Desk.shared
                desk.saving = false
                guard let data, data != desk.lastSaved else { return }
                desk.defaults.set(data, forKey: Self.saveKey)
                desk.lastSaved = data
            }
        }
    }

    func save() {
        // Open documents with changes still waiting for their autosave are written now (the app may be leaving).
        for state in appStates.values {
            if let doc = state as? TextDocModel, doc.dirty { doc.save() }
            if let sheet = state as? SheetModel, sheet.dirty { sheet.save() }
        }
        guard !LaunchOptions.isUITesting, let data = DeskSnapshot.encode(snapshot), data != lastSaved else { return }
        defaults.set(data, forKey: Self.saveKey)
        lastSaved = data
    }

    /// Back to a clean desktop (Ajustes → Restablecer).
    func resetEverything() {
        apply(DeskSnapshot())
        wm.area = usableArea
        items = DeskSnapshot.starterItems(in: iconArea)
        appStates = [:]
        overlay = nil
        notify(.settings, "Escritorio restablecido", "Todo vuelve a estar como el primer día.")
        save()
    }

    // MARK: Ticker (timers, screen saver, autosave)

    private func startTicker() {
        ticker = Task { [weak self] in
            var beats = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self else { return }
                beats += 1
                self.tick(beats: beats)
            }
        }
    }

    private func tick(beats: Int) {
        clock.checkTimers { title, body in self.notify(.clock, title, body) }
        if settings.screenSaverMinutes > 0, !locked, !LaunchOptions.isUITesting,
           Date().timeIntervalSince(lastActivity) > Double(settings.screenSaverMinutes) * 60, externalConnected || previewOpen {
            withAnimation(.smooth(duration: 0.8)) { locked = true }
        }
        if pointer.visible, Date().timeIntervalSince(pointer.lastMove) > 6, !LaunchOptions.isUITesting {
            pointer.visible = false
        }
        if beats % 20 == 0 { saveInBackground() }
        if beats % 60 == 0 { rotateWallpaperIfNeeded() }
    }

    func noteActivity() {
        lastActivity = Date()
        if locked { withAnimation(.smooth(duration: 0.4)) { locked = false } }
    }

    // MARK: Notifications

    func notify(_ app: AppID, _ title: String, _ body: String) {
        let n = DesktopNotification(app: app, title: title, body: body)
        notifications.insert(n, at: 0)
        if notifications.count > 30 { notifications.removeLast() }
        guard !settings.focusMode, settings.showBanners else { return }
        withAnimation(.spring(duration: 0.45, bounce: 0.2)) { banner = n }
        playSound(.notification)
        let seconds = settings.bannerSeconds
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, self.banner?.id == n.id else { return }
            withAnimation(.smooth(duration: 0.35)) { self.banner = nil }
        }
    }

    // MARK: Windows and apps

    var focusedWindow: DesktopWindow? { wm.focused }
    var frontApp: AppID? { overlay == nil ? windows.focusedApp : nil }

    @discardableResult
    func open(_ app: AppID, document: String? = nil, title: String? = nil) -> UUID {
        var id = UUID()
        withAnimation(.spring(duration: 0.4, bounce: 0.18)) {
            overlay = nil
            id = wm.open(app, title: title, document: document, placement: settings.windowPlacement,
                         near: DPoint(x: pointer.location.x, y: pointer.location.y))
        }
        focus = nil
        return id
    }

    func activate(_ app: AppID) {
        withAnimation(.spring(duration: 0.35, bounce: 0.15)) {
            overlay = nil
            wm.activate(app)
        }
    }

    /// Windows can also go away through «Salir», «Cerrar todas» or a reset: whatever closed them, their
    /// documents are saved, their state (web pages, players, maps…) is freed and the radio stops.
    private func releaseClosedWindows() {
        let open = Set(wm.windows.map(\.id))
        for id in appStates.keys where !open.contains(id) {
            if let doc = appStates[id] as? TextDocModel, doc.dirty { doc.save() }
            if let sheet = appStates[id] as? SheetModel, sheet.dirty { sheet.save() }
            appStates[id] = nil
        }
        if !wm.windows.contains(where: { $0.app == .radio }), RadioPlayer.shared.current != nil {
            RadioPlayer.shared.close()
        }
        if !wm.windows.contains(where: { $0.app == .video }), services.videoPlayer != nil {
            services.stopVideo()
        }
        // No microphone left on (or a note playing) with nothing on screen: the recording is saved to Archivos.
        if !wm.windows.contains(where: { $0.app == .recorder }) {
            let recorder = RecorderModel.shared
            if recorder.recording { recorder.stop() }
            if recorder.playing != nil { recorder.stopPlayback() }
        }
    }

    func close(_ id: UUID) {
        if wm.windows.first(where: { $0.id == id })?.app == .radio,
           !wm.windows.contains(where: { $0.id != id && $0.app == .radio }) {
            RadioPlayer.shared.close()
        }
        withAnimation(.smooth(duration: 0.25)) {
            wm.close(id)
        }
        if let doc = appStates[id] as? TextDocModel, doc.dirty { doc.save() }
        if let sheet = appStates[id] as? SheetModel, sheet.dirty { sheet.save() }
        appStates[id] = nil
        if case .browserAddress(let w) = focus, w == id { focus = nil }
        if case .textDoc(let w) = focus, w == id { focus = nil }
        if case .mapSearch(let w) = focus, w == id { focus = nil }
        if case .sheetCell(let w) = focus, w == id { focus = nil }
        if case .contactSearch(let w) = focus, w == id { focus = nil }
        if case .radioSearch(let w) = focus, w == id { focus = nil }
        if case .terminal(let w) = focus, w == id { focus = nil }
        if case .webPage(let w) = focus, w == id { focus = nil }
    }

    func minimize(_ id: UUID) {
        withAnimation(.spring(duration: 0.45, bounce: 0.1)) { wm.minimize(id) }
    }

    func focusWindow(_ id: UUID) {
        guard wm.focused?.id != id else { return }
        withAnimation(.snappy(duration: 0.2)) { wm.focus(id) }
    }

    func openNote(_ id: UUID) {
        let w = open(.notes)
        notesModel(for: w).selected = id
    }

    // MARK: Smooth zoom / snap / full screen

    /// Old frames of windows that just changed size, drawn as a transform that springs back to identity.
    var morphs: [UUID: CGRect] = [:]

    private func drawnFrame(_ w: DesktopWindow) -> CGRect {
        w.fullScreen ? CGRect(origin: .zero, size: size) : CGRect(x: w.frame.x, y: w.frame.y, width: w.frame.width, height: w.frame.height)
    }

    /// Applies a frame change (zoom, snap, full screen, tiling) so it animates as smoothly as on a Mac: the new
    /// layout happens once, then each changed window glides from its old place with a spring.
    func reframe(_ change: () -> Void) {
        let before = Dictionary(uniqueKeysWithValues: wm.visible.map { ($0.id, drawnFrame($0)) })
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { change() }
        guard !calmMotion else { return }
        var moved: [UUID: CGRect] = [:]
        for w in wm.visible {
            if let old = before[w.id], old != drawnFrame(w) { moved[w.id] = old }
        }
        guard !moved.isEmpty else { return }
        withTransaction(t) { morphs = moved }
        // Next run-loop turn, once the «from» state is on screen.
        DispatchQueue.main.async {
            withAnimation(.spring(duration: 0.42, bounce: 0.14)) { Desk.shared.morphs = [:] }
        }
    }

    func openURL(_ text: String) {
        let w = open(.browser)
        browserModel(for: w).load(text)
    }

    /// A web app (WhatsApp Web, Instagram…) in its own browser window on the desktop. If one is already open,
    /// it is brought to the front instead of loading the site a second time.
    func openWebApp(_ id: String) {
        guard let app = webApp(id) else { return }
        closeOverlays()
        if let existing = wm.windows.first(where: { $0.app == .browser && $0.document == "webapp:\(id)" }) {
            focusWindow(existing.id)
            return
        }
        let w = open(.browser, document: "webapp:\(id)", title: app.name)
        browserModel(for: w).load(app.url)
    }

    /// A catalogue web app or one the person added.
    func webApp(_ id: String) -> WebApp? { WebApp.named(id, custom: settings.customWebApps) }

    var spotlightResults: [SearchResult] {
        Spotlight.results(for: searchText, notes: notes, customWebApps: settings.customWebApps)
    }

    /// Adds an app or site of the person's own (Inicio → Añadir app). Returns nil when the address is not usable.
    @discardableResult
    func addCustomWebApp(name: String, address: String, scheme: String) -> WebApp? {
        guard let app = WebApp.custom(name: name, address: address, scheme: scheme) else { return nil }
        withAnimation(.smooth) {
            settings.customWebApps.removeAll { $0.id == app.id }
            settings.customWebApps.append(app)
        }
        notify(.browser, "\(app.name) añadida", "Está en Todas las apps → Internet y en Inicio del iPhone.")
        return app
    }

    /// Removes one of the person's own apps, and its shortcut on the desktop if it had one.
    func removeCustomWebApp(_ id: String) {
        let url = webApp(id)?.url
        withAnimation(.smooth) {
            settings.customWebApps.removeAll { $0.id == id }
            items.removeAll { item in
                if case .url(let u) = item.kind, let url { return u == url }
                return false
            }
        }
    }

    /// The real iPhone app. iOS then shows it on the monitor by mirroring the iPhone; coming back to Mesa
    /// brings the desktop back.
    func openOnPhone(_ id: String) {
        guard let app = webApp(id) else { return }
        guard let scheme = app.scheme, let url = URL(string: scheme) else {
            notify(.browser, app.name, "No tiene app para abrir: se abre la versión web.")
            openWebApp(id)
            return
        }
        UIApplication.shared.open(url) { ok in
            Task { @MainActor in
                if !ok {
                    Desk.shared.notify(.browser, "\(app.name) no está instalada", "Se abre la versión web en una ventana.")
                    Desk.shared.openWebApp(id)
                }
            }
        }
    }

    /// Puts a web app on the desktop as a shortcut icon.
    // MARK: Apps of the iPhone

    /// The apps installed on the iPhone (loaded the first time they are shown).
    private(set) var phoneApps: [PhoneApp] = []
    /// True when iOS shared the real list; false when it is Mesa's catalogue of known apps.
    private(set) var phoneAppsAreReal = false
    private var phoneAppsLoaded = false

    func loadPhoneApps() {
        guard !phoneAppsLoaded else { return }
        phoneAppsLoaded = true
        let own = Bundle.main.bundleIdentifier ?? ""
        let real = SystemApps.installed()
        if !real.isEmpty {
            phoneApps = PhoneApp.arrange(real, excluding: own)
            phoneAppsAreReal = true
        } else {
            phoneApps = PhoneApp.arrange(PhoneApp.catalog.filter { SystemApps.isInstalled($0.id) ?? true }, excluding: own)
        }
    }

    func phoneApp(_ id: String) -> PhoneApp? { phoneApps.first { $0.id == id } ?? PhoneApp.known(id) }

    /// Opens the real app on the iPhone. While Mesa is in the background iOS duplicates the screen, so the
    /// app fills the monitor; coming back to Mesa brings the desktop back.
    func openPhoneApp(_ id: String) {
        closeOverlays()
        let app = phoneApp(id)
        if SystemApps.open(id) { return }
        if let scheme = app?.scheme, let url = URL(string: scheme) {
            UIApplication.shared.open(url) { ok in
                Task { @MainActor in
                    if !ok { Desk.shared.notify(.settings, "No se ha podido abrir \(app?.name ?? "la app")", "Ábrela desde el iPhone: el monitor la mostrará.") }
                }
            }
            return
        }
        notify(.settings, "No se ha podido abrir \(app?.name ?? "la app")", "Ábrela desde el iPhone: el monitor la mostrará.")
    }

    func pinWebAppToDesktop(_ id: String) {
        guard let app = webApp(id) else { return }
        let spot = IconGrid.snap(DPoint(x: size.width - 60, y: 80), in: iconArea, taken: items.filter { !$0.trashed }.map(\.position))
        withAnimation(.spring(duration: 0.35)) {
            items.append(DesktopItem(name: app.name, kind: .url(app.url), position: spot))
        }
    }

    func goToSpace(_ index: Int) {
        spaceSwitchDirection = index > wm.space ? .trailing : .leading
        withAnimation(.spring(duration: 0.5, bounce: 0.1)) { wm.goToSpace(index) }
    }

    // MARK: Per-window app models

    func model<T: AnyObject>(_ id: UUID, make: () -> T) -> T {
        if let existing = appStates[id] as? T { return existing }
        let new = make()
        appStates[id] = new
        return new
    }

    func browserModel(for id: UUID) -> BrowserModel { model(id) { BrowserModel(windowID: id) } }
    func notesModel(for id: UUID) -> NotesWindowModel { model(id) { NotesWindowModel() } }
    func terminalModel(for id: UUID) -> TerminalModel { model(id) { TerminalModel() } }
    func textDocModel(for id: UUID) -> TextDocModel { model(id) { TextDocModel(windowID: id) } }
    func viewerModel(for id: UUID) -> ViewerModel { model(id) { ViewerModel(windowID: id) } }
    func mapsModel(for id: UUID) -> MapsModel { model(id) { MapsModel() } }
    func sheetModel(for id: UUID) -> SheetModel { model(id) { SheetModel(windowID: id) } }
    func contactsModel(for id: UUID) -> ContactsModel { model(id) { ContactsModel() } }
    func radioModel(for id: UUID) -> RadioModel { model(id) { RadioModel() } }

    // MARK: Actions (menus, shortcuts, iPhone buttons, terminal)

    func perform(_ action: DesktopAction) {
        noteActivity()
        let front = wm.focused
        switch action {
        case .newWindow: open(front?.app ?? .browser)
        case .closeWindow:
            if overlay != nil { closeOverlays() } else if let w = front { close(w.id) }
        case .quitApp:
            if let app = front?.app {
                withAnimation(.smooth(duration: 0.25)) { wm.quit(app) }
            }
        case .minimize: if let w = front { minimize(w.id) }
        case .toggleMaximize: if let w = front { reframe { wm.toggleZoom(w.id) } }
        case .fullScreen: if let w = front { reframe { wm.toggleFullScreen(w.id) } }
        case .snapLeft: snapFront(.left)
        case .snapRight: snapFront(.right)
        case .snapTop: snapFront(.top)
        case .snapBottom: snapFront(.bottom)
        case .tileAll: reframe { wm.tile(.auto) }
        case .centerWindow: if let w = front { withAnimation(.spring(duration: 0.35)) { wm.center(w.id) } }
        case .missionControl: toggle(.missionControl)
        case .launcher: toggle(.launcher)
        case .spotlight:
            toggle(.spotlight)
            if overlay == .spotlight { searchText = ""; focus = .spotlight }
        case .switchApp: advanceSwitcher(by: 1)
        case .switchAppBack: advanceSwitcher(by: -1)
        case .nextSpace: goToSpace(wm.space + 1)
        case .previousSpace: goToSpace(wm.space - 1)
        case .showDesktop: withAnimation(.spring(duration: 0.45, bounce: 0.1)) { wm.toggleShowDesktop() }
        case .notificationCenter: toggle(.notificationCenter)
        case .controlCenter: toggle(.controlCenter)
        case .undo: undo()
        case .copy: copy()
        case .paste: paste()
        case .selectAll: selectAllPending = focus != nil
        case .back:
            if let w = front, w.app == .browser { browserModel(for: w.id).goBack() }
            if let w = front, w.app == .preview { viewerModel(for: w.id).step(-1) }
        case .forward:
            if let w = front, w.app == .browser { browserModel(for: w.id).goForward() }
            if let w = front, w.app == .preview { viewerModel(for: w.id).step(1) }
        case .zoomIn, .zoomOut, .actualSize:
            guard let w = front else { break }
            switch w.app {
            case .textEdit:
                let m = textDocModel(for: w.id)
                if action == .zoomIn { m.bigger() } else if action == .zoomOut { m.smaller() } else { withAnimation(.snappy) { m.fontSize = 16 } }
            case .preview:
                let m = viewerModel(for: w.id)
                if action == .zoomIn { m.zoomIn() } else if action == .zoomOut { m.zoomOut() } else { m.actualSize() }
            case .maps:
                let m = mapsModel(for: w.id)
                if action == .zoomIn { m.zoom(0.5) } else if action == .zoomOut { m.zoom(2) }
            default: break
            }
        case .rotate: if let w = front, w.app == .preview { viewerModel(for: w.id).rotate() }
        case .toggleMonospace: if let w = front, w.app == .textEdit { withAnimation(.smooth) { textDocModel(for: w.id).monospaced.toggle() } }
        case .find:
            if let w = front, w.app == .maps { focus = .mapSearch(w.id) } else if front?.app == .notes { focus = .noteSearch }
        case .reload: if let w = front, w.app == .browser { browserModel(for: w.id).reload() }
        case .newTab:
            if let w = front, w.app == .browser { browserModel(for: w.id).newTab(); focus = .browserAddress(w.id) } else { open(.browser) }
        case .newNote: newNote()
        case .pinNote:
            if let w = front, w.app == .notes, let id = notesModel(for: w.id).selected, let i = notes.firstIndex(where: { $0.id == id }) {
                notes[i].pinned.toggle()
            }
        case .showShortcuts: toggle(.shortcuts)
        case .about: toggle(.about)
        case .lock: withAnimation(.smooth(duration: 0.6)) { locked = true }
        case .screenshot: takeScreenshot()
        }
    }

    private func snapFront(_ zone: SnapZone) {
        guard let w = wm.focused else { return }
        reframe { wm.snap(w.id, to: zone) }
    }

    enum Sound {
        case corner, notification, screenshot, trash

        var id: SystemSoundID {
            switch self {
            case .corner: 1104
            case .notification: 1007
            case .screenshot: 1108
            case .trash: 1001
            }
        }
    }

    /// Short system sounds for desktop events (Ajustes → Sonido). They follow the iPhone's silent switch.
    func playSound(_ sound: Sound) {
        guard settings.interfaceSounds, !LaunchOptions.isUITesting else { return }
        AudioServicesPlaySystemSound(sound.id)
    }

    func runHotCorner(_ action: HotCornerAction) {
        switch action {
        case .none: return
        case .missionControl: perform(.missionControl)
        case .showDesktop: perform(.showDesktop)
        case .launcher: toggle(.launcher)
        case .notificationCenter: toggle(.notificationCenter)
        case .controlCenter: toggle(.controlCenter)
        case .spotlight: perform(.spotlight)
        case .lock, .screenSaver: perform(.lock)
        }
        playSound(.corner)
    }

    func toggle(_ o: DeskOverlay) {
        withAnimation(.spring(duration: 0.4, bounce: 0.12)) {
            overlay = overlay == o ? nil : o
            openMenu = nil
            contextMenu = nil
        }
        if overlay == .launcher { searchText = ""; focus = .spotlight }
        if overlay == nil, focus == .spotlight { focus = nil }
    }

    func closeOverlays() {
        withAnimation(.smooth(duration: 0.25)) {
            overlay = nil
            openMenu = nil
            contextMenu = nil
            switcherIndex = nil
            quickLookFile = nil
        }
        if focus == .spotlight { focus = nil }
    }

    func newNote() {
        let note = Note(body: "")
        notes.insert(note, at: 0)
        let w = wm.focused?.app == .notes ? wm.focused!.id : open(.notes)
        notesModel(for: w).selected = note.id
        focus = .noteBody(note.id)
    }

    // MARK: App switcher (⌘Tab)

    func advanceSwitcher(by step: Int) {
        let apps = wm.switcherApps
        guard apps.count > 1 else { return }
        let current = switcherIndex ?? 0
        withAnimation(.snappy(duration: 0.18)) {
            switcherIndex = ((current + step) % apps.count + apps.count) % apps.count
        }
        // Without a physical keyboard there is no ⌘ to release: commit after a short pause.
        let index = switcherIndex
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard let self, self.switcherIndex == index, !self.commandHeld else { return }
            self.commitSwitcher()
        }
    }

    @ObservationIgnored var commandHeld = false

    func commitSwitcher() {
        guard let i = switcherIndex else { return }
        let apps = wm.switcherApps
        switcherIndex = nil
        if apps.indices.contains(i) { activate(apps[i]) }
    }

    // MARK: Clipboard and undo

    func copy() {
        guard let text = focusedText, !text.isEmpty else {
            if let w = wm.focused, w.app == .calculator { UIPasteboard.general.string = calculator.history.first?.result }
            return
        }
        UIPasteboard.general.string = text
        notify(.notes, "Copiado", String(text.prefix(60)))
    }

    func paste() {
        guard let text = UIPasteboard.general.string, !text.isEmpty else { return }
        insert(text)
    }

    private func undo() {
        guard let w = wm.focused else { return }
        switch w.app {
        case .game2048: model(w.id) { Game2048Model() }.game.undo()
        case .whiteboard: if !strokes.isEmpty { strokes.removeLast() }
        case .calculator: calculator.press("⌫")
        default: deleteBackward()
        }
    }

    // MARK: Typing

    /// Text of the focused field, for copy and the iPhone keyboard preview.
    var focusedText: String? {
        switch focus {
        case .spotlight: searchText
        case .noteBody(let id): notes.first { $0.id == id }?.body
        case .noteSearch: noteSearch
        case .browserAddress(let w): browserModel(for: w).address
        case .terminal(let w): terminalModel(for: w).session.input
        case .reminderNew: reminderDraft
        case .rename: renameText
        case .slideTitle: deck.currentSlide?.title
        case .slideBullets: deck.currentSlide?.bullets.joined(separator: "\n")
        case .quickNote: quickNote
        case .textDoc(let w): textDocModel(for: w).text
        case .mapSearch(let w): mapsModel(for: w).search
        case .sheetCell(let w): sheetModel(for: w).draft
        case .contactSearch(let w): contactsModel(for: w).search
        case .radioSearch(let w): radioModel(for: w).search
        case .computerName: settings.computerName
        case .webPage, nil: nil
        }
    }

    var focusTitle: String {
        switch focus {
        case .spotlight: "Buscar"
        case .noteBody: "Nota"
        case .noteSearch: "Buscar en notas"
        case .browserAddress: "Dirección web"
        case .webPage: "Página web"
        case .terminal: "Terminal"
        case .reminderNew: "Nuevo recordatorio"
        case .rename: "Nombre"
        case .slideTitle: "Título de la diapositiva"
        case .slideBullets: "Puntos de la diapositiva"
        case .quickNote: "Nota rápida"
        case .textDoc: "Documento"
        case .mapSearch: "Buscar en Mapas"
        case .sheetCell(let w): "Celda \(sheetModel(for: w).selected.name)"
        case .contactSearch: "Buscar contactos"
        case .radioSearch: "Buscar emisoras"
        case .computerName: "Nombre del ordenador"
        case nil: windows.focusedApp?.name ?? "Escritorio"
        }
    }

    private func edit(_ change: (inout String) -> Void) {
        func apply(_ s: inout String) {
            if selectAllPending { s = ""; selectAllPending = false }
            change(&s)
        }
        switch focus {
        case .spotlight: apply(&searchText)
        case .noteBody(let id):
            if let i = notes.firstIndex(where: { $0.id == id }) {
                apply(&notes[i].body)
                notes[i].modified = Date()
            }
        case .noteSearch: apply(&noteSearch)
        case .browserAddress(let w): apply(&browserModel(for: w).address)
        case .terminal(let w): apply(&terminalModel(for: w).session.input)
        case .reminderNew: apply(&reminderDraft)
        case .rename: apply(&renameText)
        case .slideTitle:
            if deck.slides.indices.contains(deck.current) { apply(&deck.slides[deck.current].title) }
        case .slideBullets:
            if deck.slides.indices.contains(deck.current) {
                var text = deck.slides[deck.current].bullets.joined(separator: "\n")
                apply(&text)
                deck.slides[deck.current].bullets = text.components(separatedBy: "\n")
            }
        case .quickNote: apply(&quickNote)
        case .textDoc(let w):
            let m = textDocModel(for: w)
            apply(&m.text)
            m.changed()
        case .mapSearch(let w): apply(&mapsModel(for: w).search)
        case .sheetCell(let w): apply(&sheetModel(for: w).draft)
        case .contactSearch(let w): apply(&contactsModel(for: w).search)
        case .radioSearch(let w): apply(&radioModel(for: w).search)
        case .computerName: apply(&settings.computerName)
        case .webPage, nil: break
        }
    }

    func insert(_ text: String) {
        noteActivity()
        if text == "\n" { submit(); return }
        switch focus {
        case .webPage(let w):
            browserModel(for: w).type(text)
        case nil:
            // Typing on the bare desktop opens the search with what was typed (like Spotlight).
            if let w = wm.focused, overlay == nil {
                if w.app == .calculator { for ch in text { pressCalculatorKey(String(ch)) }; return }
                if appKey(text, window: w) { return }
            }
            if text == " ", overlay == nil {
                if quickLookFile != nil { withAnimation(.spring(duration: 0.3)) { quickLookFile = nil }; return }
                if selection.count == 1, let item = items.first(where: { selection.contains($0.id) }), case .file(let name) = item.kind {
                    withAnimation(.spring(duration: 0.35, bounce: 0.2)) { quickLookFile = name }
                    return
                }
            }
            if overlay == nil || overlay == .launcher {
                if overlay == nil { withAnimation(.spring(duration: 0.4, bounce: 0.12)) { overlay = .spotlight } }
                searchText = ""
                focus = .spotlight
                edit { $0 += text }
            }
        default:
            edit { $0 += text }
        }
    }

    func deleteBackward() {
        noteActivity()
        switch focus {
        case .webPage(let w): browserModel(for: w).backspace()
        case nil:
            if let w = wm.focused, w.app == .calculator { pressCalculatorKey("⌫") }
            if let w = wm.focused, w.app == .sheet, overlay == nil { sheetModel(for: w.id).clearSelected() }
        default: edit { if !$0.isEmpty { $0.removeLast() } }
        }
    }

    func submit() {
        noteActivity()
        switch focus {
        case .spotlight:
            let results = Array(spotlightResults.prefix(8))
            if !results.isEmpty { runSearchResult(results[min(spotlightIndex, results.count - 1)]) }
        case .noteBody: edit { $0 += "\n" }
        case .noteSearch: focus = nil
        case .browserAddress(let w):
            let m = browserModel(for: w)
            m.load(m.address)
            focus = .webPage(w)
        case .webPage(let w): browserModel(for: w).pressEnter()
        case .terminal(let w): runTerminal(w)
        case .reminderNew:
            let title = reminderDraft.trimmingCharacters(in: .whitespaces)
            if !title.isEmpty { withAnimation(.snappy) { reminders.insert(Reminder(title: title), at: 0) } }
            reminderDraft = ""
        case .rename(let id):
            let name = renameText.trimmingCharacters(in: .whitespaces)
            if let i = items.firstIndex(where: { $0.id == id }), !name.isEmpty { items[i].name = name }
            focus = nil
        case .slideTitle: focus = .slideBullets
        case .slideBullets: edit { $0 += "\n" }
        case .quickNote: edit { $0 += "\n" }
        case .textDoc: edit { $0 += "\n" }
        case .mapSearch(let w): mapsModel(for: w).runSearch()
        case .sheetCell(let w): sheetModel(for: w).commit()
        case .contactSearch: focus = nil
        case .radioSearch(let w): radioModel(for: w).runSearch()
        case .computerName:
            let name = settings.computerName.trimmingCharacters(in: .whitespaces)
            settings.computerName = name.isEmpty ? "Mi Mesa" : String(name.prefix(40))
            focus = nil
        case nil:
            if let w = wm.focused, w.app == .calculator { pressCalculatorKey("=") }
            if let w = wm.focused, w.app == .sheet, overlay == nil { sheetModel(for: w.id).beginEditing() }
        }
    }

    func pressCalculatorKey(_ key: String) {
        let map: [String: String] = ["*": "×", "/": "÷", "-": "−", "x": "×", "c": "C", "=": "=", "\r": "="]
        let k = map[key] ?? key
        let allowed = "0123456789.,+−×÷^%()!=⌫C"
        guard allowed.contains(k) || ["AC"].contains(k) else { return }
        withAnimation(.snappy(duration: 0.15)) { calculator.press(k == "," ? "." : k) }
    }

    /// Plain letters for games and players when nothing is focused. Returns true when used.
    private func appKey(_ text: String, window w: DesktopWindow) -> Bool {
        switch w.app {
        case .video, .music:
            if text == " " { services.togglePlayback(); return true }
        case .slides:
            if text == " " { withAnimation(.smooth) { deck.next() }; return true }
        case .sheet:
            // Typing over a selected cell starts editing it with that text (like a spreadsheet).
            sheetModel(for: w.id).beginEditing(with: text)
            return true
        case .files:
            if text == " " {
                let m = model(w.id) { FilesWindowModel() }
                withAnimation(.spring(duration: 0.35)) { m.preview = m.preview == nil ? m.selected : nil }
                return true
            }
        case .game2048:
            let map: [String: Game2048.Direction] = ["w": .up, "a": .left, "s": .down, "d": .right]
            if let d = map[text.lowercased()] { model(w.id) { Game2048Model() }.move(d); return true }
        default: break
        }
        return false
    }

    /// Keys with modifiers, arrows, Tab, Esc… from a physical keyboard or the iPhone's shortcut bar.
    func handleKey(_ combo: KeyCombo) {
        noteActivity()
        if combo.key == SpecialKey.escape.rawValue {
            if contextMenu != nil || openMenu != nil || overlay != nil || switcherIndex != nil { closeOverlays() }
            else if let w = wm.focused, w.fullScreen { reframe { wm.toggleFullScreen(w.id) } }
            else if focus != nil { focus = nil }
            return
        }
        if let i = Shortcuts.dockIndex(for: combo), settings.pinnedApps.indices.contains(i) {
            activate(settings.pinnedApps[i])
            return
        }
        if let action = Shortcuts.action(for: combo) {
            perform(action)
            return
        }
        guard combo.modifiers.isEmpty || combo.modifiers == .shift else { return }
        let special = SpecialKey(rawValue: combo.key)
        if case .terminal(let w) = focus {
            let m = terminalModel(for: w)
            switch special {
            case .up: m.session.recall(older: true)
            case .down: m.session.recall(older: false)
            case .tab: m.session.complete()
            default: break
            }
            return
        }
        if case .sheetCell(let w) = focus {
            let m = sheetModel(for: w)
            switch special {
            case .tab: m.commit(thenMove: combo.modifiers == .shift ? -1 : 1, 0)
            case .up: m.commit(thenMove: 0, -1)
            case .down: m.commit(thenMove: 0, 1)
            default: break
            }
            return
        }
        if case .webPage(let w) = focus {
            switch special {
            case .up: browserModel(for: w).scroll(by: CGSize(width: 0, height: -80))
            case .down: browserModel(for: w).scroll(by: CGSize(width: 0, height: 80))
            case .tab: browserModel(for: w).tab()
            default: break
            }
            return
        }
        if overlay == .spotlight, special == .up || special == .down {
            let count = min(8, spotlightResults.count)
            guard count > 0 else { return }
            withAnimation(.snappy(duration: 0.15)) {
                spotlightIndex = (spotlightIndex + (special == .down ? 1 : -1) + count) % count
            }
            return
        }
        if overlay == .spotlight || overlay == .launcher { return }
        guard let w = wm.focused, focus == nil else { return }
        switch (w.app, special) {
        case (.game2048, .left?): model(w.id) { Game2048Model() }.move(.left)
        case (.game2048, .right?): model(w.id) { Game2048Model() }.move(.right)
        case (.game2048, .up?): model(w.id) { Game2048Model() }.move(.up)
        case (.game2048, .down?): model(w.id) { Game2048Model() }.move(.down)
        case (.slides, .right?), (.slides, .down?): withAnimation(.smooth) { deck.next() }
        case (.slides, .left?), (.slides, .up?): withAnimation(.smooth) { deck.previous() }
        case (.photos, .right?): model(w.id) { PhotosWindowModel() }.step(1)
        case (.photos, .left?): model(w.id) { PhotosWindowModel() }.step(-1)
        case (.sheet, .left?): sheetModel(for: w.id).move(dx: -1, dy: 0)
        case (.sheet, .right?), (.sheet, .tab?): sheetModel(for: w.id).move(dx: 1, dy: 0)
        case (.sheet, .up?): sheetModel(for: w.id).move(dx: 0, dy: -1)
        case (.sheet, .down?): sheetModel(for: w.id).move(dx: 0, dy: 1)
        case (.sheet, .enter?): sheetModel(for: w.id).beginEditing()
        case (.preview, .right?), (.preview, .down?): viewerModel(for: w.id).step(1)
        case (.preview, .left?), (.preview, .up?): viewerModel(for: w.id).step(-1)
        case (.maps, .left?): withAnimation(.smooth(duration: 0.3)) { mapsModel(for: w.id).pan(CGSize(width: 120, height: 0)) }
        case (.maps, .right?): withAnimation(.smooth(duration: 0.3)) { mapsModel(for: w.id).pan(CGSize(width: -120, height: 0)) }
        case (.maps, .up?): withAnimation(.smooth(duration: 0.3)) { mapsModel(for: w.id).pan(CGSize(width: 0, height: 120)) }
        case (.maps, .down?): withAnimation(.smooth(duration: 0.3)) { mapsModel(for: w.id).pan(CGSize(width: 0, height: -120)) }
        default: break
        }
    }

    // MARK: Search results and terminal

    func runSearchResult(_ r: SearchResult) {
        closeOverlays()
        switch r.kind {
        case .app(let app): activateOrOpen(app)
        case .note(let id): openNote(id)
        case .calculation(let value):
            UIPasteboard.general.string = value
            notify(.calculator, "Resultado copiado", value)
        case .web(let q): openURL(q)
        case .command(let action): perform(action)
        case .setting: open(.settings)
        case .webApp(let id): openWebApp(id)
        }
        searchText = ""
    }

    func activateOrOpen(_ app: AppID) {
        if wm.windows.contains(where: { $0.app == app }) { activate(app) } else { open(app) }
    }

    private func runTerminal(_ w: UUID) {
        let m = terminalModel(for: w)
        let effect = m.session.submit(seed: UInt64(Date().timeIntervalSince1970))
        switch effect {
        case .none, .clear: break
        case .open(let app): open(app)
        case .openURL(let u): openURL(u)
        case .action(let a): perform(a)
        case .wallpaper(let n): withAnimation(.smooth(duration: 0.8)) { settings.wallpaper = n; settings.wallpaperFile = nil }
        case .exit: close(w)
        }
    }

    // MARK: Desktop icons

    func openItem(_ item: DesktopItem) {
        switch item.kind {
        case .folder: open(.files, document: "folder:\(item.id.uuidString)", title: item.name)
        case .app(let app): activateOrOpen(app)
        case .note(let id):
            if notes.contains(where: { $0.id == id }) { openNote(id) } else { newNote() }
        case .file(let name): openFile(named: name)
        case .url(let u): openURL(u)
        }
    }

    /// Opens a file from Archivos in the app that suits it: text in the editor, photos and PDF in
    /// Vista previa, video and audio in the player, anything else in Archivos.
    func openFile(named name: String) {
        let url = services.files.first { $0.lastPathComponent == name }
        switch FileKind(name: name) {
        case .text:
            let app: AppID = (name as NSString).pathExtension.lowercased() == "csv" ? .sheet : .textEdit
            _ = open(app, document: "file:\(name)", title: name)
        case .image, .pdf: _ = open(.preview, document: "file:\(name)", title: name)
        case .video, .audio:
            if let url { services.playVideo(url); activateOrOpen(.video) }
        case .other: _ = open(.files, document: "file:\(name)", title: name)
        }
    }

    func trash(_ ids: Set<UUID>) {
        withAnimation(.spring(duration: 0.35)) {
            for i in items.indices where ids.contains(items[i].id) { items[i].trashed = true }
            selection = []
        }
    }

    func restore(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].trashed = false
        items[i].position = IconGrid.snap(items[i].position, in: iconArea, taken: items.filter { !$0.trashed }.map(\.position))
    }

    func emptyTrash() {
        withAnimation(.smooth) { items.removeAll { $0.trashed } }
        playSound(.trash)
        notify(.trash, "Papelera vaciada", "Se han borrado los elementos para siempre.")
    }

    func newFolder(at p: CGPoint) {
        let spot = IconGrid.snap(DPoint(x: p.x, y: p.y), in: iconArea, taken: items.filter { !$0.trashed }.map(\.position))
        var name = "Carpeta nueva"
        var n = 2
        while items.contains(where: { $0.name == name && !$0.trashed }) { name = "Carpeta nueva \(n)"; n += 1 }
        let item = DesktopItem(name: name, kind: .folder, position: spot)
        withAnimation(.spring(duration: 0.35, bounce: 0.25)) { items.append(item) }
        startRename(item.id)
    }

    func startRename(_ id: UUID) {
        renameText = items.first { $0.id == id }?.name ?? ""
        selectAllPending = true
        focus = .rename(id)
    }

    func arrangeIcons() {
        let visible = items.indices.filter { !items[$0].trashed && items[$0].parent == nil }
        let spots = IconGrid.arranged(count: visible.count, in: iconArea)
        withAnimation(.spring(duration: 0.5, bounce: 0.15)) {
            for (i, spot) in zip(visible.sorted { items[$0].name < items[$1].name }, spots) { items[i].position = spot }
        }
    }

    // MARK: Screenshot

    @ObservationIgnored var captureDesktop: (() -> UIImage?)?

    private func takeScreenshot() {
        withAnimation(.easeOut(duration: 0.08)) { screenshotFlash = true }
        playSound(.screenshot)
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(160))
            guard let self else { return }
            withAnimation(.easeIn(duration: 0.4)) { self.screenshotFlash = false }
            if let image = self.captureDesktop?() {
                if self.settings.screenshotsToDesktop, let png = image.pngData() {
                    let name = DocumentNames.untitled(existing: Set(self.services.files.map(\.lastPathComponent)),
                                                      base: "Captura " + DeskDate.stamp(Date()), ext: "png")
                    try? png.write(to: self.services.filesFolder.appendingPathComponent(name))
                    self.services.loadFiles()
                }
                self.services.saveToPhotos(image) { ok in
                    self.notify(.photos, ok ? "Captura guardada" : "Captura no guardada", ok ? "La tienes en Fotos." : "Mesa necesita permiso para guardar en Fotos.")
                }
            } else {
                self.notify(.photos, "Captura", "Conecta una pantalla para capturar el escritorio.")
            }
        }
    }
}
