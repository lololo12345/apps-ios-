import Foundation

/// A window on the desktop. Frames are in desktop points; `z` grows with every focus.
struct DesktopWindow: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let app: AppID
    var title: String
    var frame: DRect
    var z: Int
    var space: Int
    var minimized = false
    var zoomed = false
    var fullScreen = false
    /// Frame to go back to after un-maximising or un-snapping.
    var restoreFrame: DRect?
    /// Optional payload: the note, file or URL this window shows.
    var document: String?
}

/// Where a window lands when dragged to an edge or corner, or picked from the Ventana menu.
enum SnapZone: String, Codable, CaseIterable, Sendable {
    case left, right, top, bottom, topLeft, topRight, bottomLeft, bottomRight, maximize
    case leftThird, centerThird, rightThird, leftTwoThirds, rightTwoThirds

    var title: String {
        switch self {
        case .left: "Mitad izquierda"
        case .right: "Mitad derecha"
        case .top: "Mitad superior"
        case .bottom: "Mitad inferior"
        case .topLeft: "Arriba a la izquierda"
        case .topRight: "Arriba a la derecha"
        case .bottomLeft: "Abajo a la izquierda"
        case .bottomRight: "Abajo a la derecha"
        case .maximize: "Pantalla entera"
        case .leftThird: "Tercio izquierdo"
        case .centerThird: "Tercio central"
        case .rightThird: "Tercio derecho"
        case .leftTwoThirds: "Dos tercios a la izquierda"
        case .rightTwoThirds: "Dos tercios a la derecha"
        }
    }

    /// The frame this zone covers inside the usable area (screen minus menu bar and dock).
    func frame(in area: DRect, gap: Double = 8) -> DRect {
        let w = area.width, h = area.height
        let r: DRect
        switch self {
        case .left: r = DRect(x: 0, y: 0, width: w / 2, height: h)
        case .right: r = DRect(x: w / 2, y: 0, width: w / 2, height: h)
        case .top: r = DRect(x: 0, y: 0, width: w, height: h / 2)
        case .bottom: r = DRect(x: 0, y: h / 2, width: w, height: h / 2)
        case .topLeft: r = DRect(x: 0, y: 0, width: w / 2, height: h / 2)
        case .topRight: r = DRect(x: w / 2, y: 0, width: w / 2, height: h / 2)
        case .bottomLeft: r = DRect(x: 0, y: h / 2, width: w / 2, height: h / 2)
        case .bottomRight: r = DRect(x: w / 2, y: h / 2, width: w / 2, height: h / 2)
        case .maximize: r = DRect(x: 0, y: 0, width: w, height: h)
        case .leftThird: r = DRect(x: 0, y: 0, width: w / 3, height: h)
        case .centerThird: r = DRect(x: w / 3, y: 0, width: w / 3, height: h)
        case .rightThird: r = DRect(x: 2 * w / 3, y: 0, width: w / 3, height: h)
        case .leftTwoThirds: r = DRect(x: 0, y: 0, width: 2 * w / 3, height: h)
        case .rightTwoThirds: r = DRect(x: w / 3, y: 0, width: 2 * w / 3, height: h)
        }
        return r.offsetBy(area.origin).insetBy(gap / 2)
    }

    /// The zone a pointer near an edge or corner points at while dragging a title bar (nil = no snap).
    static func zone(for p: DPoint, screen: DSize, edge: Double = 14, corner: Double = 90) -> SnapZone? {
        let nearLeft = p.x <= edge, nearRight = p.x >= screen.width - edge
        let nearTop = p.y <= edge + 30, nearBottom = p.y >= screen.height - edge
        let upper = p.y < corner + 30, lower = p.y > screen.height - corner
        let leftSide = p.x < corner, rightSide = p.x > screen.width - corner
        if nearLeft { return upper ? .topLeft : lower ? .bottomLeft : .left }
        if nearRight { return upper ? .topRight : lower ? .bottomRight : .right }
        if nearTop { return leftSide ? .topLeft : rightSide ? .topRight : .maximize }
        if nearBottom { return leftSide ? .bottomLeft : rightSide ? .bottomRight : nil }
        return nil
    }
}

