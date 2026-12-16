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

/// Ajustes → Icono de la app: the icons side by side under a glass lens that can be tapped or dragged (`LensTrack`).
struct AppIconPicker: View {
    @Binding var selection: AppIconChoice
    @Binding var failed: Bool
    @State private var changing = false
    @Environment(\.calmMotion) private var calmMotion

    var body: some View {
        LensTrack(options: AppIconChoice.allCases, selection: selection, spacing: 12,
                  bubble: AnyShape(TileLens.shape), liftScale: TileLens.liftScale,
                  select: { choice in pick(choice) },
                  label: { "Icono \($0.title)" }, identifier: { "icon.\($0.rawValue)" }) { choice, highlighted, _ in
            option(choice, highlighted: highlighted)
        } lens: { _, lifted in
            TileLens(lifted: lifted)
        }
        .disabled(changing || !AppIcons.supported)
    }

    private func option(_ choice: AppIconChoice, highlighted: Bool) -> some View {
        VStack(spacing: 8) {
            Image(choice.preview)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 64, height: 64)
                // The same rounded square as the home screen.
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(.white.opacity(highlighted ? 0.55 : 0.18), lineWidth: 1)
                }
                .scaleEffect(highlighted ? 1 : 0.92)
            HStack(spacing: 4) {
                if choice == selection {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Neon.violet.ink)
                        .transition(.scale.combined(with: .opacity))
                }
                Text(choice.title)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(highlighted ? Color.primary : Color.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .motion(.snappy(duration: 0.22), value: highlighted)
        .contentShape(.rect)
    }

    /// The lens moves at once; if iOS refuses the icon, it goes back.
    private func pick(_ choice: AppIconChoice) {
        guard !changing else { return }
        let previous = selection
        changing = true
        failed = false
        withAnimation(calmMotion ? .smooth(duration: 0.2) : .bouncy(duration: 0.42, extraBounce: 0.1)) {
            selection = choice
        }
        Task {
            do {
                try await AppIcons.set(choice)
            } catch {
                withAnimation(.smooth(duration: 0.25)) { selection = previous }
                failed = true
            }
            changing = false
        }
    }
}
