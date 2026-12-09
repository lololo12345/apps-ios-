import AVFoundation
import SwiftUI

/// An internet radio station (from the free radio-browser.info directory).
struct RadioStation: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let name: String
    let stream: String
    let favicon: String
    let tags: String
    let country: String
    let bitrate: Int

    enum CodingKeys: String, CodingKey {
        case id = "stationuuid", name, stream = "url_resolved", favicon, tags, country, bitrate
    }

    init(id: String, name: String, stream: String, favicon: String = "", tags: String, country: String = "España", bitrate: Int = 128) {
        self.id = id; self.name = name; self.stream = stream; self.favicon = favicon
        self.tags = tags; self.country = country; self.bitrate = bitrate
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = (try? c.decode(String.self, forKey: .name))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Emisora"
        stream = (try? c.decode(String.self, forKey: .stream)) ?? ""
        favicon = (try? c.decode(String.self, forKey: .favicon)) ?? ""
        tags = (try? c.decode(String.self, forKey: .tags)) ?? ""
        country = (try? c.decode(String.self, forKey: .country)) ?? ""
        bitrate = (try? c.decode(Int.self, forKey: .bitrate)) ?? 0
    }

    /// Only secure logos are loaded (plain http is blocked by iOS anyway).
    var logoURL: URL? { favicon.hasPrefix("https://") ? URL(string: favicon) : nil }

    var subtitle: String {
        let firstTags = tags.split(separator: ",").prefix(2).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return firstTags.isEmpty ? country : firstTags.joined(separator: " · ")
    }

    static let samples: [RadioStation] = [
        RadioStation(id: "r1", name: "Onda Clásica", stream: "", tags: "clásica,orquesta"),
        RadioStation(id: "r2", name: "Ritmo Latino", stream: "", tags: "latina,pop"),
        RadioStation(id: "r3", name: "Noticias 24", stream: "", tags: "noticias,actualidad"),
        RadioStation(id: "r4", name: "Jazz de Medianoche", stream: "", tags: "jazz,blues"),
        RadioStation(id: "r5", name: "Rock Sin Fin", stream: "", tags: "rock,clásicos"),
        RadioStation(id: "r6", name: "Lo-Fi Estudio", stream: "", tags: "lofi,chill"),
        RadioStation(id: "r7", name: "Deportes en Directo", stream: "", tags: "deportes"),
        RadioStation(id: "r8", name: "Pop Hoy", stream: "", tags: "pop,éxitos"),
    ]
}

@Observable
@MainActor
final class RadioModel {
    enum Genre: String, CaseIterable, Identifiable {
        case popular = "Populares", favorites = "Favoritas", news = "Noticias", pop = "Pop", rock = "Rock", classical = "Clásica", jazz = "Jazz", chill = "Chill"
        var id: String { rawValue }
        var tag: String? {
            switch self {
            case .popular, .favorites: nil
            case .news: "news"
            case .pop: "pop"
            case .rock: "rock"
            case .classical: "classical"
            case .jazz: "jazz"
            case .chill: "chillout"
            }
        }
    }

    var stations: [RadioStation] = []
    var search = ""
    var genre = Genre.popular
    var loading = false
    var failed = false

    private var task: Task<Void, Never>?

    var shown: [RadioStation] {
        genre == .favorites ? RadioPlayer.shared.favorites : stations
    }

    func load() {
        guard stations.isEmpty, !loading else { return }
        fetch()
    }

    func choose(_ g: Genre) {
        withAnimation(.snappy) { genre = g }
        search = ""
        if g != .favorites { fetch() }
    }

    func runSearch() {
        Desk.shared.focus = nil
        if genre == .favorites { genre = .popular }
        fetch()
    }

    nonisolated private static func download(_ request: URLRequest) async -> [RadioStation]? {
        guard let (data, _) = try? await URLSession.shared.data(for: request) else { return nil }
        return try? JSONDecoder().decode([RadioStation].self, from: data)
    }

    private func fetch() {
        if LaunchOptions.isUITesting {
            stations = RadioStation.samples
            return
        }
        task?.cancel()
        var items = [URLQueryItem(name: "order", value: "clickcount"), URLQueryItem(name: "reverse", value: "true"),
                     URLQueryItem(name: "limit", value: "60"), URLQueryItem(name: "hidebroken", value: "true")]
        let query = search.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            items.append(URLQueryItem(name: "name", value: query))
        } else {
            items.append(URLQueryItem(name: "countrycode", value: "ES"))
            if let tag = genre.tag { items.append(URLQueryItem(name: "tag", value: tag)) }
        }
        var comps = URLComponents(string: "https://de1.api.radio-browser.info/json/stations/search")!
        comps.queryItems = items
        guard let url = comps.url else { return }
        loading = true
        failed = false
        task = Task {
            var request = URLRequest(url: url, timeoutInterval: 12)
            request.setValue("Mesa/1.0", forHTTPHeaderField: "User-Agent")
            let result = await Self.download(request)
            guard !Task.isCancelled else { return }
            var seen = Set<String>()
            let clean = (result ?? []).filter { $0.stream.hasPrefix("https://") || $0.stream.hasPrefix("http://") }
                .filter { seen.insert($0.name.lowercased()).inserted }
            withAnimation(.smooth) {
                stations = clean
                failed = result == nil
                loading = false
            }
        }
    }
}

