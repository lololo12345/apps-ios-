import AVFoundation

/// Short sound effects synthesised at launch (no audio files): shots, coins, pops, a cash register…
@MainActor
final class Sound {
    enum Effect: CaseIterable { case bow, shot, shotgun, rifle, coin, pop, cash, upgrade, hurt, splash, unlock, roar }

    static let shared = Sound()
    var enabled = true
    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var buffers: [Effect: AVAudioPCMBuffer] = [:]
    private var next = 0
    private var started = false
    private var lastPlayed: [Effect: CFTimeInterval] = [:]
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!

    private init() {}

    private func start() {
        guard !started else { return }
        started = true
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        for _ in 0..<8 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            players.append(p)
        }
        engine.mainMixerNode.outputVolume = 0.7
        for e in Effect.allCases { buffers[e] = synth(e) }
        try? engine.start()
    }

    /// Starts the audio engine and synthesises every effect now (behind the loading screen), not on the first shot.
    func warmUp() {
        guard enabled else { return }
        start()
    }

    func play(_ effect: Effect, volume: Float = 1) {
        guard enabled else { return }
        start()
        // The same sound at most every 40 ms (a pile of coins should not become a buzz).
        let now = CACurrentMediaTime()
        if let last = lastPlayed[effect], now - last < 0.04 { return }
        lastPlayed[effect] = now
        guard engine.isRunning, let buffer = buffers[effect], !players.isEmpty else { return }
        let p = players[next % players.count]
        next += 1
        p.stop()
        p.volume = volume
        p.scheduleBuffer(buffer, at: nil, options: [])
        p.play()
    }

    private func synth(_ e: Effect) -> AVAudioPCMBuffer {
        let rate = 44_100.0
        let duration: Double = switch e {
        case .bow: 0.22
        case .shot, .rifle: 0.35
        case .shotgun: 0.45
        case .coin: 0.18
        case .pop: 0.1
        case .cash: 0.4
        case .upgrade: 0.45
        case .hurt: 0.2
        case .splash: 0.35
        case .unlock: 0.8
        case .roar: 0.9
        }
        let n = AVAudioFrameCount(duration * rate)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: n)!
        buffer.frameLength = n
        let out = buffer.floatChannelData![0]
        var rng = SplitMix(seed: 9)
        var low = 0.0
        for i in 0..<Int(n) {
            let t = Double(i) / rate
            let noise = rng.unit() * 2 - 1
            var s = 0.0
            switch e {
            case .bow:
                let f = 180 + 600 * exp(-t * 30)
                s = sin(2 * .pi * f * t) * exp(-t * 14) * 0.5 + noise * exp(-t * 60) * 0.25
            case .shot, .rifle:
                low += (noise - low) * 0.18
                s = low * exp(-t * (e == .rifle ? 16 : 22)) * 1.6 + sin(2 * .pi * 90 * t) * exp(-t * 18) * 0.5
            case .shotgun:
                low += (noise - low) * 0.12
                s = low * exp(-t * 11) * 1.9 + sin(2 * .pi * 70 * t) * exp(-t * 12) * 0.6
            case .coin:
                let f = t < 0.06 ? 1_760.0 : 2_640.0
                s = sin(2 * .pi * f * t) * exp(-t * 18) * 0.35
            case .pop:
                s = sin(2 * .pi * (600 - 2_500 * t) * t) * exp(-t * 40) * 0.5
            case .cash:
                s = (sin(2 * .pi * 2_093 * t) + sin(2 * .pi * 2_637 * t) * 0.6) * exp(-t * 9) * 0.25 + noise * exp(-t * 80) * 0.2
            case .upgrade:
                let f = 520 * pow(2, floor(t / 0.11) * 4 / 12)
                s = sin(2 * .pi * f * t) * exp(-(t.truncatingRemainder(dividingBy: 0.11)) * 18) * 0.35
            case .hurt:
                s = sin(2 * .pi * (220 - 300 * t) * t) * exp(-t * 14) * 0.5 + noise * 0.1 * exp(-t * 20)
            case .splash:
                low += (noise - low) * 0.5
                s = low * exp(-t * 9) * 0.5
            case .unlock:
                let notes = [523.25, 659.25, 783.99, 1_046.5]
                let k = min(3, Int(t / 0.13))
                s = (sin(2 * .pi * notes[k] * t) + 0.3 * sin(4 * .pi * notes[k] * t)) * exp(-(t - Double(k) * 0.13) * 6) * 0.3
            case .roar:
                low += (noise - low) * 0.05
                s = (low * 2 + sin(2 * .pi * (95 + 20 * sin(t * 18)) * t) * 0.5) * sin(.pi * t / duration) * 0.8
            }
            out[i] = Float(max(-1, min(1, s)))
        }
        return buffer
    }
}
