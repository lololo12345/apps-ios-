import ImageIO
import SwiftUI
import UIKit

/// Downsampled pictures of local files, decoded off the main thread once and cached. Keeps scrolling
/// a folder of large photos at 120 Hz (decoding a 12 MP image in `body` would stall every frame).
final class Thumbnails: @unchecked Sendable {
    static let shared = Thumbnails()
    private let cache = NSCache<NSString, UIImage>()

    init() {
        cache.countLimit = 300
        // Decoded pictures are big (a 1800 px preview is ~13 MB): cap the memory, not just the count.
        cache.totalCostLimit = 96 * 1024 * 1024
    }

    func cached(_ url: URL, maxPixel: Int) -> UIImage? {
        cache.object(forKey: key(url, maxPixel))
    }

    func image(_ url: URL, maxPixel: Int) async -> UIImage? {
        let k = key(url, maxPixel)
        if let hit = cache.object(forKey: k) { return hit }
        let made = await Task.detached(priority: .userInitiated) { Self.decode(url, maxPixel: maxPixel) }.value
        if let made, let cg = made.cgImage { cache.setObject(made, forKey: k, cost: cg.bytesPerRow * cg.height) }
        return made
    }

    private func key(_ url: URL, _ maxPixel: Int) -> NSString {
        let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?.timeIntervalSince1970 ?? 0
        return "\(url.path)#\(maxPixel)#\(modified)" as NSString
    }

    private static func decode(_ url: URL, maxPixel: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// A local image file, shown from the thumbnail cache (fades in when ready).
struct FileImage: View {
    let url: URL
    var maxPixel = 400
    var fill = false

    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image = image ?? Thumbnails.shared.cached(url, maxPixel: maxPixel) {
                if fill {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Image(uiImage: image).resizable().scaledToFit()
                }
            } else {
                Rectangle().fill(Color.primary.opacity(0.06))
            }
        }
        .task(id: "\(url.path)#\(maxPixel)") {
            let loaded = await Thumbnails.shared.image(url, maxPixel: maxPixel)
            withAnimation(.smooth(duration: 0.2)) { image = loaded }
        }
    }
}

/// The text of a local file, read off the main thread once (not on every redraw) and cut at 200 KB so a
/// huge log can't freeze the desktop.
struct FileText: View {
    let url: URL
    var fallback = ""

    @State private var text: String?

    var body: some View {
        Text(text ?? "")
            .task(id: url) {
                let read = await Task.detached(priority: .userInitiated) { FileText.read(url) }.value
                text = read ?? fallback
            }
    }

    nonisolated private static func read(_ url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        let limit = 200_000
        guard let data = try? handle.read(upToCount: limit + 1) else { return nil }
        let cut = data.count > limit
        // Lenient decoding: a cut in the middle of a character or a stray byte doesn't hide the whole file.
        let text = String(decoding: data.prefix(limit), as: UTF8.self)
        return cut ? text + "\n…" : text
    }
}