/// Saved arrangements («Disposiciones»): how many windows and where.
enum TileLayout: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto, sideBySide, mainAndStack, threeColumns, grid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: "Automática"
        case .sideBySide: "Lado a lado"
        case .mainAndStack: "Principal y pila"
        case .threeColumns: "Tres columnas"
        case .grid: "Cuadrícula"
        }
    }

    var symbol: String {
        switch self {
        case .auto: "wand.and.stars"
        case .sideBySide: "rectangle.split.2x1"
        case .mainAndStack: "rectangle.leadinghalf.inset.filled"
        case .threeColumns: "rectangle.split.3x1"
        case .grid: "square.grid.2x2"
        }
    }

    /// Frames for `count` windows inside `area`.
    func frames(count: Int, in area: DRect, gap: Double = 8) -> [DRect] {
        guard count > 0 else { return [] }
        let layout: TileLayout = self == .auto ? (count == 1 ? .grid : count == 2 ? .sideBySide : count == 3 ? .mainAndStack : .grid) : self
        var rects: [DRect] = []
        switch layout {
        case .sideBySide:
            let w = area.width / Double(count)
            for i in 0..<count { rects.append(DRect(x: area.x + Double(i) * w, y: area.y, width: w, height: area.height)) }
        case .threeColumns:
            let columns = max(1, min(3, count))
            let rows = Int((Double(count) / Double(columns)).rounded(.up))
            let w = area.width / Double(columns), h = area.height / Double(rows)
            for i in 0..<count {
                rects.append(DRect(x: area.x + Double(i % columns) * w, y: area.y + Double(i / columns) * h, width: w, height: h))
            }
        case .mainAndStack:
            if count == 1 { rects = [area]; break }
            let main = DRect(x: area.x, y: area.y, width: area.width * 0.6, height: area.height)
            rects.append(main)
            let h = area.height / Double(count - 1)
            for i in 0..<(count - 1) {
                rects.append(DRect(x: main.maxX, y: area.y + Double(i) * h, width: area.width - main.width, height: h))
            }
        case .grid, .auto:
            let columns = Int(Double(count).squareRoot().rounded(.up))
            let rows = Int((Double(count) / Double(columns)).rounded(.up))
            let w = area.width / Double(columns), h = area.height / Double(rows)
            for i in 0..<count {
                rects.append(DRect(x: area.x + Double(i % columns) * w, y: area.y + Double(i / columns) * h, width: w, height: h))
            }
        }
        return rects.map { $0.insetBy(gap / 2) }
    }
}

/// All window bookkeeping: open, focus, move, resize, snap, minimise, spaces, ⌘Tab order, overview layout.
struct WindowManager: Codable, Sendable {
    private(set) var windows: [DesktopWindow] = []
    /// Most recently used apps first (⌘Tab order).
    private(set) var recentApps: [AppID] = []
    /// Apps opened lately, kept after they quit (the Dock's «Apps recientes»).
    private(set) var history: [AppID] = []
    var space = 0
    var spaceCount = 3
    /// Usable area: the screen minus menu bar and dock. Set by the desktop whenever its size changes.
    var area = DRect(x: 0, y: 30, width: 1280, height: 600)
    private var nextZ = 1

    static let maxSpaces = 6

    init() {}

    enum CodingKeys: String, CodingKey {
        case windows, recentApps, history, space, spaceCount, area, nextZ
    }

