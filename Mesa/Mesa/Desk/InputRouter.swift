import SwiftUI

/// Turns pointer events (from the iPhone trackpad, or touches in the preview) into clicks, drags,
/// scrolls and right-clicks on whatever is under the pointer.
@MainActor
final class InputRouter {
    private unowned let desk: Desk
    private var pressTarget: (String, HitRegistry.Entry)?
    private var pressStart = CGPoint.zero
    private var dragging = false
    private var scrolling = false
    private var lastClick: (id: String, time: Date)?
    private var longPress: Task<Void, Never>?
    private var cancelledByLongPress = false
    private var shake = ShakeDetector()
    private var cornerTask: Task<Void, Never>?
    private var cornerArmed: HotCorner?
    private var cornerFired = false

    init(desk: Desk) {
        self.desk = desk
    }

    private var pointer: PointerState { desk.pointer }

    // MARK: Pointer moves

    /// Relative move (trackpad).
    func move(by delta: CGSize) {
        if desk.settings.shakeToFind, shake.add(dx: delta.width, at: Date().timeIntervalSinceReferenceDate) {
            findPointer()
        }
        let p = pointer.location
        moveTo(CGPoint(x: p.x + delta.width, y: p.y + delta.height))
    }

    /// Absolute move (touch preview).
    func moveTo(_ p: CGPoint) {
        let clamped = CGPoint(x: min(max(0, p.x), desk.size.width - 1), y: min(max(0, p.y), desk.size.height - 1))
        let delta = CGSize(width: clamped.x - pointer.location.x, height: clamped.y - pointer.location.y)
        pointer.location = clamped
        pointer.lastMove = Date()
        if !pointer.visible { pointer.visible = true }
        desk.noteActivity()
        if pointer.pressed, !cancelledByLongPress {
            if !dragging && !scrolling && hypot(clamped.x - pressStart.x, clamped.y - pressStart.y) > 5 {
                longPress?.cancel()
                beginDrag()
            }
            if dragging {
                pressTarget?.1.handlers.drag?(.changed(clamped, delta))
            } else if scrolling {
                scroll(by: CGSize(width: -delta.width, height: -delta.height))
            }
        } else {
            updateHover()
        }
        updateDockReveal()
        updateDockFocus()
        updateMenuBarReveal()
        updateHotCorner()
    }

    private func updateDockFocus() {
        let p = pointer.location
        let base = desk.settings.dockIconSize
        let vertical = desk.settings.dockEdge != .bottom
        let across: Double = switch desk.settings.dockEdge {
        case .bottom: desk.size.height - p.y
        case .left: p.x
        case .right: desk.size.width - p.x
        }
        let near = desk.overlay != .launcher && across < base * (1 + desk.settings.dockMagnifyAmount) + 30
        let value: Double? = near ? (vertical ? p.y : p.x) : nil
        if value != desk.dockFocus { desk.dockFocus = value }
    }

    /// Makes the pointer big for a moment so it is easy to spot.
    private func findPointer() {
        guard !desk.pointerBoost else { return }
        desk.pointerBoost = true
        Task { [weak desk] in
            try? await Task.sleep(for: .seconds(1.1))
            desk?.pointerBoost = false
        }
    }

    private func updateMenuBarReveal() {
        let hide = desk.settings.menuBarAutoHide && desk.openMenu == nil
            && pointer.location.y > (desk.menuBarHidden ? 4 : Desk.menuBarHeight + 12)
        if hide != desk.menuBarHidden {
            withAnimation(.spring(duration: 0.3, bounce: 0.1)) { desk.menuBarHidden = hide }
        }
    }

