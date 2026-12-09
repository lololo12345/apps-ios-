import AVFoundation
import EventKit
import MediaPlayer
import Network
import os
import Photos
import SwiftUI
import UIKit

/// Clock app state: stopwatch, timer and Pomodoro. Lives on the desk so timers keep running with the window closed.
@Observable
@MainActor
final class ClockModel {
    var stopwatch = Stopwatch()
    var countdown = Countdown(duration: 5 * 60)
    var pomodoro = Pomodoro()
    @ObservationIgnored private var announcedTimer = false
    @ObservationIgnored private var announcedPomodoro = false

    func checkTimers(_ announce: (String, String) -> Void) {
        if countdown.isFinished() {
            if !announcedTimer {
                announcedTimer = true
                announce("Temporizador", "¡Se acabó el tiempo!")
                countdown.reset()
            }
        } else {
            announcedTimer = false
        }
        if pomodoro.timer.isFinished() {
            if !announcedPomodoro {
                announcedPomodoro = true
                let next = pomodoro.advance()
                announce("Pomodoro", next == .focus ? "Vuelta a concentrarse: 25 minutos." : "\(next.title): \(Int(next.minutes)) minutos.")
                pomodoro.timer.start()
            }
        } else {
            announcedPomodoro = false
        }
    }
}

/// iPhone data the desktop shows: battery, network, photos, calendar, music, weather, files.
@Observable
@MainActor
final class DeskServices {
    // Device
    var batteryLevel: Float = 0.8
    var charging = false
    var thermal: ProcessInfo.ThermalState = .nominal
    var networkName = "Wi-Fi"
    var online = true
    var fps: Double = 120

    // Weather
    var weather: WeatherReport?
    var weatherLoading = false
    var weatherError: String?

    // Photos
    var photoAccess: PHAuthorizationStatus = .notDetermined
    var photoAssets: [PHAsset] = []

    // Calendar
    var calendarAccess = false
    var events: [EKEvent] = []

    // Music
    var nowPlayingTitle = "Nada sonando"
    var nowPlayingArtist = "Abre Música en el iPhone"
    var isPlaying = false
    var artwork: UIImage?

    // Files
    var files: [URL] = []
    var pickerRequested = false
    /// What the iPhone's file picker is for: files for Archivos, or a picture for one icon (or several).
    var pickerPurpose: PickerPurpose = .files

    enum PickerPurpose: Equatable {
        case files
        case icon(String)
        case icons
    }

    /// Opens the file picker on the iPhone for `purpose`.
    func requestPicker(_ purpose: PickerPurpose) {
        pickerPurpose = purpose
        pickerRequested = true
    }

    /// The pictures already in Archivos, to use one as an icon without leaving the desktop.
    var imageFiles: [URL] {
        files.filter { ["png", "jpg", "jpeg", "heic", "webp", "gif"].contains($0.pathExtension.lowercased()) }
    }

    @ObservationIgnored private let pathMonitor = NWPathMonitor()
    @ObservationIgnored let eventStore = EKEventStore()
    @ObservationIgnored private var started = false

