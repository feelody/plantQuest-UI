import CoreHaptics
import UIKit

enum PlantQuestHaptic: String, CaseIterable {
    case selection
    case discovery
    case decision
    case completion
    case warning

    struct Pulse: Equatable {
        let relativeTime: TimeInterval
        let intensity: Float
        let sharpness: Float
    }

    var pulses: [Pulse] {
        switch self {
        case .selection:
            [
                Pulse(relativeTime: 0, intensity: 0.28, sharpness: 0.52)
            ]
        case .discovery:
            [
                Pulse(relativeTime: 0, intensity: 0.38, sharpness: 0.20),
                Pulse(relativeTime: 0.09, intensity: 0.66, sharpness: 0.32)
            ]
        case .decision:
            [
                Pulse(relativeTime: 0, intensity: 0.70, sharpness: 0.78)
            ]
        case .completion:
            [
                Pulse(relativeTime: 0, intensity: 0.32, sharpness: 0.22),
                Pulse(relativeTime: 0.12, intensity: 0.56, sharpness: 0.34),
                Pulse(relativeTime: 0.26, intensity: 0.96, sharpness: 0.54)
            ]
        case .warning:
            [
                Pulse(relativeTime: 0, intensity: 0.84, sharpness: 0.84),
                Pulse(relativeTime: 0.13, intensity: 0.68, sharpness: 0.76)
            ]
        }
    }
}

@MainActor
private final class CoreHapticService {
    static let shared = CoreHapticService()

    private var engine: CHHapticEngine?

    private init() {}

    func play(_ semantic: PlantQuestHaptic) -> Bool {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            return false
        }

        do {
            let activeEngine = try preparedEngine()
            let events = semantic.pulses.map { pulse in
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(
                            parameterID: .hapticIntensity,
                            value: pulse.intensity
                        ),
                        CHHapticEventParameter(
                            parameterID: .hapticSharpness,
                            value: pulse.sharpness
                        )
                    ],
                    relativeTime: pulse.relativeTime
                )
            }
            let pattern = try CHHapticPattern(events: events, parameters: [])
            let player = try activeEngine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
            return true
        } catch {
            engine = nil
            return false
        }
    }

    private func preparedEngine() throws -> CHHapticEngine {
        if let engine {
            try engine.start()
            return engine
        }

        let newEngine = try CHHapticEngine()
        newEngine.isAutoShutdownEnabled = true
        try newEngine.start()
        engine = newEngine
        return newEngine
    }
}

@MainActor
enum HapticFeedback {
    private static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: "hapticsEnabled") as? Bool ?? true
    }

    static func selection() {
        guard isEnabled else { return }
        guard !CoreHapticService.shared.play(.selection) else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func evidenceFound() {
        AudioFeedback.play(.paperSlide)
        guard isEnabled else { return }
        guard !CoreHapticService.shared.play(.discovery) else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.78)
    }

    static func hypothesisChanged() {
        AudioFeedback.play(.pencilMark)
        guard isEnabled else { return }
        guard !CoreHapticService.shared.play(.decision) else { return }
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.68)
    }

    static func investigationCompleted() {
        guard isEnabled else { return }
        guard !CoreHapticService.shared.play(.completion) else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func evidenceChainAssembled() {
        AudioFeedback.play(.completionStamp)
        guard isEnabled else { return }
        guard !CoreHapticService.shared.play(.completion) else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        guard isEnabled else { return }
        guard !CoreHapticService.shared.play(.warning) else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
