import SwiftUI

/// The whole desktop, drawn at `canvas` points. On the monitor it fills the screen; in the iPhone
/// preview it is scaled down and touches act as the pointer (`directTouch`).
struct DesktopView: View {
    let canvas: CGSize
    var directTouch = false

    var body: some View {
        let desk = Desk.shared
        ZStack(alignment: .topLeading) {
            WallpaperView()
            if desk.settings.showWidgets { WidgetsLayer() }
            if desk.settings.showDesktopIcons { DesktopIconsLayer() }
            DesktopBackgroundHit()
            WindowsLayer()
            SnapPreviewLayer()
            if !hideChrome { MenuBarView().transition(.move(edge: .top).combined(with: .opacity)) }
            // Like Launchpad, «Todas las apps» takes the whole screen: the Dock steps aside.
            if !hideChrome && desk.overlay != .launcher { DockView().transition(.opacity) }
            OverlaysLayer()
            BannerLayer()
            ContextMenuLayer()
            if desk.locked { LockScreenView().transition(.opacity) }
            if desk.settings.dimming > 0.01 {
                Color.black.opacity(desk.settings.dimming * 0.7).allowsHitTesting(false)
            }
            if desk.screenshotFlash { Color.white.opacity(0.85).allowsHitTesting(false) }
            if !directTouch { PointerView() }
            if directTouch { TouchCaptureLayer() }
        }
        .frame(width: canvas.width, height: canvas.height, alignment: .topLeading)
        .clipped()
        .coordinateSpace(.named(deskSpace))
        .environment(\.colorScheme, desk.settings.theme == .dark ? .dark : .light)
        .tint(Palette.accent)
        .onAppear {
            desk.setSize(canvas)
            desk.input.directTouch = directTouch
            desk.services.start()
        }
        .onChange(of: canvas) { _, new in desk.setSize(new) }
        .onChange(of: directTouch) { _, new in desk.input.directTouch = new }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("desktop")
    }

    /// A focused full-screen window hides the menu bar and the dock.
    private var hideChrome: Bool {
        Desk.shared.wm.focused?.fullScreen == true && Desk.shared.overlay == nil
    }
}

// MARK: - Wallpaper

struct WallpaperView: View {
    var body: some View {
        let desk = Desk.shared
        TimelineView(.periodic(from: .now, by: 300)) { ctx in
            let hour = Calendar.current.component(.hour, from: ctx.date)
            let wp = desk.settings.currentWallpaper(hour: hour)
            WallpaperCanvas(wallpaper: wp, light: desk.settings.theme == .light)
                .animation(.smooth(duration: 1.2), value: wp.name)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

struct WallpaperCanvas: View {
    let wallpaper: Wallpaper
    var light = false

    var body: some View {
        GeometryReader { geo in
            let side = max(geo.size.width, geo.size.height)
            ZStack {
                (light ? Color(hex32: 0xEEF3FF) : Color(hex32: wallpaper.base))
                glow(0, at: UnitPoint(x: 0.15, y: 0.2), radius: side * 0.62, opacity: light ? 0.45 : 0.75)
                glow(1, at: UnitPoint(x: 0.85, y: 0.3), radius: side * 0.55, opacity: light ? 0.4 : 0.6)
                glow(2, at: UnitPoint(x: 0.55, y: 0.95), radius: side * 0.6, opacity: light ? 0.38 : 0.55)
                // Soft vignette keeps windows readable at the edges.
                RadialGradient(colors: [.clear, .black.opacity(light ? 0.04 : 0.35)], center: .center, startRadius: side * 0.3, endRadius: side * 0.85)
            }
        }
    }

    private func glow(_ i: Int, at center: UnitPoint, radius: CGFloat, opacity: Double) -> some View {
        let color = Color(hex32: wallpaper.glows[i % wallpaper.glows.count])
        return RadialGradient(colors: [color.opacity(opacity), color.opacity(opacity * 0.35), .clear], center: center, startRadius: 0, endRadius: radius)
    }
}

// MARK: - Desktop background (click to deselect, drag to select, right-click menu)

struct DesktopBackgroundHit: View {
    @State private var bandStart: CGPoint?

    var body: some View {
        let desk = Desk.shared
        Color.clear
            .contentShape(Rectangle())
            .hit("desktop.background", click: { _ in
                desk.selection = []
                if desk.focus != .spotlight { desk.focus = nil }
            }, rightClick: {
                desktopMenu(at: desk.pointer.location)
            }, drag: { phase in
                switch phase {
                case .began(let p):
                    bandStart = p
                    desk.rubberBand = CGRect(origin: p, size: .zero)
                case .changed(let p, _):
                    guard let s = bandStart else { return }
                    let rect = CGRect(x: min(s.x, p.x), y: min(s.y, p.y), width: abs(p.x - s.x), height: abs(p.y - s.y))
                    desk.rubberBand = rect
                    desk.selection = IconGrid.selection(desk.items.filter { !$0.trashed && $0.parent == nil },
                                                        in: DRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height))
                case .ended:
                    bandStart = nil
                    withAnimation(.smooth(duration: 0.2)) { desk.rubberBand = nil }
                }
            })
            .hitLayer(DeskLayer.desktop)
            .overlay(alignment: .topLeading) {
                if let r = desk.rubberBand {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.accentColor.opacity(0.15))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.accentColor.opacity(0.7), lineWidth: 1))
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                        .allowsHitTesting(false)
                }
            }
    }

    private func desktopMenu(at p: CGPoint) -> [MenuEntry] {
        let desk = Desk.shared
        return [
            MenuEntry(title: "Nueva carpeta", symbol: "folder.badge.plus") { desk.newFolder(at: p) },
            MenuEntry(title: "Nueva nota", symbol: "square.and.pencil") { desk.newNote() },
            .divider,
            MenuEntry(title: "Cambiar fondo…", symbol: "photo.on.rectangle") { desk.toggle(.wallpaperPicker) },
            MenuEntry(title: "Ordenar iconos", symbol: "square.grid.3x3") { desk.arrangeIcons() },
            MenuEntry(title: desk.settings.showWidgets ? "Ocultar widgets" : "Mostrar widgets", symbol: "rectangle.3.group") {
                withAnimation(.smooth) { desk.settings.showWidgets.toggle() }
            },
            MenuEntry(title: "Organizar ventanas", symbol: "rectangle.split.2x2") { desk.perform(.tileAll) },
            .divider,
            MenuEntry(title: "Ajustes del escritorio…", symbol: "gearshape") { desk.open(.settings) },
        ]
    }
}