    init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        refreshDevice()
        if LaunchOptions.isUITesting {
            batteryLevel = 0.82
            weather = .demo
            nowPlayingTitle = "Luz de cristal"
            nowPlayingArtist = "Mesa Sessions"
            isPlaying = true
        }
    }

    /// Starts observers once (called when a desktop first appears).
    func start() {
        guard !started else { return }
        started = true
        let center = NotificationCenter.default
        center.addObserver(forName: UIDevice.batteryLevelDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshDevice() }
        }
        center.addObserver(forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshDevice() }
        }
        center.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshDevice() }
        }
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            let name = path.usesInterfaceType(.wifi) ? "Wi-Fi" : path.usesInterfaceType(.cellular) ? "Datos móviles" : path.usesInterfaceType(.wiredEthernet) ? "Ethernet" : "Sin red"
            Task { @MainActor in
                self?.online = online
                self?.networkName = online ? name : "Sin conexión"
            }
        }
        pathMonitor.start(queue: DispatchQueue(label: "mesa.network"))
        refreshNowPlaying()
        center.addObserver(forName: .MPMusicPlayerControllerNowPlayingItemDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshNowPlaying() }
        }
        center.addObserver(forName: .MPMusicPlayerControllerPlaybackStateDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshNowPlaying() }
        }
        if !LaunchOptions.isUITesting {
            MPMusicPlayerController.systemMusicPlayer.beginGeneratingPlaybackNotifications()
        }
        loadFiles()
    }

    func refreshDevice() {
        guard !LaunchOptions.isUITesting else { return }
        let level = UIDevice.current.batteryLevel
        batteryLevel = level < 0 ? 1 : level
        let state = UIDevice.current.batteryState
        charging = state == .charging || state == .full
        thermal = ProcessInfo.processInfo.thermalState
    }

    var batterySymbol: String {
        if charging { return "battery.100percent.bolt" }
        switch batteryLevel {
        case ..<0.13: return "battery.0percent"
        case ..<0.38: return "battery.25percent"
        case ..<0.63: return "battery.50percent"
        case ..<0.88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    var batteryText: String { "\(Int((batteryLevel * 100).rounded())) %" }

    var thermalText: String {
        switch thermal {
        case .nominal: "Normal"
        case .fair: "Templado"
        case .serious: "Caliente"
        case .critical: "Muy caliente"
        @unknown default: "—"
        }
    }

    // MARK: Weather

    func loadWeather(city: String) async {
        if LaunchOptions.isUITesting { weather = .demo; return }
        guard let place = WeatherCity.catalog.first(where: { $0.name == city }) ?? WeatherCity.catalog.first else { return }
        weatherLoading = true
        defer { weatherLoading = false }
        do {
            let (data, _) = try await URLSession.shared.data(from: WeatherReport.url(latitude: place.latitude, longitude: place.longitude))
            weather = try WeatherReport.decode(data, city: place.name)
            weatherError = nil
        } catch {
            weatherError = "No se pudo cargar el tiempo. Comprueba la conexión."
        }
    }

    // MARK: Photos

    func requestPhotos() async {
        if LaunchOptions.isUITesting { return }
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        photoAccess = status
        guard status == .authorized || status == .limited else { return }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 300
        let result = PHAsset.fetchAssets(with: options)
        var list: [PHAsset] = []
        result.enumerateObjects { asset, _, _ in list.append(asset) }
        photoAssets = list
    }

    func saveToPhotos(_ image: UIImage, done: @escaping @MainActor (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in done(false) }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }, completionHandler: { ok, _ in
                Task { @MainActor in done(ok) }
            })
        }
    }

    // MARK: Calendar

    func requestCalendar() async {
        if LaunchOptions.isUITesting { return }
        do {
            calendarAccess = try await eventStore.requestFullAccessToEvents()
        } catch {
            calendarAccess = false
        }
        loadEvents()
    }

    func loadEvents(around date: Date = .now) {
        guard calendarAccess else { return }
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -40, to: date) ?? date
        let end = cal.date(byAdding: .day, value: 60, to: date) ?? date
        let predicate = eventStore.predicateForEvents(withStart: start, end: end, calendars: nil)
        events = eventStore.events(matching: predicate).sorted { $0.startDate < $1.startDate }
    }

    func events(on day: Date) -> [EKEvent] {
        events.filter { Calendar.current.isDate($0.startDate, inSameDayAs: day) }
    }

    // MARK: Music (the iPhone's Music app)

    func refreshNowPlaying() {
        guard !LaunchOptions.isUITesting else { return }
        let player = MPMusicPlayerController.systemMusicPlayer
        if let item = player.nowPlayingItem {
            nowPlayingTitle = item.title ?? "Sin título"
            nowPlayingArtist = item.artist ?? ""
            artwork = item.artwork?.image(at: CGSize(width: 300, height: 300))
        } else {
            nowPlayingTitle = "Nada sonando"
            nowPlayingArtist = "Elige música en la app Música"
            artwork = nil
        }
        isPlaying = player.playbackState == .playing
    }

    func togglePlayback() {
        if let video = videoPlayer {
            if video.timeControlStatus == .playing { video.pause() } else { video.play() }
            return
        }
        guard !LaunchOptions.isUITesting else { isPlaying.toggle(); return }
        let player = MPMusicPlayerController.systemMusicPlayer
        if player.playbackState == .playing { player.pause() } else { player.play() }
        refreshNowPlaying()
    }

    func nextTrack() {
        guard !LaunchOptions.isUITesting else { return }
        MPMusicPlayerController.systemMusicPlayer.skipToNextItem()
        refreshNowPlaying()
    }

    func previousTrack() {
        guard !LaunchOptions.isUITesting else { return }
        MPMusicPlayerController.systemMusicPlayer.skipToPreviousItem()
        refreshNowPlaying()
    }

    // MARK: Video

    @ObservationIgnored var videoPlayer: AVPlayer?
    var videoURL: URL?

    func playVideo(_ url: URL) {
        // The film that was playing stops (otherwise its sound carries on until the player is freed).
        videoPlayer?.pause()
        videoURL = url
        let player = AVPlayer(url: url)
        videoPlayer = player
        player.play()
    }

    /// Closing the last video window stops the film (no sound or decoding left running unseen).
    func stopVideo() {
        videoPlayer?.pause()
        videoPlayer?.replaceCurrentItem(with: nil)
        videoPlayer = nil
        videoURL = nil
    }

    func seekVideo(by seconds: Double) {
        guard let p = videoPlayer else { return }
        let t = CMTimeGetSeconds(p.currentTime()) + seconds
        p.seek(to: CMTime(seconds: max(0, t), preferredTimescale: 600))
    }

    // MARK: Files (copies of what the user picks, in the app's Documents)

    var filesFolder: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Mesa", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    func loadFiles() {
        let fm = FileManager.default
        if !(UserDefaults.standard.bool(forKey: "mesa.files.seeded")) || LaunchOptions.isUITesting {
            let welcome = filesFolder.appendingPathComponent("Bienvenida.txt")
            try? "Hola. Esta carpeta es tuya: los archivos que abras desde el iPhone se copian aquí.\n\nPuedes verlos en grande en el monitor.".write(to: welcome, atomically: true, encoding: .utf8)
            let ideas = filesFolder.appendingPathComponent("Ideas.md")
            try? "# Ideas\n- Ver una peli en la tele\n- Presentar desde el móvil\n- Escribir con teclado de verdad".write(to: ideas, atomically: true, encoding: .utf8)
            let list = filesFolder.appendingPathComponent("Gastos.csv")
            try? "Concepto;Importe\nCafé;1,80\nCable HDMI;12,99\nComida;14,50".write(to: list, atomically: true, encoding: .utf8)
            UserDefaults.standard.set(true, forKey: "mesa.files.seeded")
        }
        if !(UserDefaults.standard.bool(forKey: "mesa.files.seeded.v2")) || LaunchOptions.isUITesting {
            // A spreadsheet with formulas, to try Hoja de cálculo.
            let budget = filesFolder.appendingPathComponent("Presupuesto.csv")
            if !fm.fileExists(atPath: budget.path) || LaunchOptions.isUITesting {
                let rows = [
                    "Concepto;Enero;Febrero;Marzo;Total",
                    "Alquiler;650;650;650;=SUMA(B2:D2)",
                    "Luz;48,20;52,75;44,10;=SUMA(B3:D3)",
                    "Internet;30;30;30;=SUMA(B4:D4)",
                    "Comida;210,40;198,90;225,15;=SUMA(B5:D5)",
                    "Transporte;40;35,50;42;=SUMA(B6:D6)",
                    "Total;=SUMA(B2:B6);=SUMA(C2:C6);=SUMA(D2:D6);=SUMA(E2:E6)",
                    ";;;;",
                    "Media al mes;;;;=REDONDEAR(E7/3)",
                ]
                try? rows.joined(separator: "\n").write(to: budget, atomically: true, encoding: .utf8)
            }
            UserDefaults.standard.set(true, forKey: "mesa.files.seeded.v2")
        }
        let urls = (try? fm.contentsOfDirectory(at: filesFolder, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])) ?? []
        let sorted = urls.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        // Only publish a new list when something really changed (a name, a size or a date): every window
        // that shows files redraws when it is assigned, and documents reload the list after each autosave.
        let signature = sorted.map { "\($0.lastPathComponent)|\(Self.size(of: $0))|\(Self.modified($0)?.timeIntervalSince1970 ?? 0)" }
        guard signature != filesSignature else { return }
        filesSignature = signature
        files = sorted
    }

    @ObservationIgnored private var filesSignature: [String] = []

    func importFiles(_ urls: [URL]) -> Int {
        var count = 0
        for url in urls {
            let secured = url.startAccessingSecurityScopedResource()
            defer { if secured { url.stopAccessingSecurityScopedResource() } }
            var target = filesFolder.appendingPathComponent(url.lastPathComponent)
            var n = 2
            while FileManager.default.fileExists(atPath: target.path) {
                let base = url.deletingPathExtension().lastPathComponent
                let plain = filesFolder.appendingPathComponent("\(base) \(n)")
                target = url.pathExtension.isEmpty ? plain : plain.appendingPathExtension(url.pathExtension)
                n += 1
            }
            if (try? FileManager.default.copyItem(at: url, to: target)) != nil { count += 1 }
        }
        loadFiles()
        return count
    }

    func deleteFile(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
        loadFiles()
    }

    static func size(of url: URL) -> String {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).flatMap { $0 } ?? 0
        return ByteFormat.string(Int64(bytes))
    }

    static func modified(_ url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate).flatMap { $0 }
    }

    // MARK: Memory

    /// Memory the system still lets this app use, in bytes.
    static func availableMemory() -> Int64 { Int64(os_proc_available_memory()) }
}
