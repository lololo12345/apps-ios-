import SwiftUI
import UIKit

/// Teclado: the iPhone keyboard (with its dictation mic) types on the desktop, plus a row of
/// shortcuts. A physical keyboard paired with the iPhone works too, with ⌘ shortcuts.
struct KeyboardTab: View {
    @State private var active = !LaunchOptions.isUITesting
    @State private var lastTyped = ""
    @State private var pulse = 0

    private let shortcuts: [(String, KeyCombo, String)] = [
        ("Esc", KeyCombo([], .escape), "escape"),
        ("Tab", KeyCombo([], .tab), "arrow.right.to.line"),
        ("⌘Tab", KeyCombo(.command, .tab), "square.on.square"),
        ("⌘ Espacio", KeyCombo(.command, .space), "magnifyingglass"),
        ("⌘C", KeyCombo(.command, "c"), "doc.on.doc"),
        ("⌘V", KeyCombo(.command, "v"), "doc.on.clipboard"),
        ("⌘Z", KeyCombo(.command, "z"), "arrow.uturn.backward"),
        ("⌘A", KeyCombo(.command, "a"), "selection.pin.in.out"),
        ("⌘N", KeyCombo(.command, "n"), "plus.square"),
        ("⌘W", KeyCombo(.command, "w"), "xmark.square"),
        ("⌘Q", KeyCombo(.command, "q"), "power"),
        ("⌘R", KeyCombo(.command, "r"), "arrow.clockwise"),
    ]

    var body: some View {
        let desk = Desk.shared
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Escribiendo en", systemImage: "character.cursor.ibeam")
                        .font(.caption.weight(.heavy))
                        .textCase(.uppercase)
                        .foregroundStyle(Palette.accent.ink)
                    Spacer()
                    if desk.focus != nil {
                        Button("Soltar") { desk.focus = nil }
                            .font(.caption.weight(.semibold))
                            .buttonStyle(.glass)
                            .controlSize(.small)
                    }
                }
                Text(desk.focusTitle)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .contentTransition(.opacity)
                    .accessibilityIdentifier("keyboard.target")
                Text(preview(desk))
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .heroCard()

            ScrollView(.horizontal) {
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(shortcuts, id: \.0) { title, combo, symbol in
                            Button {
                                pulse += 1
                                desk.handleKey(combo)
                            } label: {
                                Label(title, systemImage: symbol).font(.footnote.weight(.semibold))
                            }
                            .buttonStyle(.glass)
                            .accessibilityIdentifier("keyboard.shortcut.\(title)")
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, Metrics.gutter, for: .scrollContent)
            .padding(.horizontal, -Metrics.gutter)

            HStack(spacing: 8) {
                arrow("arrow.left", .left)
                arrow("arrow.up", .up)
                arrow("arrow.down", .down)
                arrow("arrow.right", .right)
                Button {
                    pulse += 1
                    desk.insert("\n")
                } label: {
                    Image(systemName: "return").frame(maxWidth: .infinity, minHeight: 34)
                }
                .buttonStyle(.glassProminent)
                .accessibilityIdentifier("keyboard.return")
            }

            ZStack {
                KeyCapture(active: active, onType: { lastTyped = $0; pulse += 1 })
                    .frame(width: 1, height: 1)
                    .opacity(0.01)
                if !active {
                    Button {
                        active = true
                    } label: {
                        Label("Mostrar teclado", systemImage: "keyboard").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                }
            }
            Text("El micrófono del teclado dicta texto en el escritorio. Con un teclado físico funcionan los atajos ⌘ (⌘Tab, ⌘Espacio, ⌘1…9).")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Metrics.gutter)
        .padding(.top, 8)
        .background(AppBackground(glow: Palette.secondary).ignoresSafeArea())
        .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: pulse) { _, _ in desk.settings.clickHaptics }
        .onAppear { active = !LaunchOptions.isUITesting }
        .onDisappear {
            active = false
            // The tab may stay alive in the TabView: make sure the keyboard goes away with it.
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
    }

    private func preview(_ desk: Desk) -> String {
        if let t = desk.focusedText { return t.isEmpty ? "(vacío)" : String(t.suffix(160)) }
        return "Escribe para buscar en el escritorio o pulsa en un campo con el trackpad."
    }

    private func arrow(_ symbol: String, _ key: SpecialKey) -> some View {
        Button {
            pulse += 1
            Desk.shared.handleKey(KeyCombo([], key))
        } label: {
            Image(systemName: symbol).frame(maxWidth: .infinity, minHeight: 34)
        }
        .buttonStyle(.glass)
        .accessibilityIdentifier("keyboard.arrow.\(key.rawValue)")
    }
}

/// An invisible text input that keeps the keyboard up and forwards everything to the desktop.
struct KeyCapture: UIViewRepresentable {
    let active: Bool
    var onType: (String) -> Void = { _ in }

