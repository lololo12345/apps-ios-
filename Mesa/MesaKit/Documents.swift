import Foundation

// MARK: - Text documents (Editor de texto)

enum TextStats {
    static func words(_ text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }

    static func lines(_ text: String) -> Int {
        text.isEmpty ? 0 : text.components(separatedBy: "\n").count
    }

    /// «1 palabra», «12 palabras · 80 caracteres».
    static func summary(_ text: String) -> String {
        let w = words(text), c = text.count
        return "\(w) \(w == 1 ? "palabra" : "palabras") · \(c) \(c == 1 ? "carácter" : "caracteres")"
    }
}

enum DocumentNames {
    /// «Sin título.txt», then «Sin título 2.txt»… skipping names already used.
    static func untitled(existing: Set<String>, base: String = "Sin título", ext: String = "txt") -> String {
        let first = "\(base).\(ext)"
        if !existing.contains(first) { return first }
        var n = 2
        while existing.contains("\(base) \(n).\(ext)") { n += 1 }
        return "\(base) \(n).\(ext)"
    }
}

// MARK: - Viewer (Vista previa)

enum ViewerZoom {
    static let steps: [Double] = [0.25, 0.33, 0.5, 0.67, 0.8, 1, 1.25, 1.5, 2, 3, 4]

    static func zoomIn(_ z: Double) -> Double { steps.first { $0 > z + 0.001 } ?? steps.last! }
    static func zoomOut(_ z: Double) -> Double { steps.last { $0 < z - 0.001 } ?? steps.first! }

    /// Scroll-wheel zoom: smooth, clamped to the step range.
    static func scrolled(_ z: Double, by delta: Double) -> Double {
        min(steps.last!, max(steps.first!, z * exp(-delta / 400)))
    }

    static func label(_ z: Double) -> String { "\(Int((z * 100).rounded())) %" }
}

/// Previous/next file in a list, wrapping around.
enum Cycle {
    static func step<T: Equatable>(_ items: [T], from current: T?, by offset: Int) -> T? {
        guard !items.isEmpty else { return nil }
        let i = current.flatMap { items.firstIndex(of: $0) } ?? 0
        return items[((i + offset) % items.count + items.count) % items.count]
    }
}

// MARK: - Maps

/// A visible map area: centre and span in degrees.
struct MapArea: Equatable, Sendable {
    var latitude: Double
    var longitude: Double
    var latitudeDelta: Double
    var longitudeDelta: Double

    static let spain = MapArea(latitude: 40.2, longitude: -3.7, latitudeDelta: 9, longitudeDelta: 12)

    /// Dragging the map by `dx, dy` points in a view of `width × height` moves the centre the other way.
    func panned(dx: Double, dy: Double, width: Double, height: Double) -> MapArea {
        var a = self
        a.longitude -= dx / max(1, width) * longitudeDelta
        a.latitude += dy / max(1, height) * latitudeDelta
        a.latitude = min(85, max(-85, a.latitude))
        if a.longitude > 180 { a.longitude -= 360 }
        if a.longitude < -180 { a.longitude += 360 }
        return a
    }

    /// `factor` < 1 zooms in, > 1 zooms out. Spans stay between street level and the whole world.
    func zoomed(by factor: Double) -> MapArea {
        var a = self
        a.latitudeDelta = min(150, max(0.002, latitudeDelta * factor))
        a.longitudeDelta = min(300, max(0.002, longitudeDelta * factor))
        return a
    }
}

struct MapPlace: Hashable, Identifiable, Sendable {
    let name: String
    let detail: String
    let latitude: Double
    let longitude: Double

    var id: String { "\(name)#\(latitude),\(longitude)" }

    /// Shortcuts shown before searching.
    static let favorites: [MapPlace] = [
        MapPlace(name: "Madrid", detail: "Puerta del Sol", latitude: 40.4168, longitude: -3.7038),
        MapPlace(name: "Barcelona", detail: "Sagrada Familia", latitude: 41.4036, longitude: 2.1744),
        MapPlace(name: "Sevilla", detail: "Plaza de España", latitude: 37.3772, longitude: -5.9869),
        MapPlace(name: "París", detail: "Torre Eiffel", latitude: 48.8584, longitude: 2.2945),
        MapPlace(name: "Nueva York", detail: "Central Park", latitude: 40.7829, longitude: -73.9654),
        MapPlace(name: "Tokio", detail: "Shibuya", latitude: 35.6595, longitude: 139.7005),
    ]
}
