import SwiftUI
import UIKit

/// Lies in a sheet and tells when it is on its way out for good: its button has been tapped, or the finger has let go of it going down.
/// SwiftUI only says so once it has gone.
struct FarewellWatch: UIViewControllerRepresentable {
    /// `true` as it leaves and, should it come back after all, `false`.
    let changed: (Bool) -> Void

    func makeUIViewController(context: Context) -> Watcher { Watcher() }

    func updateUIViewController(_ watcher: Watcher, context: Context) { watcher.changed = changed }

    final class Watcher: UIViewController {
        var changed: (Bool) -> Void = { _ in }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            // A screen that opens over the whole sheet hides it too, and it will come back.
            guard whole.isBeingDismissed, let going = transitionCoordinator else { return }
            guard going.isInteractive else { return tell(true) }
            // It is still in a hand that may think twice.
            going.notifyWhenInteractionChanges { [weak self] in
                if !$0.isCancelled { self?.tell(true) }
            }
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            tell(false)
        }

        /// Not on the spot: UIKit may be saying so in the middle of an update of the screen.
        private func tell(_ leaving: Bool) {
            Task { [changed] in changed(leaving) }
        }

        /// The sheet itself: this one is only a corner of it.
        private var whole: UIViewController {
            var controller: UIViewController = self
            while let parent = controller.parent { controller = parent }
            return controller
        }
    }
}