    /// Tolerant reading: a field added in a newer version never throws away the saved windows.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) {
            if let v = try? c.decodeIfPresent(T.self, forKey: key) { value = v }
        }
        read(.windows, &windows); read(.recentApps, &recentApps); read(.history, &history)
        read(.space, &space); read(.spaceCount, &spaceCount); read(.area, &area); read(.nextZ, &nextZ)
    }

    // MARK: Queries

    func window(_ id: UUID) -> DesktopWindow? { windows.first { $0.id == id } }

    /// Visible windows of the current space, back to front.
    var visible: [DesktopWindow] {
        windows.filter { $0.space == space && !$0.minimized }.sorted { $0.z < $1.z }
    }

    var focused: DesktopWindow? { visible.last }

    var minimized: [DesktopWindow] { windows.filter { $0.minimized }.sorted { $0.z < $1.z } }

    var runningApps: [AppID] {
        var seen: [AppID] = []
        for w in windows.sorted(by: { $0.z < $1.z }) where !seen.contains(w.app) { seen.append(w.app) }
        return seen
    }

    func windows(of app: AppID) -> [DesktopWindow] { windows.filter { $0.app == app }.sorted { $0.z > $1.z } }

    func windows(inSpace index: Int) -> [DesktopWindow] {
        windows.filter { $0.space == index && !$0.minimized }.sorted { $0.z < $1.z }
    }

    /// Topmost visible window under a point.
    func window(at p: DPoint) -> DesktopWindow? {
        visible.last { $0.frame.contains(p) }
    }

    // MARK: Opening and closing

    /// Opens a new window (or focuses the existing one for single-window apps). Returns its id.
    @discardableResult
    mutating func open(_ app: AppID, title: String? = nil, document: String? = nil,
                       placement: WindowPlacement = .cascade, near pointer: DPoint? = nil) -> UUID {
        if app.singleWindow, let existing = windows.first(where: { $0.app == app }) {
            focus(existing.id)
            return existing.id
        }
        if let document, let existing = windows.first(where: { $0.app == app && $0.document == document }) {
            focus(existing.id)
            return existing.id
        }
        let size = DSize(width: min(app.defaultSize.width, area.width - 40), height: min(app.defaultSize.height, area.height - 30))
        let frame = placedFrame(size: size, placement: placement, pointer: pointer)
        let window = DesktopWindow(id: UUID(), app: app, title: title ?? app.name, frame: frame, z: nextZ, space: space, document: document)
        nextZ += 1
        windows.append(window)
        touch(app)
        return window.id
    }

    /// Where a new window goes («Dónde se abren las ventanas» in Ajustes).
    func placedFrame(size: DSize, placement: WindowPlacement, pointer: DPoint?) -> DRect {
        switch placement {
        case .cascade:
            return cascadeFrame(size: size)
        case .center:
            return DRect(origin: DPoint(x: area.midX - size.width / 2, y: area.y + max(16, (area.height - size.height) / 2)), size: size)
        case .pointer:
            guard let p = pointer else { return cascadeFrame(size: size) }
            let x = min(max(area.x + 8, p.x - size.width / 2), area.maxX - size.width - 8)
            let y = min(max(area.y + 8, p.y - 20), area.maxY - size.height - 8)
            return DRect(origin: DPoint(x: x, y: max(area.y, y)), size: size)
        }
    }

    /// Recently used apps that are neither running nor pinned (up to `limit`).
    func dockRecents(pinned: [AppID], limit: Int = 3) -> [AppID] {
        let running = Set(windows.map(\.app))
        return Array(history.filter { !running.contains($0) && !pinned.contains($0) && $0 != .trash }.prefix(limit))
    }

    /// Next free slot: centred, then stepped down-right while another window sits at the same place.
    func cascadeFrame(size: DSize) -> DRect {
        var origin = DPoint(x: area.midX - size.width / 2, y: area.y + max(16, (area.height - size.height) / 2 - 20))
        var steps = 0
        while visible.contains(where: { $0.frame.origin.distance(to: origin) < 12 }) && steps < 12 {
            origin = origin + DPoint(x: 28, y: 26)
            steps += 1
        }
        if origin.x + size.width > area.maxX || origin.y + size.height > area.maxY {
            origin = DPoint(x: area.x + 24 + Double(steps % 4) * 18, y: area.y + 16 + Double(steps % 4) * 18)
        }
        return DRect(origin: origin, size: size)
    }

    mutating func close(_ id: UUID) {
        windows.removeAll { $0.id == id }
    }

    /// Closes every window of an app (⌘Q).
    mutating func quit(_ app: AppID) {
        windows.removeAll { $0.app == app }
        recentApps.removeAll { $0 == app }
    }

    mutating func closeAll() {
        windows.removeAll()
    }

    // MARK: Focus

    mutating func focus(_ id: UUID) {
        guard let i = index(id) else { return }
        windows[i].minimized = false
        windows[i].z = nextZ
        nextZ += 1
        if windows[i].space != space { space = windows[i].space }
        touch(windows[i].app)
    }

    /// Brings every window of an app forward (dock click), restoring minimised ones if none is visible.
    mutating func activate(_ app: AppID) {
        let own = windows.filter { $0.app == app }.sorted { $0.z < $1.z }
        guard !own.isEmpty else { open(app); return }
        let here = own.filter { $0.space == space && !$0.minimized }
        let targets = here.isEmpty ? [own.last!] : here
        for w in targets { focus(w.id) }
    }

    private mutating func touch(_ app: AppID) {
        recentApps.removeAll { $0 == app }
        recentApps.insert(app, at: 0)
        history.removeAll { $0 == app }
        history.insert(app, at: 0)
        if history.count > 10 { history.removeLast() }
    }

    /// ⌘Tab order: running apps, most recent first.
    var switcherApps: [AppID] {
        let running = Set(windows.map(\.app))
        return recentApps.filter { running.contains($0) }
    }

    /// The app ⌘Tab would land on after `steps` presses (1 = the previous app).
    func switchTarget(steps: Int) -> AppID? {
        let apps = switcherApps
        guard !apps.isEmpty else { return nil }
        let i = ((steps % apps.count) + apps.count) % apps.count
        return apps[i]
    }

    // MARK: Moving and resizing

    /// `grab` is where the pointer holds the window: a maximised, full-screen or tiled window dragged away pops
    /// back to its own size *under the pointer* (same spot of the title bar), like on a Mac.
    mutating func move(_ id: UUID, by delta: DPoint, grab: DPoint? = nil) {
        guard let i = index(id) else { return }
        if windows[i].zoomed || windows[i].fullScreen || windows[i].restoreFrame != nil {
            let old = windows[i].fullScreen ? area : windows[i].frame
            unzoom(i)
            if let grab {
                let fx = old.width > 0 ? ((grab.x - old.x) / old.width).clamped(0, 1) : 0.5
                windows[i].frame.x = grab.x - windows[i].frame.width * fx
                windows[i].frame.y = grab.y - (grab.y - old.y).clamped(8, 30)
            }
        }
        var f = windows[i].frame.offsetBy(delta)
        // Keep at least the title bar reachable.
        f.x = f.x.clamped(area.minX - f.width + 80, area.maxX - 80)
        f.y = f.y.clamped(area.minY, area.maxY - 40)
        windows[i].frame = f
    }

    mutating func setFrame(_ id: UUID, _ frame: DRect) {
        guard let i = index(id) else { return }
        windows[i].frame = fitted(frame, app: windows[i].app)
    }

    /// Resizes from an edge or corner; the opposite side stays put and the minimum size is respected.
    mutating func resize(_ id: UUID, edge: ResizeEdge, by d: DPoint) {
        guard let i = index(id) else { return }
        let minSize = windows[i].app.minimumSize
        var f = windows[i].frame
        if edge.left {
            let newWidth = max(minSize.width, f.width - d.x)
            f.x += f.width - newWidth
            f.width = newWidth
        }
        if edge.right { f.width = max(minSize.width, f.width + d.x) }
        if edge.top {
            let newHeight = max(minSize.height, f.height - d.y)
            let newY = f.y + f.height - newHeight
            if newY >= area.minY { f.y = newY; f.height = newHeight }
        }
        if edge.bottom { f.height = max(minSize.height, f.height + d.y) }
        f.width = min(f.width, area.width)
        f.height = min(f.height, area.height)
        windows[i].frame = f
        windows[i].zoomed = false
        // A size chosen by hand is the window's own size now (dragging it no longer restores an older one).
        windows[i].restoreFrame = nil
    }

    private func fitted(_ frame: DRect, app: AppID) -> DRect {
        var f = frame
        f.width = f.width.clamped(app.minimumSize.width, area.width)
        f.height = f.height.clamped(app.minimumSize.height, area.height)
        f.x = f.x.clamped(area.minX, area.maxX - f.width)
        f.y = f.y.clamped(area.minY, area.maxY - f.height)
        return f
    }

    /// Keeps every window on screen after the screen size changes (new monitor, rotation).
    mutating func fitAll() {
        for i in windows.indices {
            if windows[i].zoomed || windows[i].fullScreen {
                windows[i].frame = SnapZone.maximize.frame(in: area, gap: 0)
            } else {
                windows[i].frame = fitted(windows[i].frame, app: windows[i].app)
            }
        }
    }

    // MARK: Snap, maximise, minimise

    mutating func snap(_ id: UUID, to zone: SnapZone) {
        guard let i = index(id) else { return }
        if windows[i].restoreFrame == nil { windows[i].restoreFrame = windows[i].frame }
        windows[i].frame = zone.frame(in: area)
        windows[i].zoomed = zone == .maximize
        windows[i].fullScreen = false
        focus(id)
    }

    mutating func toggleZoom(_ id: UUID) {
        guard let i = index(id) else { return }
        if windows[i].zoomed {
            unzoom(i)
        } else {
            if windows[i].restoreFrame == nil { windows[i].restoreFrame = windows[i].frame }
            windows[i].frame = SnapZone.maximize.frame(in: area, gap: 0)
            windows[i].zoomed = true
        }
        focus(id)
    }

    mutating func toggleFullScreen(_ id: UUID) {
        guard let i = index(id) else { return }
        windows[i].fullScreen.toggle()
        focus(id)
    }

    private mutating func unzoom(_ i: Int) {
        // Full screen keeps the window's own frame underneath; only a maximise without a saved frame needs a new one.
        let back = windows[i].restoreFrame ?? (windows[i].zoomed ? cascadeFrame(size: windows[i].app.defaultSize) : windows[i].frame)
        windows[i].frame = fitted(back, app: windows[i].app)
        windows[i].zoomed = false
        windows[i].fullScreen = false
        windows[i].restoreFrame = nil
    }

    /// Centres a window in the usable area (⌥⌘C).
    mutating func center(_ id: UUID) {
        guard let i = index(id) else { return }
        var f = windows[i].frame
        f.x = area.midX - f.width / 2
        f.y = area.midY - f.height / 2
        windows[i].frame = fitted(f, app: windows[i].app)
    }

    mutating func minimize(_ id: UUID) {
        guard let i = index(id) else { return }
        windows[i].minimized = true
    }

    /// Hides every window of the current space (⌘F3 / show desktop); calling again brings them back.
    mutating func toggleShowDesktop() {
        let here = windows.indices.filter { windows[$0].space == space }
        let anyVisible = here.contains { !windows[$0].minimized }
        for i in here { windows[i].minimized = anyVisible }
    }

    /// Arranges every visible window of this space with a layout.
    mutating func tile(_ layout: TileLayout) {
        let ids = visible.sorted { $0.z > $1.z }.map(\.id)
        let frames = layout.frames(count: ids.count, in: area)
        for (id, frame) in zip(ids, frames) {
            guard let i = index(id) else { continue }
            if windows[i].restoreFrame == nil { windows[i].restoreFrame = windows[i].frame }
            windows[i].frame = frame
            windows[i].zoomed = false
            windows[i].fullScreen = false
        }
    }

    // MARK: Spaces

    mutating func goToSpace(_ index: Int) {
        space = index.clamped(0, spaceCount - 1)
    }

    mutating func nextSpace() { goToSpace(space + 1) }
    mutating func previousSpace() { goToSpace(space - 1) }

    mutating func addSpace() {
        guard spaceCount < Self.maxSpaces else { return }
        spaceCount += 1
    }

    /// Removes a desktop; its windows move to the one before it.
    mutating func removeSpace(_ index: Int) {
        guard spaceCount > 1, index < spaceCount else { return }
        for i in windows.indices {
            if windows[i].space == index { windows[i].space = max(0, index - 1) }
            else if windows[i].space > index { windows[i].space -= 1 }
        }
        spaceCount -= 1
        space = min(space, spaceCount - 1)
    }

    mutating func moveWindow(_ id: UUID, toSpace target: Int) {
        guard let i = index(id) else { return }
        windows[i].space = target.clamped(0, spaceCount - 1)
    }

    // MARK: Overview (Mission Control)

    /// Thumbnail frames for every visible window, laid out in a grid that keeps each window's shape.
    func overviewFrames(in box: DRect, gap: Double = 28) -> [(UUID, DRect)] {
        let list = visible
        guard !list.isEmpty else { return [] }
        let columns = Int(Double(list.count).squareRoot().rounded(.up))
        let rows = Int((Double(list.count) / Double(columns)).rounded(.up))
        let cellW = (box.width - gap * Double(columns + 1)) / Double(columns)
        let cellH = (box.height - gap * Double(rows + 1)) / Double(rows)
        return list.enumerated().map { n, w in
            let col = n % columns, row = n / columns
            let cell = DRect(x: box.x + gap + Double(col) * (cellW + gap), y: box.y + gap + Double(row) * (cellH + gap), width: cellW, height: cellH)
            let k = min(cell.width / w.frame.width, cell.height / w.frame.height, 1)
            let size = DSize(width: w.frame.width * k, height: w.frame.height * k)
            return (w.id, DRect(x: cell.midX - size.width / 2, y: cell.midY - size.height / 2, width: size.width, height: size.height))
        }
    }

    // MARK: Misc

    mutating func rename(_ id: UUID, to title: String) {
        guard let i = index(id) else { return }
        windows[i].title = title
    }

    mutating func setDocument(_ id: UUID, _ document: String?) {
        guard let i = index(id) else { return }
        windows[i].document = document
    }

    private func index(_ id: UUID) -> Int? { windows.firstIndex { $0.id == id } }
}

