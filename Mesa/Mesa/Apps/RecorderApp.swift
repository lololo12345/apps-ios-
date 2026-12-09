import AVFoundation
import SwiftUI

/// Voice notes recorded with the iPhone's microphone, saved as .m4a in Archivos.
@Observable
@MainActor
final class RecorderModel: NSObject, AVAudioPlayerDelegate {
    static let shared = RecorderModel()

    var recording = false
    var started: Date?
    /// Recent input levels (0…1), newest last: drawn as the live waveform.
    var levels: [Double] = Array(repeating: 0, count: 64)
    var playing: URL?
    var progress: Double = 0
    var denied = false

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var timer: Timer?
    /// Playback progress has its own timer: playing a recording while recording must not stop the meter.
    @ObservationIgnored private var playTimer: Timer?

    static func isRecording(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "m4a" && url.lastPathComponent.hasPrefix("Grabación")
    }

    /// Worked out again only when the file list changes: the level meter redraws the window 30 times a
    /// second while recording, and sorting by date reads every file's attributes.
    @ObservationIgnored private var recordingsSource: [URL]?
    @ObservationIgnored private var recordingsCache: [URL] = []

    var recordings: [URL] {
        let files = Desk.shared.services.files
        if files == recordingsSource { return recordingsCache }
        let dated = files.filter(Self.isRecording).map { ($0, DeskServices.modified($0) ?? .distantPast) }
        recordingsCache = dated.sorted { $0.1 > $1.1 }.map(\.0)
        recordingsSource = files
        return recordingsCache
    }

    func toggle() {
        if recording { stop() } else { Task { await start() } }
    }

