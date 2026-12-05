import Foundation

/// Semantic UI events, independent of networking and garden persistence.
nonisolated enum V6SoundCue: String, CaseIterable, Sendable {
    case tap, page, open, dig, water, plant, place, harvest, reward, success, notice, companion, bird
    /// Navigation and routine touches stay silent, including legacy call sites.
    var isSpecialEvent: Bool {
        switch self {
        case .dig, .water, .plant, .harvest, .reward, .success, .companion, .bird: true
        case .tap, .page, .open, .place, .notice: false
        }
    }
    var resource: String { "pq-" + rawValue }
    var priority: Int {
        switch self {
        case .tap, .companion, .bird: 0
        case .reward: 2
        default: 1
        }
    }
    var gain: Float {
        switch self {
        case .tap: 0.30
        case .page, .open, .notice, .companion, .bird: 0.42
        case .reward, .harvest, .success: 0.55
        default: 0.65
        }
    }
    var cooldown: TimeInterval {
        switch self {
        case .tap: 0.085
        case .reward: 0.7
        case .notice: 0.6
        case .water: 0.45
        case .page: 0.24
        case .dig: 0.35
        case .plant: 0.30
        case .harvest: 0.42
        case .success: 0.36
        case .open, .place: 0.18
        case .companion, .bird: 0.35
        }
    }
}

nonisolated enum V6SoundPreferences {
    static let enabledKey = "plantquest.audio.effects.enabled"
    static let volumeKey = "plantquest.audio.effects.volume"
    static let defaultVolume = 0.6
}

/// No delayed queue: stale interactions never make sound later. A meaningful
/// result takes precedence over rapid incidental button sounds.
nonisolated struct V6SoundPlaybackGate {
    private var lastByCue: [V6SoundCue:TimeInterval] = [:]
    private var lastAt: TimeInterval = -.infinity
    private var lastPriority = -1

    mutating func admit(_ cue:V6SoundCue,at now:TimeInterval,enabled:Bool,volume:Double,
                        active:Bool,recording:Bool,interrupted:Bool,voiceOver:Bool) -> Bool {
        guard cue.isSpecialEvent,enabled,volume.isFinite,volume > 0,active,!recording,!interrupted,!voiceOver,now.isFinite else { return false }
        guard now - (lastByCue[cue] ?? -.infinity) >= cue.cooldown else { return false }
        guard now - lastAt >= 0.045 || cue.priority > lastPriority else { return false }
        guard cue.priority >= lastPriority || now - lastAt >= 0.18 else { return false }
        lastByCue[cue] = now;lastAt = now;lastPriority = cue.priority
        return true
    }
}