// MARK: - Snap preview

struct SnapPreviewLayer: View {
    var body: some View {
        let desk = Desk.shared
        if let zone = desk.snapPreview {
            let f = zone.frame(in: desk.usableArea)
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.accentColor.opacity(0.12))
                .deskGlass(16, tint: .accentColor, border: 0.4)
                .frame(width: f.width, height: f.height)
                .offset(x: f.x, y: f.y)
                .allowsHitTesting(false)
                .transition(.scale(scale: 0.96).combined(with: .opacity))
        }
    }
}

// MARK: - Pointer

struct PointerView: View {
    var body: some View {
        let pointer = Desk.shared.pointer
        let scale = Desk.shared.settings.pointerSize
        Group {
            switch pointer.shape {
            case .arrow:
                Image(systemName: "cursorarrow")
                    .font(.system(size: 22 * scale, weight: .regular))
                    .offset(x: 6 * scale, y: 10 * scale)
            case .hand:
                Image(systemName: "hand.point.up.left.fill")
                    .font(.system(size: 21 * scale))
                    .offset(x: 4 * scale, y: 9 * scale)
            case .move:
                Image(systemName: "arrow.up.and.down.and.arrow.left.and.right").font(.system(size: 18 * scale, weight: .bold))
            case .resizeH:
                Image(systemName: "arrow.left.and.right").font(.system(size: 18 * scale, weight: .bold))
            case .resizeV:
                Image(systemName: "arrow.up.and.down").font(.system(size: 18 * scale, weight: .bold))
            case .resizeDiagonal:
                Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 16 * scale, weight: .bold))
            case .text:
                Image(systemName: "character.cursor.ibeam").font(.system(size: 20 * scale, weight: .medium))
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.9), radius: 0.6)
        .shadow(color: .black.opacity(0.45), radius: 3, y: 2)
        .scaleEffect(pointer.pressed ? 0.88 : 1)
        .position(pointer.location)
        .opacity(pointer.visible ? 1 : 0)
        .animation(.easeOut(duration: 0.25), value: pointer.visible)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Touch capture (preview on the iPhone)

/// In the iPhone preview, fingers are the pointer: tap = click, drag = drag/scroll, hold = right click.
struct TouchCaptureLayer: View {
    @State private var touching = false

    var body: some View {
        let input = Desk.shared.input
        Color.clear
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named(deskSpace))
                    .onChanged { value in
                        if !touching {
                            touching = true
                            input.moveTo(value.startLocation)
                            input.down()
                        }
                        input.moveTo(value.location)
                    }
                    .onEnded { value in
                        input.moveTo(value.location)
                        input.up()
                        touching = false
                    }
            )
            .accessibilityHidden(true)
    }
}
