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

/// Ajustes → Icono de la app: the icons side by side; a tinted glass lens flows to the one on the home screen.
struct AppIconPicker: View {
    @Binding var selection: AppIconChoice
    @Binding var failed: Bool
    @State private var changing = false
    @Namespace private var lens
    @Environment(\.calmMotion) private var calmMotion

    var body: some View {
        // No GlassEffectContainer: it would draw the lens above the icon it sits behind.
        HStack(spacing: 12) {
            ForEach(AppIconChoice.allCases) { choice in
                option(choice)
            }
        }
        .disabled(changing || !AppIcons.supported)
    }

    private func option(_ choice: AppIconChoice) -> some View {
        let selected = choice == selection
        return Button {
            pick(choice)
        } label: {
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
                            .strokeBorder(.white.opacity(selected ? 0.55 : 0.18), lineWidth: 1)
                    }
                    .scaleEffect(selected ? 1 : 0.92)
                    .accessibilityHidden(true)
                HStack(spacing: 4) {
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Neon.violet.ink)
                            .transition(.scale.combined(with: .opacity))
                    }
                    Text(choice.title)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(selected ? Color.primary : Color.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(LinearGradient(colors: [Neon.magenta.opacity(0.16), Neon.violet.opacity(0.08)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .glassEffect(.regular.tint(Neon.violet.opacity(0.22)), in: .rect(cornerRadius: 20))
                        .overlay {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(LinearGradient(colors: [Neon.magenta.opacity(0.7), .white.opacity(0.2), Neon.violet.opacity(0.5)],
                                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                        }
                        .matchedGeometryEffect(id: "lens", in: lens)
                }
            }
            .contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Icono \(choice.title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("icon.\(choice.rawValue)")
    }

    private func pick(_ choice: AppIconChoice) {
        guard choice != selection, !changing else { return }
        Haptics.select()
        changing = true
        failed = false
        Task {
            do {
                try await AppIcons.set(choice)
                withAnimation(calmMotion ? .smooth(duration: 0.2) : .bouncy(duration: 0.42, extraBounce: 0.1)) {
                    selection = choice
                }
            } catch {
                failed = true
            }
            changing = false
        }
    }
}
