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
            // Like Launchpad, the desktop content fades away behind «Todas las apps».
            Group {
                if desk.settings.showWidgets { WidgetsLayer() }
                if desk.settings.showDesktopIcons { DesktopIconsLayer() }
                DesktopBackgroundHit()
                WindowsLayer()
                SnapPreviewLayer()
            }
            .opacity(desk.overlay == .launcher ? 0 : 1)
            .scaleEffect(desk.overlay == .launcher ? 0.97 : 1)
            .animation(.smooth(duration: 0.3), value: desk.overlay == .launcher)
            ChromeLayer()
            OverlaysLayer()
            BannerLayer()
            ContextMenuLayer()
            if desk.locked {
                LockScreenView().transition(.asymmetric(insertion: .opacity, removal: .move(edge: .top).combined(with: .opacity)))
            }
            if desk.settings.dimming > 0.01 {
                Color.black.opacity(desk.settings.dimming * 0.7).allowsHitTesting(false)
            }
            NightShiftLayer()
            if desk.screenshotFlash { Color.white.opacity(0.85).allowsHitTesting(false) }
            if desk.settings.showClicks { ClickRippleLayer() }
            if !directTouch { PointerView() }
            if directTouch { TouchCaptureLayer() }
        }
        .frame(width: canvas.width, height: canvas.height, alignment: .topLeading)
        .clipped()
        .coordinateSpace(.named(deskSpace))
        .environment(\.colorScheme, desk.settings.theme == .dark ? .dark : .light)
        .tint(Color(hex32: desk.settings.accent.hex))
        .accentColor(Color(hex32: desk.settings.accent.hex))
        .environment(\.deskLook, DeskLook(glass: desk.settings.glassLevel, blur: desk.settings.glassBlur && !desk.savesPower, contrast: desk.settings.increaseContrast,
                                            windowGlass: desk.settings.windowGlass && desk.settings.glassBlur && !desk.savesPower && desk.settings.glassLevel.hasGlass))
        // «Reducir movimiento» and «Ahorro de energía»: every animation becomes a short fade-like ease, which also
        // means far fewer frames to draw.
        .transaction { [calm = desk.calmMotion] t in
            if calm, t.animation != nil { t.animation = .easeOut(duration: 0.12) }
        }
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

}