/// One radio plays at a time, whatever window started it.
@Observable
@MainActor
final class RadioPlayer {
    static let shared = RadioPlayer()

    var current: RadioStation?
    var playing = false
    var buffering = false
    var favorites: [RadioStation] = []
    var volume: Float = 0.9 { didSet { player?.volume = volume } }

    private var player: AVPlayer?
    private var statusObservation: NSKeyValueObservation?
    private static let favoritesKey = "mesa.radio.favorites"

    private init() {
        if !LaunchOptions.isUITesting, let data = UserDefaults.standard.data(forKey: Self.favoritesKey),
           let saved = try? JSONDecoder().decode([RadioStation].self, from: data) {
            favorites = saved
        }
    }

    func isFavorite(_ s: RadioStation) -> Bool { favorites.contains { $0.id == s.id } }

    func toggleFavorite(_ s: RadioStation) {
        withAnimation(.snappy) {
            if let i = favorites.firstIndex(where: { $0.id == s.id }) { favorites.remove(at: i) } else { favorites.append(s) }
        }
        if !LaunchOptions.isUITesting, let data = try? JSONEncoder().encode(favorites) {
            UserDefaults.standard.set(data, forKey: Self.favoritesKey)
        }
    }

    func play(_ s: RadioStation) {
        if current?.id == s.id { toggle(); return }
        stop()
        withAnimation(.smooth) { current = s }
        guard let url = URL(string: s.stream) else {
            // Sample stations (screenshots) have no stream: show them as playing.
            playing = true
            return
        }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        let item = AVPlayerItem(url: url)
        let p = AVPlayer(playerItem: item)
        p.volume = volume
        player = p
        buffering = true
        statusObservation = p.observe(\.timeControlStatus) { @Sendable player, _ in
            let status = player.timeControlStatus
            Task { @MainActor in
                RadioPlayer.shared.buffering = status == .waitingToPlayAtSpecifiedRate
            }
        }
        p.play()
        playing = true
        Desk.shared.notify(.radio, "Sonando", s.name)
    }

    func toggle() {
        guard current != nil else { return }
        if playing { player?.pause() } else { player?.play() }
        withAnimation(.snappy) { playing.toggle() }
    }

    func stop() {
        statusObservation = nil
        player?.pause()
        player = nil
        playing = false
        buffering = false
    }

    func close() {
        stop()
        withAnimation(.smooth) { current = nil }
    }
}

struct RadioWindow: View {
    let window: DesktopWindow
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let m = Desk.shared.radioModel(for: window.id)
        let radio = RadioPlayer.shared
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                DeskSearchField(id: "radio.search", text: m.search, placeholder: "Buscar emisoras de todo el mundo", target: .radioSearch(window.id))
                    .frame(maxWidth: 320)
                Spacer(minLength: 0)
            }
            HStack(spacing: 6) {
                ForEach(RadioModel.Genre.allCases) { g in
                    let on = m.genre == g
                    Text(g.rawValue)
                        .font(.system(size: 12, weight: on ? .semibold : .regular))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .foregroundStyle(on ? Color.white : Color.primary)
                        .background(Capsule().fill(on ? AppID.radio.tint : Color.primary.opacity(0.07)))
                        .contentShape(Capsule())
                        .onDeskClick("radio.genre.\(g.rawValue)") { m.choose(g) }
                }
                Spacer(minLength: 0)
            }
            if let current = radio.current {
                NowPlayingCard(station: current)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            Group {
                if m.loading && m.shown.isEmpty {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if m.failed && m.shown.isEmpty {
                    DeskEmpty(symbol: "wifi.exclamationmark", title: "Sin conexión", message: "La radio necesita internet en el iPhone.")
                } else if m.shown.isEmpty {
                    DeskEmpty(symbol: m.genre == .favorites ? "star" : "radio", title: m.genre == .favorites ? "Aún no hay favoritas" : "Sin emisoras",
                              message: m.genre == .favorites ? "Pulsa la estrella de una emisora para guardarla aquí." : "")
                } else {
                    DeskScroll(id: "radio.list") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 10)], spacing: 10) {
                            ForEach(m.shown) { s in StationTile(station: s) }
                        }
                        .padding(.bottom, 12)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .belowToolbar()
        .animation(.smooth, value: radio.current?.id)
        .onAppear { m.load() }
    }
}