    func makeUIView(context: Context) -> KeyCaptureView {
        let v = KeyCaptureView()
        v.onType = onType
        return v
    }

    func updateUIView(_ v: KeyCaptureView, context: Context) {
        v.onType = onType
        if active {
            if !v.isFirstResponder { DispatchQueue.main.async { v.becomeFirstResponder() } }
        } else if v.isFirstResponder {
            v.resignFirstResponder()
        }
    }
}

final class KeyCaptureView: UIView, UIKeyInput, UITextInputTraits {
    var onType: (String) -> Void = { _ in }

    var autocorrectionType: UITextAutocorrectionType = .no
    var autocapitalizationType: UITextAutocapitalizationType = .sentences
    var spellCheckingType: UITextSpellCheckingType = .no
    var smartQuotesType: UITextSmartQuotesType = .no
    var smartDashesType: UITextSmartDashesType = .no
    var keyboardAppearance: UIKeyboardAppearance = .default
    var returnKeyType: UIReturnKeyType = .default

    override var canBecomeFirstResponder: Bool { true }
    var hasText: Bool { true }

    func insertText(_ text: String) {
        Desk.shared.insert(text)
        onType(text)
    }

    func deleteBackward() {
        Desk.shared.deleteBackward()
        onType("⌫")
    }

    // Physical keyboard: modifiers, arrows, Esc and Tab become desktop shortcuts.
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var handled = false
        for press in presses {
            guard let key = press.key else { continue }
            if key.keyCode == .keyboardLeftGUI || key.keyCode == .keyboardRightGUI {
                Desk.shared.commandHeld = true
                continue
            }
            if let combo = Self.combo(for: key) {
                Desk.shared.handleKey(combo)
                handled = true
                if Self.repeats(key.keyCode) { startRepeat(combo, key: key.keyCode) }
            }
        }
        if !handled { super.pressesBegan(presses, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        released(presses, commit: true)
        super.pressesEnded(presses, with: event)
    }

    /// A press can also be cancelled (the app goes to the background with ⌘ held, a system shortcut…): ⌘ must
    /// not stay «held», or the app switcher would never close by itself again.
    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        released(presses, commit: false)
        super.pressesCancelled(presses, with: event)
    }

    private func released(_ presses: Set<UIPress>, commit: Bool) {
        for press in presses {
            guard let key = press.key else { continue }
            if key.keyCode == .keyboardLeftGUI || key.keyCode == .keyboardRightGUI {
                Desk.shared.commandHeld = false
                if commit { Desk.shared.commitSwitcher() }
            }
            if key.keyCode == repeatingKey { stopRepeat() }
        }
    }

    // MARK: Key repeat (arrows held down move the selection, the map, the slides… like on a Mac)

    private var repeatTask: Task<Void, Never>?
    private var repeatingKey: UIKeyboardHIDUsage?

    private static func repeats(_ code: UIKeyboardHIDUsage) -> Bool {
        [.keyboardLeftArrow, .keyboardRightArrow, .keyboardUpArrow, .keyboardDownArrow].contains(code)
    }

    private func startRepeat(_ combo: KeyCombo, key: UIKeyboardHIDUsage) {
        stopRepeat()
        repeatingKey = key
        repeatTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(420))
            while !Task.isCancelled {
                Desk.shared.handleKey(combo)
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    private func stopRepeat() {
        repeatTask?.cancel()
        repeatTask = nil
        repeatingKey = nil
    }

    override func resignFirstResponder() -> Bool {
        stopRepeat()
        Desk.shared.commandHeld = false
        return super.resignFirstResponder()
    }

    /// Only keys that are not plain typing (those arrive through `insertText`).
    static func combo(for key: UIKey) -> KeyCombo? {
        var mods: KeyModifiers = []
        if key.modifierFlags.contains(.command) { mods.insert(.command) }
        if key.modifierFlags.contains(.shift) { mods.insert(.shift) }
        if key.modifierFlags.contains(.alternate) { mods.insert(.option) }
        if key.modifierFlags.contains(.control) { mods.insert(.control) }
        let special: SpecialKey?
        switch key.keyCode {
        case .keyboardTab: special = .tab
        case .keyboardEscape: special = .escape
        case .keyboardLeftArrow: special = .left
        case .keyboardRightArrow: special = .right
        case .keyboardUpArrow: special = .up
        case .keyboardDownArrow: special = .down
        case .keyboardF3: special = .f3
        case .keyboardSpacebar: special = mods.isEmpty ? nil : .space
        case .keyboardReturnOrEnter: special = mods.isEmpty ? nil : .enter
        case .keyboardDeleteOrBackspace: special = mods.isEmpty ? nil : .backspace
        default: special = nil
        }
        if let special { return KeyCombo(mods, special) }
        guard mods.contains(.command) || mods.contains(.control) else { return nil }
        let chars = key.charactersIgnoringModifiers.lowercased()
        guard !chars.isEmpty else { return nil }
        return KeyCombo(mods, chars)
    }
}
