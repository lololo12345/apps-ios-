import UIKit
import ObjectiveC

/// Talks to iOS's own app registry (LaunchServices) to list the apps on the iPhone, open any of them by its
/// identifier and get its real icon. These interfaces are not public: they are fine for an app installed by
/// hand (it never goes through App Review), and every call is checked first, so if a version of iOS changes
/// them Mesa falls back to its catalogue and to app links instead of crashing.
@MainActor
enum SystemApps {
    /// Sends a message only when the object (or class) answers to it, through the Objective-C runtime.
    private static func imp(_ target: AnyObject, _ sel: Selector) -> IMP? {
        guard let cls = object_getClass(target), class_respondsToSelector(cls, sel) else { return nil }
        return class_getMethodImplementation(cls, sel)
    }

    private static func object(_ target: AnyObject, _ name: String) -> AnyObject? {
        let sel = NSSelectorFromString(name)
        guard let imp = imp(target, sel) else { return nil }
        typealias Fn = @convention(c) (AnyObject, Selector) -> Unmanaged<AnyObject>?
        return unsafeBitCast(imp, to: Fn.self)(target, sel)?.takeUnretainedValue()
    }

    private static func object(_ target: AnyObject, _ name: String, _ arg: String) -> AnyObject? {
        let sel = NSSelectorFromString(name)
        guard let imp = imp(target, sel) else { return nil }
        typealias Fn = @convention(c) (AnyObject, Selector, NSString) -> Unmanaged<AnyObject>?
        return unsafeBitCast(imp, to: Fn.self)(target, sel, arg as NSString)?.takeUnretainedValue()
    }

    private static func flag(_ target: AnyObject, _ name: String) -> Bool? {
        let sel = NSSelectorFromString(name)
        guard let imp = imp(target, sel) else { return nil }
        typealias Fn = @convention(c) (AnyObject, Selector) -> Bool
        return unsafeBitCast(imp, to: Fn.self)(target, sel)
    }

    private static func flag(_ target: AnyObject, _ name: String, _ arg: String) -> Bool? {
        let sel = NSSelectorFromString(name)
        guard let imp = imp(target, sel) else { return nil }
        typealias Fn = @convention(c) (AnyObject, Selector, NSString) -> Bool
        return unsafeBitCast(imp, to: Fn.self)(target, sel, arg as NSString)
    }

    private static var workspace: AnyObject? {
        guard let cls = NSClassFromString("LSApplicationWorkspace") else { return nil }
        return object(cls as AnyObject, "defaultWorkspace")
    }

    /// Every app iOS shares, or an empty list when it shares none.
    static func installed() -> [PhoneApp] {
        guard let ws = workspace, let list = object(ws, "allInstalledApplications") as? [AnyObject] else { return [] }
        return list.compactMap { proxy in
            guard let id = object(proxy, "applicationIdentifier") as? String else { return nil }
            let tags = object(proxy, "appTags") as? [String] ?? []
            if tags.contains("hidden") { return nil }
            let type = object(proxy, "applicationType") as? String ?? "User"
            guard type == "User" || type == "System" else { return nil }
            let name = object(proxy, "localizedName") as? String ?? ""
            return PhoneApp.reported(id: id, name: name, system: type == "System")
        }
    }

    /// Whether the app is on the iPhone; nil when iOS does not say.
    static func isInstalled(_ id: String) -> Bool? {
        guard let cls = NSClassFromString("LSApplicationProxy"),
              let proxy = object(cls as AnyObject, "applicationProxyForIdentifier:", id) else { return nil }
        return flag(proxy, "isInstalled")
    }

    /// Opens the real app. True when iOS accepted.
    static func open(_ id: String) -> Bool {
        guard let ws = workspace else { return false }
        return flag(ws, "openApplicationWithBundleID:", id) ?? false
    }

    private static var icons: [String: UIImage] = [:]
    private static var noIcon: Set<String> = []

    /// The app's own icon as the iPhone draws it.
    static func icon(_ id: String) -> UIImage? {
        if let cached = icons[id] { return cached }
        if noIcon.contains(id) { return nil }
        let sel = NSSelectorFromString("_applicationIconImageForBundleIdentifier:format:scale:")
        guard let method = class_getClassMethod(UIImage.self, sel) else { noIcon.insert(id); return nil }
        typealias Fn = @convention(c) (AnyClass, Selector, NSString, Int32, CGFloat) -> Unmanaged<UIImage>?
        let fn = unsafeBitCast(method_getImplementation(method), to: Fn.self)
        guard let image = fn(UIImage.self, sel, id as NSString, 2, 3)?.takeUnretainedValue(), image.size.width > 1 else {
            noIcon.insert(id)
            return nil
        }
        icons[id] = image
        return image
    }
}