private struct StationLogo: View {
    let station: RadioStation
    let size: CGFloat

    var body: some View {
        let hue = Double(station.name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 360) / 360
        ZStack {
            LinearGradient(colors: [Color(hue: hue, saturation: 0.55, brightness: 0.9), Color(hue: hue, saturation: 0.7, brightness: 0.5)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "radio.fill").font(.system(size: size * 0.42)).foregroundStyle(.white.opacity(0.9))
            if let url = station.logoURL {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill().background(Color.white) }
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    }
}

private struct StationTile: View {
    let station: RadioStation
    @Environment(\.hitPrefix) private var prefix

    var body: some View {
        let radio = RadioPlayer.shared
        let id = "radio.station.\(station.id)"
        let active = radio.current?.id == station.id
        let hovered = Hovering.isHovered(id, prefix: prefix)
        HStack(spacing: 10) {
            StationLogo(station: station, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(station.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(station.subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if active && radio.playing {
                Equalizer(running: true).frame(width: 16, height: 14).foregroundStyle(AppID.radio.tint)
            }
            Image(systemName: radio.isFavorite(station) ? "star.fill" : "star")
                .font(.system(size: 12))
                .foregroundStyle(radio.isFavorite(station) ? Color.yellow : Color.secondary)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
                .onDeskClick("radio.fav.\(station.id)", boost: 1) { radio.toggleFavorite(station) }
        }
        .padding(9)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(active ? AppID.radio.tint.opacity(0.16) : Color.primary.opacity(hovered ? 0.08 : 0.045))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(active ? AppID.radio.tint.opacity(0.5) : Color.primary.opacity(0.06), lineWidth: 0.8)
        }
        .scaleEffect(hovered ? 1.015 : 1)
        .animation(.snappy(duration: 0.18), value: hovered)
        .contentShape(Rectangle())
        .onDeskClick(id) { radio.play(station) }
    }
}

private struct NowPlayingCard: View {
    let station: RadioStation

    var body: some View {
        let radio = RadioPlayer.shared
        HStack(spacing: 14) {
            StationLogo(station: station, size: 58)
                .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
            VStack(alignment: .leading, spacing: 3) {
                Text(radio.buffering ? "Conectando…" : radio.playing ? "EN DIRECTO" : "En pausa")
                    .font(.system(size: 10, weight: .bold)).tracking(0.8)
                    .foregroundStyle(radio.playing && !radio.buffering ? Color.red : Color.secondary)
                    .contentTransition(.opacity)
                Text(station.name).font(.system(size: 17, weight: .bold)).lineLimit(1)
                Text(station.subtitle + (station.bitrate > 0 ? " · \(station.bitrate) kbps" : ""))
                    .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            Equalizer(running: radio.playing && !radio.buffering)
                .frame(width: 34, height: 26)
                .foregroundStyle(AppID.radio.tint)
            HStack(spacing: 6) {
                DeskButton(id: "radio.toggle", symbol: radio.playing ? "pause.fill" : "play.fill", tint: AppID.radio.tint, prominent: true) { radio.toggle() }
                DeskButton(id: "radio.stop", symbol: "stop.fill") { radio.close() }
            }
            DeskSlider(id: "radio.volume", value: Double(radio.volume), symbolLow: "speaker.fill", symbolHigh: "speaker.wave.3.fill", tint: AppID.radio.tint) { radio.volume = Float($0) }
                .frame(width: 120)
        }
        .padding(12)
        .liquidGlass(18)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(AppID.radio.tint.opacity(0.12)))
    }
}

/// Bouncing bars, drawn with a timeline so they keep moving at 120 Hz.
struct Equalizer: View {
    let running: Bool

    var body: some View {
        // Decorative only: at 30 Hz while saving energy (or when the iPhone is hot).
        TimelineView(.animation(minimumInterval: Desk.shared.savesPower ? 1.0 / 30 : nil, paused: !running)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            Canvas { g, size in
                let bars = 4
                let w = size.width / CGFloat(bars * 2 - 1)
                for i in 0..<bars {
                    let level = running ? 0.3 + 0.7 * abs(sin(t * (2.1 + Double(i) * 0.7) + Double(i))) : 0.25
                    let h = size.height * level
                    let rect = CGRect(x: CGFloat(i) * w * 2, y: size.height - h, width: w, height: h)
                    g.fill(Path(roundedRect: rect, cornerRadius: w / 2), with: .foreground)
                }
            }
        }
    }
}
