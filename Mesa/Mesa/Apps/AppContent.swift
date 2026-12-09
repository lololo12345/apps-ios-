import SwiftUI

/// The inside of a window, by app. Equatable on what the content actually uses, so moving or resizing
/// a window (which changes its frame 120 times a second) never re-evaluates the app's views.
struct AppContentView: View, Equatable {
    let window: DesktopWindow

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.window.id == b.window.id && a.window.app == b.window.app && a.window.title == b.window.title
            && a.window.document == b.window.document && a.window.fullScreen == b.window.fullScreen
    }

    var body: some View {
        switch window.app {
        case .browser: BrowserWindow(window: window)
        case .notes: NotesWindow(window: window)
        case .files: FilesWindow(window: window)
        case .trash: TrashWindow()
        case .photos: PhotosWindow(window: window)
        case .video: VideoWindow()
        case .music: MusicWindow()
        case .calculator: CalculatorWindow()
        case .calendar: CalendarWindow(window: window)
        case .reminders: RemindersWindow(window: window)
        case .clock: ClockWindow(window: window)
        case .weather: WeatherWindow()
        case .terminal: TerminalWindow(window: window)
        case .whiteboard: WhiteboardWindow()
        case .slides: SlidesWindow(window: window)
        case .monitor: MonitorWindow()
        case .minesweeper: MinesweeperWindow(window: window)
        case .game2048: Game2048Window(window: window)
        case .solitaire: SolitaireWindow(window: window)
        case .settings: SettingsWindow(window: window)
        case .textEdit: TextEditWindow(window: window)
        case .preview: PreviewWindow(window: window)
        case .maps: MapsWindow(window: window)
        case .sheet: SheetWindow(window: window)
        case .recorder: RecorderWindow()
        case .contacts: ContactsWindow(window: window)
        case .radio: RadioWindow(window: window)
        }
    }
}

extension AppID {
    /// Apps whose window has a macOS 26 floating sidebar (full height, traffic lights on top of it).
    var sidebarWidth: CGFloat? {
        switch self {
        case .notes: 190
        case .files: 180
        case .settings: 220
        case .maps: 266
        case .contacts: 250
        default: nil
        }
    }
}

private struct ToolbarInsetKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    /// Height of the title row the content must leave free (only apps with a full-height sidebar get it).
    var toolbarInset: CGFloat {
        get { self[ToolbarInsetKey.self] }
        set { self[ToolbarInsetKey.self] = newValue }
    }
}

/// Floating glass sidebar inset from the window edges (macOS 26).
struct DeskSidebar<Content: View>: View {
    var width: CGFloat = 190
    var tint: Color = .accentColor
    @ViewBuilder let content: () -> Content

    @Environment(\.toolbarInset) private var inset
    @Environment(\.colorScheme) private var scheme
    @Environment(\.deskLook) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            content()
            Spacer(minLength: 0)
        }
        .labelStyle(SidebarLabelStyle(tint: tint))
        .padding(.horizontal, 8)
        .padding(.top, inset + 2)
        .padding(.bottom, 8)
        .frame(width: width)
        .frame(maxHeight: .infinity)
        .background {
            // macOS 26 sidebar: a floating pane with a light glass rim. With «Cristal en las ventanas» it is
            // real Liquid Glass over a hole in the window body, so the desktop shows through it, refracted;
            // otherwise it is painted (no backdrop sampling at all).
            let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            if look.windowGlass && !look.solid {
                let theme = scheme == .dark ? Color(hex32: 0x1C1C20) : Color(hex32: 0xF4F4F7)
                Color.clear
                    .glassEffect(.regular.tint(theme.opacity(look.glass.cleanGlass ? 0.2 : 0.42)), in: shape)
                    .overlay(GlassSheen(shape: shape, strength: 0.9))
                    .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.4 : 0.9), .white.opacity(0.06), .white.opacity(scheme == .dark ? 0.2 : 0.6)],
                                                               startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.9))
            } else {
            ZStack {
                shape.fill(scheme == .dark ? Color(hex32: 0x313134) : Color(hex32: 0xE4E4E8))
                if !look.solid {
                    shape.fill(LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.06 : 0.35), .clear], startPoint: .top, endPoint: .center))
                    shape.strokeBorder(LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.35 : 0.9), .white.opacity(0.05), .white.opacity(scheme == .dark ? 0.18 : 0.6)],
                                                      startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
                } else {
                    shape.strokeBorder(Color.primary.opacity(look.contrast ? 0.5 : 0.1), lineWidth: look.contrast ? 1 : 0.5)
                }
            }
            .background(SoftShadow(corner: 16, radius: 6, y: 2, opacity: scheme == .dark ? 0.35 : 0.08))
            }
        }
        .padding(8)
        .padding(.trailing, -8)
    }
}

/// Content next to a full-height sidebar: leaves the title row free.
struct BelowToolbar: ViewModifier {
    @Environment(\.toolbarInset) private var inset
    func body(content: Content) -> some View { content.padding(.top, inset) }
}

extension View {
    func belowToolbar() -> some View { modifier(BelowToolbar()) }
}

struct SidebarHeader: View {
    let title: String

    var body: some View {
        Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 3)
    }
}
