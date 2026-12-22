import UIKit

/// Dark to light, or back, in one go. The backgrounds and the texts change colour at once, but Liquid Glass takes its time
/// (over half a second): dark panes floating on a white page. So a picture of the screen as it was is laid over everything
/// and melts away while the glass underneath catches up.
@MainActor
enum ScreenMelt {
    /// Call it right before the change.
    static func play(speed: Double) {
        guard !LaunchOptions.holdsStill, let window = UIApplication.shared.frontWindow,
              let picture = window.snapshotView(afterScreenUpdates: false) else { return }
        picture.frame = window.bounds
        // Only to be looked at: touches go to what is under it.
        picture.isUserInteractionEnabled = false
        window.addSubview(picture)
        UIView.animate(withDuration: 0.5 / speed, delay: 0.12 / speed, options: .curveEaseInOut) {
            picture.alpha = 0
        } completion: { _ in
            picture.removeFromSuperview()
        }
    }
}

extension UIApplication {
    /// The window in front, the one that holds the sheets and the field being written in.
    var frontWindow: UIWindow? {
        connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    }
}