/// Menu bar and Dock. Kept in their own view so that moving windows (which changes the window list)
/// only re-checks this small view, not the whole desktop.
private struct ChromeLayer: View {
    var body: some View {
        let desk = Desk.shared
        // A focused full-screen window hides the menu bar and the dock.
        let hide = desk.windows.focusedFullScreen && desk.overlay == nil
        ZStack(alignment: .topLeading) {
            if !hide {
                MenuBarView()
                    .offset(y: desk.menuBarHidden ? -Desk.menuBarHeight - 4 : 0)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            // Like Launchpad, «Todas las apps» takes the whole screen: the Dock steps aside.
            if !hide && desk.overlay != .launcher { DockView().transition(.opacity) }
        }
    }
}

// MARK: - Wallpaper

struct WallpaperView: View {
    var body: some View {
        let desk = Desk.shared
        TimelineView(.periodic(from: .now, by: 300)) { ctx in
            let hour = Calendar.current.component(.hour, from: ctx.date)
            let wp = desk.settings.currentWallpaper(hour: hour)
            ZStack {
                WallpaperCanvas(wallpaper: wp, light: desk.settings.theme == .light)
                    .animation(.smooth(duration: 1.2), value: wp.name)
                if let name = desk.settings.wallpaperFile,
                   let url = desk.services.files.first(where: { $0.lastPathComponent == name }) {
                    // A photo of yours: filled, with a soft shade so windows and icons stay readable.
                    Color.clear
                        .overlay { FileImage(url: url, maxPixel: 3000, fill: true) }
                        .overlay(Color.black.opacity(desk.settings.theme == .light ? 0.0 : 0.12))
                        .clipped()
                        .transition(.opacity)
                }
            }
            .animation(.smooth(duration: 0.8), value: desk.settings.wallpaperFile)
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
            if wallpaper.waves {
                WavesWallpaper(wallpaper: wallpaper, light: light)
            } else {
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
    }

    private func glow(_ i: Int, at center: UnitPoint, radius: CGFloat, opacity: Double) -> some View {
        let color = Color(hex32: wallpaper.glows[i % wallpaper.glows.count])
        return RadialGradient(colors: [color.opacity(opacity), color.opacity(opacity * 0.35), .clear], center: center, startRadius: 0, endRadius: radius)
    }
}

/// Flowing layered bands with a bright rim on each crest (drawn once; nothing moves).
struct WavesWallpaper: View {
    let wallpaper: Wallpaper
    var light = false

    private struct Band {
        let y: Double, amp: Double, freq: Double, phase: Double, tilt: Double, color: Int, opacity: Double
    }

    private static let bands: [Band] = [
        Band(y: 0.26, amp: 0.07, freq: 2.2, phase: 0.4, tilt: 0.16, color: 0, opacity: 0.55),
        Band(y: 0.40, amp: 0.09, freq: 2.6, phase: 1.6, tilt: 0.12, color: 1, opacity: 0.50),
        Band(y: 0.54, amp: 0.08, freq: 2.0, phase: 2.8, tilt: 0.10, color: 0, opacity: 0.70),
        Band(y: 0.66, amp: 0.10, freq: 2.9, phase: 0.9, tilt: 0.08, color: 2, opacity: 0.62),
        Band(y: 0.80, amp: 0.06, freq: 2.3, phase: 2.1, tilt: 0.05, color: 1, opacity: 0.75),
    ]

    var body: some View {
        let colors = wallpaper.glows.map { Color(hex32: $0) }
        let base = Color(hex32: wallpaper.base)
        Canvas { ctx, size in
            let w = size.width, h = size.height
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: light ? [Color(hex32: 0xF4F7FF), Color(hex32: 0xDCE6FA)] : [base, Color(hex32: 0x02040B)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            for band in Self.bands {
                var edge = Path()
                let steps = 64
                for i in 0...steps {
                    let t = Double(i) / Double(steps)
                    let y = h * (band.y + band.amp * sin(band.phase + t * band.freq * .pi) - band.tilt * t)
                    if i == 0 { edge.move(to: CGPoint(x: 0, y: y)) } else { edge.addLine(to: CGPoint(x: w * t, y: y)) }
                }
                var fill = edge
                fill.addLine(to: CGPoint(x: w, y: h))
                fill.addLine(to: CGPoint(x: 0, y: h))
                fill.closeSubpath()
                let a = colors[band.color % colors.count], b = colors[(band.color + 1) % colors.count]
                let top = h * (band.y - band.amp - band.tilt)
                ctx.fill(fill, with: .linearGradient(
                    Gradient(colors: [a.opacity(band.opacity * (light ? 0.75 : 1)), b.opacity(band.opacity * 0.45), base.opacity(light ? 0 : 0.6)]),
                    startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: w * 0.4, y: h)))
                ctx.stroke(edge, with: .linearGradient(
                    Gradient(colors: [.white.opacity(0), .white.opacity(light ? 0.7 : 0.35), .white.opacity(0)]),
                    startPoint: .zero, endPoint: CGPoint(x: w, y: 0)), lineWidth: 1.2)
            }
            // A soft light from the top so the menu bar sits on a calmer area.
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                Gradient(colors: [colors[1].opacity(light ? 0.25 : 0.22), .clear]),
                center: CGPoint(x: w * 0.7, y: h * 0.1), startRadius: 0, endRadius: max(w, h) * 0.6))
        }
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
                    // Only touch the selection when it really changes: every icon watches it.
                    let picked = IconGrid.selection(desk.items.filter { !$0.trashed && $0.parent == nil },
                                                    in: DRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height))
                    if picked != desk.selection { desk.selection = picked }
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

// MARK: - Click ripples

/// A ring that grows and fades where you click (Ajustes → Trackpad y puntero → «Mostrar los clics»),
/// handy when presenting on a big screen.
struct ClickRippleLayer: View {
    var body: some View {
        let desk = Desk.shared
        ZStack(alignment: .topLeading) {
            ForEach(desk.clickRipples) { r in
                Ripple(color: Color(hex32: desk.settings.accent.hex))
                    .position(r.point)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct Ripple: View {
    let color: Color
    @State private var grown = false

    var body: some View {
        Circle()
            .strokeBorder(color, lineWidth: grown ? 1 : 4)
            .background(Circle().fill(color.opacity(grown ? 0 : 0.3)))
            .frame(width: 46, height: 46)
            .scaleEffect(grown ? 1.4 : 0.3)
            .opacity(grown ? 0 : 1)
            .onAppear { withAnimation(.easeOut(duration: 0.5)) { grown = true } }
    }
}

// MARK: - Night light

/// Warm, amber light over the whole screen (like Night Shift), always or between two hours.
struct NightShiftLayer: View {
    var body: some View {
        let s = Desk.shared.settings
        if s.nightShift {
            TimelineView(.periodic(from: .now, by: 60)) { ctx in
                let on = s.nightShiftActive(hour: Calendar.current.component(.hour, from: ctx.date))
                Color(hex32: 0xFF8A2A)
                    .opacity(on ? 0.16 + 0.36 * s.nightShiftWarmth : 0)
                    .blendMode(.multiply)
                    .animation(.smooth(duration: 1.5), value: on)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

// MARK: - Pointer

struct PointerView: View {
    var body: some View {
        let desk = Desk.shared
        let pointer = desk.pointer
        // The glyph only depends on shape/press/size: moving the pointer just repositions it.
        PointerGlyph(shape: pointer.shape, pressed: pointer.pressed, scale: desk.settings.pointerSize * (desk.pointerBoost ? 3.2 : 1),
                     color: desk.settings.pointerColor)
            .equatable()
            .position(pointer.location)
            .opacity(pointer.visible ? 1 : 0)
            .animation(.easeOut(duration: 0.25), value: pointer.visible)
            .animation(.spring(duration: 0.35, bounce: 0.3), value: desk.pointerBoost)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct PointerGlyph: View, Equatable {
    let shape: PointerShape
    let pressed: Bool
    let scale: Double
    let color: PointerColor

    var body: some View {
        Group {
            switch shape {
            case .arrow:
                MacArrow(fill: Color(hex32: color.fill), outline: Color(hex32: color.outline))
                    .frame(width: 17 * scale, height: 25 * scale)
                    .offset(x: 8.5 * scale, y: 12.5 * scale)
            case .hand:
                outlined(Image(systemName: "hand.point.up.left.fill").font(.system(size: 20 * scale)))
                    .offset(x: 3 * scale, y: 9 * scale)
            case .move:
                outlined(Image(systemName: "arrow.up.and.down.and.arrow.left.and.right").font(.system(size: 18 * scale, weight: .bold)))
            case .resizeH:
                outlined(Image(systemName: "arrow.left.and.right").font(.system(size: 18 * scale, weight: .bold)))
            case .resizeV:
                outlined(Image(systemName: "arrow.up.and.down").font(.system(size: 18 * scale, weight: .bold)))
            case .resizeDiagonal:
                outlined(Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 16 * scale, weight: .bold)))
            case .text:
                outlined(Image(systemName: "character.cursor.ibeam").font(.system(size: 20 * scale, weight: .regular)))
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 2.5, y: 1.5)
        // Rasterised once into a single layer (with room for the offsets and shadow): the pointer then only moves,
        // instead of its rims and shadow being recomputed on every frame of every movement.
        .padding(44)
        .drawingGroup()
        .padding(-44)
        .scaleEffect(pressed ? 0.9 : 1)
    }

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.shape == b.shape && a.pressed == b.pressed && a.scale == b.scale && a.color == b.color
    }

    /// Filled glyph with a contrasting rim, like the system pointers.
    private func outlined(_ image: some View) -> some View {
        let rim = Color(hex32: color.outline)
        return image
            .foregroundStyle(Color(hex32: color.fill))
            .shadow(color: rim, radius: 0.4)
            .shadow(color: rim, radius: 0.4)
            .shadow(color: rim, radius: 0.6)
    }
}

/// The classic black arrow with a white outline.
struct MacArrow: View {
    var fill: Color = .black
    var outline: Color = .white

    var body: some View {
        Canvas { ctx, size in
            let sx = size.width / 17, sy = size.height / 25
            var p = Path()
            let pts: [(Double, Double)] = [(1, 1), (1, 20.5), (5.6, 16.3), (8.6, 23.2), (11.6, 21.9), (8.7, 15.2), (14.8, 15.2)]
            p.move(to: CGPoint(x: pts[0].0 * sx, y: pts[0].1 * sy))
            for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.0 * sx, y: q.1 * sy)) }
            p.closeSubpath()
            ctx.stroke(p, with: .color(outline), style: StrokeStyle(lineWidth: 2.2 * sx, lineJoin: .round))
            ctx.fill(p, with: .color(fill))
        }
    }
}

// MARK: - Touch capture (preview on the iPhone)

/// In the iPhone preview, fingers are the pointer: tap = click, drag = drag/scroll, hold = right click.
struct TouchCaptureLayer: View {
    @State private var touching = false
    /// Resets by itself when the system cancels the touch (a notification, Control Center…), which never calls
    /// `onEnded`: without it the pointer would stay pressed and the next touch would drag whatever was under it.
    @GestureState private var active = false

    var body: some View {
        let input = Desk.shared.input
        Color.clear
            .contentShape(Rectangle())
            .onChange(of: active) { _, now in
                if !now, touching {
                    touching = false
                    input.up()
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named(deskSpace))
                    .updating($active) { _, state, _ in state = true }
                    .onChanged { value in
                        if !touching {
                            touching = true
                            input.moveTo(value.startLocation)
                            input.down()
                        }
                        input.moveTo(value.location)
                    }
                    .onEnded { value in
                        guard touching else { return }
                        touching = false
                        input.moveTo(value.location)
                        input.up()
                    }
            )
            .accessibilityHidden(true)
    }
}
