import MapKit
import SwiftUI

/// Maps on the big screen: drag with the pointer to move, scroll to zoom, search places by name.
@Observable
@MainActor
final class MapsModel {
    enum Style: String, CaseIterable {
        case standard, hybrid, imagery

        var title: String {
            switch self {
            case .standard: "Mapa"
            case .hybrid: "Híbrido"
            case .imagery: "Satélite"
            }
        }
    }

    var area = MapArea.spain
    var style = Style.standard
    var search = ""
    var results: [MapPlace] = []
    var selected: MapPlace?
    var searching = false
    var message: String?
    /// The size of the map on screen, to turn pointer movement into degrees.
    @ObservationIgnored var viewSize = CGSize(width: 800, height: 600)

    var region: MKCoordinateRegion {
        MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: area.latitude, longitude: area.longitude),
                           span: MKCoordinateSpan(latitudeDelta: area.latitudeDelta, longitudeDelta: area.longitudeDelta))
    }

    func pan(_ d: CGSize) {
        area = area.panned(dx: d.width, dy: d.height, width: viewSize.width, height: viewSize.height)
    }

    func zoom(_ factor: Double, animated: Bool = true) {
        if animated {
            withAnimation(.smooth(duration: 0.35)) { area = area.zoomed(by: factor) }
        } else {
            area = area.zoomed(by: factor)
        }
    }

    func go(to place: MapPlace, span: Double = 0.04) {
        selected = place
        withAnimation(.smooth(duration: 0.9)) {
            area = MapArea(latitude: place.latitude, longitude: place.longitude, latitudeDelta: span, longitudeDelta: span * 1.4)
        }
    }

    func runSearch() {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { results = []; return }
        searching = true
        message = nil
        let around = region
        Task {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = query
            request.region = around
            let found: [MapPlace] = await withCheckedContinuation { continuation in
                MKLocalSearch(request: request).start { response, _ in
                    let places = (response?.mapItems ?? []).prefix(12).map { item in
                        MapPlace(name: item.name ?? query,
                                 detail: [item.placemark.locality, item.placemark.country].compactMap { $0 }.joined(separator: ", "),
                                 latitude: item.placemark.coordinate.latitude,
                                 longitude: item.placemark.coordinate.longitude)
                    }
                    continuation.resume(returning: Array(places))
                }
            }
            withAnimation(.smooth) {
                searching = false
                results = found
                message = found.isEmpty ? "No se ha encontrado «\(query)»." : nil
            }
            if let first = found.first { go(to: first, span: found.count > 1 ? 0.12 : 0.03) }
        }
    }
}

struct MapsWindow: View {
    let window: DesktopWindow
    @Environment(\.toolbarInset) private var toolbarInset

    var body: some View {
        let desk = Desk.shared
        let m = desk.mapsModel(for: window.id)
        ZStack(alignment: .topLeading) {
            MapCanvas(model: m)

            // Floating glass sidebar: search, results and favourite places.
            VStack(alignment: .leading, spacing: 10) {
                DeskSearchField(id: "maps.search", text: m.search, placeholder: "Buscar un sitio", target: .mapSearch(window.id))
                if m.searching {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Buscando…").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)
                }
                if let message = m.message {
                    Text(message).font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 4)
                }
                SidebarHeader(title: m.results.isEmpty ? "Favoritos" : "Resultados")
                DeskScroll(id: "maps.places") {
                    VStack(spacing: 2) {
                        ForEach(m.results.isEmpty ? MapPlace.favorites : m.results) { place in
                            DeskRow(id: "maps.place.\(place.id)", selected: m.selected == place, tint: AppID.maps.tint, action: { m.go(to: place) }) {
                                HStack(spacing: 10) {
                                    Image(systemName: m.results.isEmpty ? "star.fill" : "mappin.circle.fill")
                                        .font(.system(size: 14))
                                        .foregroundStyle(m.results.isEmpty ? Color.yellow : Color.red)
                                        .frame(width: 18)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(place.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                                        if !place.detail.isEmpty {
                                            Text(place.detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(10)
            .padding(.top, toolbarInset - 6)
            .frame(width: 250)
            .frame(maxHeight: .infinity, alignment: .top)
            .liquidGlass(18, clear: false)
            .padding(8)

            // Zoom and style controls, bottom right.
            VStack(alignment: .trailing, spacing: 8) {
                Spacer()
                HStack(spacing: 8) {
                    DeskSegmented(id: "maps.style", options: MapsModel.Style.allCases.map { ($0, $0.title) }, selection: m.style) { s in
                        withAnimation(.smooth) { m.style = s }
                    }
                    .frame(width: 230)
                    .padding(4)
                    .liquidGlass(14)
                    VStack(spacing: 0) {
                        DeskButton(id: "maps.zoomIn", symbol: "plus") { m.zoom(0.5) }
                        Divider().frame(width: 22)
                        DeskButton(id: "maps.zoomOut", symbol: "minus") { m.zoom(2) }
                    }
                    .padding(4)
                    .liquidGlass(14)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
    }
}

/// The map itself. MapKit's own gestures are off: the desktop pointer moves it (drag) and zooms it (scroll).
private struct MapCanvas: View {
    let model: MapsModel

    var body: some View {
        let style: MapStyle = switch model.style {
        case .standard: .standard(elevation: .realistic, pointsOfInterest: .all)
        case .hybrid: .hybrid(elevation: .realistic)
        case .imagery: .imagery(elevation: .realistic)
        }
        Map(position: .constant(.region(model.region)), interactionModes: []) {
            ForEach(model.results.isEmpty ? MapPlace.favorites : model.results) { place in
                Marker(place.name, systemImage: model.results.isEmpty ? "star.fill" : "mappin",
                       coordinate: CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude))
                    .tint(model.selected == place ? .red : model.results.isEmpty ? .orange : .blue)
            }
        }
        .mapStyle(style)
        .mapControlVisibility(.hidden)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { model.viewSize = $0 }
        .contentShape(Rectangle())
        .hit("maps.canvas", doubleClick: { _ in model.zoom(0.5) }, drag: { phase in
            if case .changed(_, let d) = phase { model.pan(d) }
        }, scroll: { delta in
            model.zoom(exp(delta.height / 300), animated: false)
        })
        .accessibilityIdentifier("maps.canvas")
    }
}
