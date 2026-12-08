import Foundation

/// Plain-Swift logic (no SwiftUI/UIKit) shared by the app and the widget.
/// Keep it Foundation-only so `tools/check_swift.sh Mesa` can type-check it on Linux in seconds.
enum MesaInfo {
    static let name = "Mesa"
    static let urlScheme = "mesa"
}
