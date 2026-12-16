import SwiftUI
import UIKit

/// The icon on the home screen: the main one or an alternate bundled with the app.
@MainActor
enum AppIcons {
    /// UI tests never change the real icon (iOS shows an alert every time it changes): the choice lives in memory.
    private static var testing = AppIconChoice.cocktails

    static var current: AppIconChoice {
        LaunchOptions.isUITesting ? testing : AppIconChoice(iconName: UIApplication.shared.alternateIconName)
    }

    static var supported: Bool {
        LaunchOptions.isUITesting || UIApplication.shared.supportsAlternateIcons
    }

    static func set(_ choice: AppIconChoice) async throws {
        if LaunchOptions.isUITesting {
            testing = choice
            return
        }
        // Asking for the icon already on screen would still show iOS's «icon changed» alert.
        guard UIApplication.shared.alternateIconName != choice.iconName else { return }
        try await UIApplication.shared.setAlternateIconName(choice.iconName)
    }
}

/// Ajustes → Icono de la app: every icon in a grid under a glass lens that can be tapped or dragged (`LensTrack`).
///
/// The lens moves at once; iOS is asked for the icon a moment later, once per burst: a quick run of taps (or a slide
/// across the grid) changes the icon once, to the last one, with one «icon changed» alert instead of one per tap.
/// The grid never greys out while iOS works: a newer choice simply waits its turn.
struct AppIconPicker: View {
    @Binding var selection: AppIconChoice
    @Binding var failed: Bool
    /// The newest icon asked for and not yet sent to iOS.
    @State private var wanted: AppIconChoice?
    @State private var applying = false
    @Environment(\.calmMotion) private var calmMotion

    /// Small cells: lifted, the bubble grows a touch more than over the big appearance tiles.
    private static let liftScale = CGSize(width: 1.08, height: 1.06)

    var body: some View {
        LensTrack(options: AppIconChoice.allCases, selection: selection, spacing: 8, columns: 4,
                  bubble: AnyShape(TileLens.shape), liftScale: Self.liftScale,
                  select: { choice in pick(choice) },
                  label: { "Icono \($0.title)" }, identifier: { "icon.\($0.rawValue)" }) { choice, highlighted, _ in
            IconCell(choice: choice, highlighted: highlighted, chosen: choice == selection)
        } lens: { _, lifted in
            TileLens(lifted: lifted)
        }
        .disabled(!AppIcons.supported)
    }

    private func pick(_ choice: AppIconChoice) {
        failed = false
        withAnimation(calmMotion ? .smooth(duration: 0.2) : .bouncy(duration: 0.42, extraBounce: 0.1)) {
            selection = choice
        }
        wanted = choice
        // A change already under way picks up the newest wish when it finishes.
        guard !applying else { return }
        applying = true
        Task { await apply() }
    }

    private func apply() async {
        // A short pause gathers a burst of taps into one change.
        try? await Task.sleep(for: .milliseconds(250))
        while let target = wanted {
            wanted = nil
            do {
                try await AppIcons.set(target)
            } catch {
                // iOS can be busy with the previous change: one more try a moment later.
                try? await Task.sleep(for: .milliseconds(700))
                guard wanted == nil else { continue }
                do {
                    try await AppIcons.set(target)
                } catch {
                    // Refused: the lens goes back to the icon really on the home screen.
                    if wanted == nil {
                        withAnimation(.smooth(duration: 0.25)) { selection = AppIcons.current }
                        failed = true
                    }
                }
            }
        }
        applying = false
    }
}

/// One icon of the grid: the preview with the home screen's rounded corners, a tick on the one in use and its name.
private struct IconCell: View {
    let choice: AppIconChoice
    let highlighted: Bool
    let chosen: Bool

    var body: some View {
        let corners = RoundedRectangle(cornerRadius: 13, style: .continuous)
        VStack(spacing: 6) {
            Image(choice.preview)
                .resizable()
                .interpolation(.high)
                .frame(width: 58, height: 58)
                .clipShape(corners)
                .overlay {
                    corners.strokeBorder(.white.opacity(highlighted ? 0.55 : 0.16), lineWidth: 1)
                }
                .overlay(alignment: .topTrailing) {
                    if chosen {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 18, weight: .bold))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Neon.violet)
                            .background(Circle().fill(.white).padding(3))
                            .offset(x: 6, y: -6)
                            .transition(.scale(scale: 0.4).combined(with: .opacity))
                    }
                }
                .scaleEffect(highlighted ? 1 : 0.9)
            Text(choice.title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(highlighted ? Color.primary : Color.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 2)
        .motion(.snappy(duration: 0.22), value: highlighted)
        .motion(.bouncy(duration: 0.35), value: chosen)
        .contentShape(.rect)
    }
}
