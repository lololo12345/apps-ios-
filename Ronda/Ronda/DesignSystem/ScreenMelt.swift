import UIKit

/// Dark to light, or back, in one go. The backgrounds and the texts change colour at once, but Liquid Glass takes its time
/// (over half a second): dark panes floating on a white page. So a picture of the screen as it was is laid over everything
/// and melts away while the glass underneath catches up: slowly at first, when the glass still has most of its way to go. Its
/// pace is that of the glass, whatever Ajustes → Animaciones says.
@MainActor
enum ScreenMelt {
    /// Call it right before the change.
    static func play() {
        guard !LaunchOptions.holdsStill, let window = UIApplication.shared.frontWindow,
              let picture = window.snapshotView(afterScreenUpdates: false) else { return }
        picture.frame = window.bounds
        // Only to be looked at: touches go to what is under it.
        picture.isUserInteractionEnabled = false
        window.addSubview(picture)
        let melt = UIViewPropertyAnimator(duration: 0.68, controlPoint1: CGPoint(x: 0.55, y: 0), controlPoint2: CGPoint(x: 0.7, y: 1)) {
            picture.alpha = 0
        }
        melt.addCompletion { _ in picture.removeFromSuperview() }
        melt.startAnimation(afterDelay: 0.08)
    }
}

extension UIApplication {
    /// The window in front, the one that holds the sheets and the field being written in.
    var frontWindow: UIWindow? {
        connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    }
}