    /// Esquinas activas: pushing the pointer into a corner and holding it there for a moment runs its action.
    /// It fires once until the pointer leaves the corner (no repeats while it rests there).
    private func updateHotCorner() {
        let p = pointer.location
        let corner = pointer.pressed || desk.locked ? nil
            : HotCorner.at(p.x, p.y, width: desk.size.width - 1, height: desk.size.height - 1, margin: 1.5)
        guard corner != cornerArmed else { return }
        cornerArmed = corner
        cornerTask?.cancel()
        cornerFired = false
        guard let corner, desk.settings.action(for: corner) != .none else { return }
        cornerTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(220))
            guard let self, !Task.isCancelled, self.cornerArmed == corner, !self.cornerFired else { return }
            self.cornerFired = true
            self.desk.runHotCorner(self.desk.settings.action(for: corner))
        }
    }

    private func beginDrag() {
        guard let target = pressTarget else { return }
        if target.1.handlers.drag != nil {
            dragging = true
            target.1.handlers.drag?(.began(pressStart))
        } else if directTouch {
            // In the touch preview a drag on content scrolls it, like on the iPhone.
            scrolling = true
        }
    }

    /// Touches in the preview behave like an iPhone: drags on content scroll. With the trackpad
    /// (pointer mode) a pressed drag selects/moves instead.
    var directTouch = false

    private func updateHover() {
        let id = desk.hits.top(at: pointer.location)?.0
        if pointer.hovered != id {
            desk.hover.move(from: pointer.hovered, to: id)
            pointer.hovered = id
            // Like on a Mac: with a menu open, sliding along the menu bar opens the menu under the pointer.
            if let id, desk.openMenu != nil, id.hasPrefix("menubar.menu."), let i = Int(id.dropFirst("menubar.menu.".count)),
               desk.openMenu != i {
                withAnimation(.snappy(duration: 0.12)) { desk.openMenu = i }
            }
        }
        let shape: PointerShape
        if let id {
            if id.hasSuffix(".resize.l") || id.hasSuffix(".resize.r") { shape = .resizeH }
            else if id.hasSuffix(".resize.t") || id.hasSuffix(".resize.b") { shape = .resizeV }
            else if id.contains(".resize.") { shape = .resizeDiagonal }
            else if id.hasSuffix(".text") { shape = .text }
            else if desk.hits.entries[id]?.handlers.hoverable == true { shape = .hand }
            else { shape = .arrow }
        } else {
            shape = .arrow
        }
        if pointer.shape != shape { pointer.shape = shape }
    }

    private func updateDockReveal() {
        guard desk.settings.dockAutoHide else { return }
        let p = pointer.location
        let near: Bool
        switch desk.settings.dockEdge {
        case .bottom: near = p.y > desk.size.height - (desk.dockHidden ? 6 : desk.dockThickness + 16)
        case .left: near = p.x < (desk.dockHidden ? 6 : desk.dockThickness + 16)
        case .right: near = p.x > desk.size.width - (desk.dockHidden ? 6 : desk.dockThickness + 16)
        }
        if near == desk.dockHidden {
            withAnimation(.spring(duration: 0.35, bounce: 0.15)) { desk.dockHidden = !near }
        }
    }

    // MARK: Buttons

    func down() {
        desk.noteActivity()
        desk.showClick(at: pointer.location)
        pointer.pressed = true
        pressStart = pointer.location
        dragging = false
        scrolling = false
        cancelledByLongPress = false
        pressTarget = desk.hits.top(at: pointer.location)
        // Clicking a window anywhere brings it forward (menus and overlays aside).
        if let target = pressTarget, target.1.layer < DeskLayer.dock, target.1.layer >= DeskLayer.windowBase,
           let w = desk.wm.window(at: DPoint(x: pressStart.x, y: pressStart.y)) {
            desk.focusWindow(w.id)
        }
        if directTouch {
            longPress?.cancel()
            longPress = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(550))
                guard let self, !Task.isCancelled, self.pointer.pressed, !self.dragging, !self.scrolling else { return }
                self.cancelledByLongPress = true
                self.rightClick()
            }
        }
    }

    func up() {
        longPress?.cancel()
        pointer.pressed = false
        defer {
            pressTarget = nil
            dragging = false
            scrolling = false
        }
        if cancelledByLongPress { return }
        if dragging {
            pressTarget?.1.handlers.drag?(.ended(pointer.location))
            return
        }
        if scrolling { return }
        click()
    }

    /// A full click at the pointer (tap on the trackpad).
    func click() {
        let target = pressTarget ?? desk.hits.top(at: pointer.location)
        dismissMenusIfOutside(target?.1.layer)
        guard let (id, entry) = target else {
            clickedEmptyDesktop()
            return
        }
        if entry.layer < DeskLayer.dock, entry.layer >= DeskLayer.windowBase,
           let w = desk.wm.window(at: DPoint(x: pointer.location.x, y: pointer.location.y)) {
            desk.focusWindow(w.id)
        }
        let local = CGPoint(x: pointer.location.x - entry.frame.minX, y: pointer.location.y - entry.frame.minY)
        let now = Date()
        if let last = lastClick, last.id == id, now.timeIntervalSince(last.time) < desk.settings.doubleClickSpeed, let dbl = entry.handlers.doubleClick {
            lastClick = nil
            dbl(local)
            return
        }
        lastClick = (id, now)
        if entry.handlers.click == nil, entry.layer < DeskLayer.windowBase {
            clickedEmptyDesktop()
        }
        entry.handlers.click?(local)
    }

    func doubleClick() {
        guard let (_, entry) = desk.hits.top(at: pointer.location) else { return }
        let local = CGPoint(x: pointer.location.x - entry.frame.minX, y: pointer.location.y - entry.frame.minY)
        if let d = entry.handlers.doubleClick { d(local) } else { entry.handlers.click?(local) }
    }

    /// Tapping on nothing closes menus, unfocuses text and clears the icon selection.
    private func clickedEmptyDesktop() {
        if desk.focus != nil, desk.focus != .spotlight { desk.focus = nil }
        if !desk.selection.isEmpty { desk.selection = [] }
    }

    private func dismissMenusIfOutside(_ layer: Double?) {
        let l = layer ?? -1
        if desk.contextMenu != nil, l < DeskLayer.menu { withAnimation(.smooth(duration: 0.15)) { desk.contextMenu = nil } }
        if desk.openMenu != nil, l < DeskLayer.menuBar { withAnimation(.smooth(duration: 0.15)) { desk.openMenu = nil } }
        if let o = desk.overlay, l < DeskLayer.panel, [.controlCenter, .notificationCenter].contains(o) {
            withAnimation(.smooth(duration: 0.2)) { desk.overlay = nil }
        }
    }

    func rightClick() {
        desk.noteActivity()
        let p = pointer.location
        guard let (_, entry) = desk.hits.top(at: p, where: { $0.rightClick != nil }) else { return }
        let entries = entry.handlers.rightClick?() ?? []
        guard !entries.isEmpty else { return }
        withAnimation(.spring(duration: 0.25, bounce: 0.2)) {
            desk.openMenu = nil
            desk.contextMenu = ContextMenuState(location: p, entries: entries)
        }
    }

    // MARK: Scroll

    func scroll(by delta: CGSize) {
        desk.noteActivity()
        guard let (_, entry) = desk.hits.top(at: pointer.location, where: { $0.scroll != nil }) else { return }
        entry.handlers.scroll?(delta)
    }

    // MARK: Drag with the trackpad (press-and-hold then move)

    /// Long-press on the trackpad starts a drag at the pointer; moves continue it.
    func beginHeldDrag() {
        down()
        pressStart = pointer.location
        beginDrag()
    }
}

extension Desk {
    var input: InputRouter {
        if let r = routerStorage { return r }
        let r = InputRouter(desk: self)
        routerStorage = r
        return r
    }
}