    private func start() async {
        guard !LaunchOptions.isUITesting else { return }
        stopPlayback()
        let allowed = await AVAudioApplication.requestRecordPermission()
        guard allowed else {
            denied = true
            Desk.shared.notify(.recorder, "Sin acceso al micrófono", "Actívalo en Ajustes del iPhone → Mesa → Micrófono.")
            return
        }
        denied = false
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP])
        try? session.setActive(true)
        let desk = Desk.shared
        let existing = Set(desk.services.files.map(\.lastPathComponent))
        var n = recordings.count + 1
        while existing.contains("Grabación \(n).m4a") { n += 1 }
        let url = desk.services.filesFolder.appendingPathComponent("Grabación \(n).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        guard let r = try? AVAudioRecorder(url: url, settings: settings) else { return }
        r.isMeteringEnabled = true
        guard r.record() else { return }
        recorder = r
        withAnimation(.spring(duration: 0.4)) {
            recording = true
            started = Date()
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.meter() }
        }
    }

    private func meter() {
        guard let r = recorder else { return }
        r.updateMeters()
        let power = Double(r.averagePower(forChannel: 0))   // −160…0 dB
        let level = max(0, min(1, pow(10, power / 35)))
        levels.removeFirst()
        levels.append(level)
    }

    func stop() {
        recorder?.stop()
        recorder = nil
        timer?.invalidate()
        timer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        withAnimation(.spring(duration: 0.4)) {
            recording = false
            started = nil
            levels = Array(repeating: 0, count: 64)
        }
        Desk.shared.services.loadFiles()
        if let newest = recordings.first {
            Desk.shared.notify(.recorder, "Grabación guardada", "\(newest.deletingPathExtension().lastPathComponent) está en Archivos.")
        }
    }

    func play(_ url: URL) {
        if playing == url { stopPlayback(); return }
        stopPlayback()
        // While recording, the session already plays and records: switching it to playback would cut the recording.
        if !recording {
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            try? AVAudioSession.sharedInstance().setActive(true)
        }
        guard let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.delegate = self
        p.play()
        player = p
        playing = url
        progress = 0
        playTimer?.invalidate()
        playTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let p = self.player, p.duration > 0 else { return }
                self.progress = p.currentTime / p.duration
            }
        }
    }

    func stopPlayback() {
        player?.stop()
        player = nil
        playTimer?.invalidate()
        playTimer = nil
        withAnimation(.smooth) {
            playing = nil
            progress = 0
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.stopPlayback() }
    }

    /// Lengths are read once per file (opening an audio file in every redraw would be slow).
    private static var durations: [String: String] = [:]

    static func duration(_ url: URL) -> String {
        let key = url.path + "#\(DeskServices.modified(url)?.timeIntervalSince1970 ?? 0)"
        if let hit = durations[key] { return hit }
        let text = (try? AVAudioPlayer(contentsOf: url)).map { clock($0.duration) } ?? ""
        durations[key] = text
        return text
    }

    static func clock(_ t: TimeInterval) -> String {
        let s = Int(t)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct RecorderWindow: View {
    var body: some View {
        let m = RecorderModel.shared
        let desk = Desk.shared
        VStack(spacing: 14) {
            // Live waveform + timer in a glass card.
            VStack(spacing: 10) {
                Waveform(levels: m.levels, active: m.recording)
                    .frame(height: 90)
                Group {
                    if let started = m.started {
                        // Tenths of a second: ten updates a second are enough (not 120).
                        TimelineView(.periodic(from: started, by: 0.1)) { ctx in
                            let t = ctx.date.timeIntervalSince(started)
                            Text(String(format: "%d:%02d,%d", Int(t) / 60, Int(t) % 60, Int(t * 10) % 10))
                        }
                    } else {
                        Text("0:00,0")
                    }
                }
                .font(.system(size: 34, weight: .light, design: .rounded).monospacedDigit())
                .foregroundStyle(m.recording ? Color.primary : .secondary)

                RecordButton(recording: m.recording) { m.toggle() }
                Text(m.recording ? "Grabando con el micrófono del iPhone" : m.denied ? "Mesa no tiene permiso para usar el micrófono" : "Pulsa para grabar una nota de voz")
                    .font(.system(size: 12))
                    .foregroundStyle(m.denied ? Color.orange : .secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(AppID.recorder.tint.opacity(m.recording ? 0.14 : 0.06)))
            .animation(.smooth, value: m.recording)

            HStack {
                SidebarHeader(title: "Grabaciones")
                Spacer()
                Text("\(m.recordings.count)").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            if m.recordings.isEmpty {
                DeskEmpty(symbol: "waveform", title: "Aún no hay grabaciones", message: "Tus notas de voz aparecerán aquí y en Archivos.")
            } else {
                DeskScroll(id: "recorder.list") {
                    VStack(spacing: 2) {
                        ForEach(m.recordings, id: \.self) { url in
                            RecordingRow(url: url, playing: m.playing == url, progress: m.playing == url ? m.progress : 0)
                        }
                    }
                }
            }
        }
        .padding(14)
        .onDisappear { if desk.wm.windows.allSatisfy({ $0.app != .recorder }) { m.stopPlayback() } }
    }
}

private struct RecordButton: View {
    let recording: Bool
    let action: () -> Void

    var body: some View {
        let hovered = Hovering.isHovered("recorder.record")
        ZStack {
            Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 3).frame(width: 64, height: 64)
            RoundedRectangle(cornerRadius: recording ? 6 : 25, style: .continuous)
                .fill(Color.red.gradient)
                .frame(width: recording ? 26 : 50, height: recording ? 26 : 50)
        }
        .scaleEffect(hovered ? 1.06 : 1)
        .animation(.spring(duration: 0.35, bounce: 0.3), value: recording)
        .animation(.snappy(duration: 0.15), value: hovered)
        .contentShape(Circle())
        .onDeskClick("recorder.record", action)
        .accessibilityElement()
        .accessibilityIdentifier("recorder.record")
        .accessibilityAddTraits(.isButton)
    }
}

private struct RecordingRow: View {
    let url: URL
    let playing: Bool
    let progress: Double

    var body: some View {
        let m = RecorderModel.shared
        let desk = Desk.shared
        DeskRow(id: "recording.\(url.lastPathComponent)", selected: playing, tint: AppID.recorder.tint, action: { m.play(url) }, menu: {
            [
                MenuEntry(title: playing ? "Detener" : "Reproducir", symbol: playing ? "stop.fill" : "play.fill") { m.play(url) },
                MenuEntry(title: "Mostrar en Archivos", symbol: "folder") { desk.activateOrOpen(.files) },
                .divider,
                MenuEntry(title: "Borrar", symbol: "trash", destructive: true) {
                    if playing { m.stopPlayback() }
                    desk.services.deleteFile(url)
                },
            ]
        }) {
            HStack(spacing: 10) {
                Image(systemName: playing ? "stop.circle.fill" : "play.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(AppID.recorder.tint)
                    .contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 3) {
                    Text(url.deletingPathExtension().lastPathComponent).font(.system(size: 13, weight: .semibold))
                    if playing {
                        ProgressView(value: progress).tint(AppID.recorder.tint)
                    } else {
                        Text((DeskServices.modified(url) ?? Date()).formatted(.dateTime.day().month(.wide).hour().minute().locale(DeskDate.locale)))
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Text(RecorderModel.duration(url)).font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary)
            }
        }
    }
}

/// Bars that follow the microphone level (flat and quiet when idle).
private struct Waveform: View {
    let levels: [Double]
    let active: Bool

    var body: some View {
        Canvas { ctx, size in
            let n = levels.count
            let w = size.width / CGFloat(n)
            for (i, level) in levels.enumerated() {
                let h = max(3, CGFloat(level) * size.height)
                let rect = CGRect(x: CGFloat(i) * w + w * 0.2, y: (size.height - h) / 2, width: w * 0.6, height: h)
                let fade = 0.35 + 0.65 * Double(i) / Double(max(1, n - 1))
                ctx.fill(Path(roundedRect: rect, cornerRadius: w * 0.3), with: .color((active ? Color.red : Color.secondary).opacity(fade)))
            }
        }
    }
}
