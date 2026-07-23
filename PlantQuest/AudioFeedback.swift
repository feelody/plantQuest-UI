import AVFAudio
import Foundation

enum AudioCue: CaseIterable {
    case cameraShutter
    case paperSlide
    case pencilMark
    case completionStamp
}

@MainActor
enum AudioFeedback {
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: "soundEnabled") as? Bool ?? true
    }

    static var isAmbientEnabled: Bool {
        isEnabled
            && (UserDefaults.standard.object(forKey: "ambientNatureEnabled") as? Bool ?? false)
    }

    static func play(_ cue: AudioCue) {
        guard isEnabled else { return }
        AudioFeedbackEngine.shared.play(cue)
    }

    static func startAmbientNature() {
        guard isAmbientEnabled else { return }
        AudioFeedbackEngine.shared.startAmbientNature()
    }

    static func stopAmbientNature() {
        AudioFeedbackEngine.shared.stopAmbientNature()
    }
}

@MainActor
private final class AudioFeedbackEngine {
    static let shared = AudioFeedbackEngine()

    private let engine = AVAudioEngine()
    private let cuePlayer = AVAudioPlayerNode()
    private let ambientPlayer = AVAudioPlayerNode()
    private let sampleRate = 44_100.0
    private lazy var format = AVAudioFormat(
        standardFormatWithSampleRate: sampleRate,
        channels: 1
    )!
    private var isPrepared = false

    private init() {
        engine.attach(cuePlayer)
        engine.attach(ambientPlayer)
        engine.connect(cuePlayer, to: engine.mainMixerNode, format: format)
        engine.connect(ambientPlayer, to: engine.mainMixerNode, format: format)
    }

    func play(_ cue: AudioCue) {
        guard prepareIfNeeded(), let buffer = makeCueBuffer(cue) else { return }
        cuePlayer.stop()
        cuePlayer.scheduleBuffer(buffer, at: nil)
        cuePlayer.play()
    }

    func startAmbientNature() {
        guard prepareIfNeeded(), !ambientPlayer.isPlaying else { return }
        guard let buffer = makeAmbientBuffer() else { return }
        ambientPlayer.scheduleBuffer(buffer, at: nil, options: .loops)
        ambientPlayer.volume = 0.20
        ambientPlayer.play()
    }

    func stopAmbientNature() {
        ambientPlayer.stop()
    }

    private func prepareIfNeeded() -> Bool {
        if isPrepared, engine.isRunning {
            return true
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            engine.prepare()
            try engine.start()
            isPrepared = true
            return true
        } catch {
            return false
        }
    }

    private func makeCueBuffer(_ cue: AudioCue) -> AVAudioPCMBuffer? {
        let duration: Double
        switch cue {
        case .cameraShutter: duration = 0.13
        case .paperSlide: duration = 0.24
        case .pencilMark: duration = 0.16
        case .completionStamp: duration = 0.28
        }

        return makeBuffer(duration: duration) { index, time, random in
            switch cue {
            case .cameraShutter:
                let first = exp(-time * 95) * sin(2 * .pi * 1_800 * time)
                let secondTime = max(time - 0.055, 0)
                let second = time >= 0.055
                    ? exp(-secondTime * 115) * sin(2 * .pi * 1_250 * secondTime)
                    : 0
                return Float((first + second) * 0.34 + random * exp(-time * 120) * 0.12)

            case .paperSlide:
                let envelope = sin(.pi * min(time / duration, 1))
                let texture = random * (0.55 + 0.45 * sin(2 * .pi * 7 * time))
                return Float(texture * envelope * 0.11)

            case .pencilMark:
                let envelope = sin(.pi * min(time / duration, 1))
                let grain = random * 0.07
                let scratch = sin(2 * .pi * (1_650 + Double(index % 37) * 9) * time) * 0.035
                return Float((grain + scratch) * envelope)

            case .completionStamp:
                let impact = exp(-time * 18) * sin(2 * .pi * 92 * time) * 0.42
                let paper = random * exp(-time * 48) * 0.15
                let reboundTime = max(time - 0.12, 0)
                let rebound = time >= 0.12
                    ? exp(-reboundTime * 35) * sin(2 * .pi * 170 * reboundTime) * 0.10
                    : 0
                return Float(impact + paper + rebound)
            }
        }
    }

    private func makeAmbientBuffer() -> AVAudioPCMBuffer? {
        let duration = 8.0
        return makeBuffer(duration: duration) { _, time, random in
            var sample = random * 0.006
            sample += birdChirp(time: time, start: 1.15, duration: 0.22, baseFrequency: 2_180)
            sample += birdChirp(time: time, start: 1.48, duration: 0.16, baseFrequency: 2_640)
            sample += birdChirp(time: time, start: 5.20, duration: 0.26, baseFrequency: 1_920)
            return Float(sample)
        }
    }

    private func makeBuffer(
        duration: Double,
        sample: (_ index: Int, _ time: Double, _ random: Double) -> Float
    ) -> AVAudioPCMBuffer? {
        let frameCount = AVAudioFrameCount(duration * sampleRate)
        guard
            let buffer = AVAudioPCMBuffer(
                pcmFormat: format,
                frameCapacity: frameCount
            ),
            let channel = buffer.floatChannelData?[0]
        else {
            return nil
        }

        buffer.frameLength = frameCount
        var randomState: UInt64 = 0x5EED_CAFE
        for index in 0..<Int(frameCount) {
            randomState = randomState &* 6_364_136_223_846_793_005 &+ 1
            let unit = Double((randomState >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF)
            let noise = unit * 2 - 1
            let time = Double(index) / sampleRate
            channel[index] = max(-0.82, min(0.82, sample(index, time, noise)))
        }
        return buffer
    }

    private func birdChirp(
        time: Double,
        start: Double,
        duration: Double,
        baseFrequency: Double
    ) -> Double {
        let local = time - start
        guard local >= 0, local <= duration else { return 0 }
        let envelope = pow(sin(.pi * local / duration), 2)
        let sweep = baseFrequency + 760 * (local / duration)
        return sin(2 * .pi * sweep * local) * envelope * 0.055
    }
}
