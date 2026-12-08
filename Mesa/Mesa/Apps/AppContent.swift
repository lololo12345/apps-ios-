import SwiftUI

/// The inside of a window, by app.
struct AppContentView: View {
    let window: DesktopWindow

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
        }
    }
}

/// Sidebar column used by several apps (glass, like macOS 26).
struct DeskSidebar<Content: View>: View {
    var width: CGFloat = 190
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            content()
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(width: width)
        .frame(maxHeight: .infinity)
        .background(Color.primary.opacity(0.04))
        .overlay(alignment: .trailing) { Rectangle().fill(Color.primary.opacity(0.08)).frame(width: 0.5) }
    }
}

struct SidebarHeader: View {
    let title: String

    var body: some View {
        Text(title).font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary).padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 2)
    }
}