/// Which sides a resize drag pulls.
struct ResizeEdge: Hashable, Sendable {
    var left = false, right = false, top = false, bottom = false

    static let leftEdge = ResizeEdge(left: true)
    static let rightEdge = ResizeEdge(right: true)
    static let topEdge = ResizeEdge(top: true)
    static let bottomEdge = ResizeEdge(bottom: true)
    static let topLeft = ResizeEdge(left: true, top: true)
    static let topRight = ResizeEdge(right: true, top: true)
    static let bottomLeft = ResizeEdge(left: true, bottom: true)
    static let bottomRight = ResizeEdge(right: true, bottom: true)

    static let all: [(String, ResizeEdge)] = [
        ("l", leftEdge), ("r", rightEdge), ("t", topEdge), ("b", bottomEdge),
        ("tl", topLeft), ("tr", topRight), ("bl", bottomLeft), ("br", bottomRight),
    ]
}

/// What the Dock, the menu bar and the iPhone show about windows. It changes when a window opens,
/// closes, minimises, goes full screen or comes to the front — never while one is dragged or resized —
/// so those views stay still during a drag instead of being worked out again on every frame.
struct WindowSummary: Equatable, Sendable {
    var running: [AppID] = []
    var history: [AppID] = []
    var minimized: [DesktopWindow] = []
    var focusedApp: AppID?
    var focusedID: UUID?
    var focusedFullScreen = false
    var windowCount = 0
    var space = 0
    var spaceCount = 3
    var slidesPresenting = false

    init() {}

    init(_ wm: WindowManager) {
        running = wm.runningApps
        history = wm.history
        minimized = wm.minimized
        let front = wm.focused
        focusedApp = front?.app
        focusedID = front?.id
        focusedFullScreen = front?.fullScreen ?? false
        windowCount = wm.windows.count
        space = wm.space
        spaceCount = wm.spaceCount
        slidesPresenting = wm.windows.contains { $0.app == .slides && $0.fullScreen }
    }

    func isRunning(_ app: AppID) -> Bool { running.contains(app) }

    /// Recently used apps that are neither running nor pinned (same rule as `WindowManager.dockRecents`).
    func recents(pinned: [AppID], limit: Int = 3) -> [AppID] {
        Array(history.filter { !running.contains($0) && !pinned.contains($0) && $0 != .trash }.prefix(limit))
    }
}
