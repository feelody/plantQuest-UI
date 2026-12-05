import Foundation
import CoreGraphics

enum V6CareKind: String, CaseIterable { case water, fertilizer }

/// Page 17 / 1326:2. Positions are relative to the root (276,197) in the
/// 440×268 storyboard. Production uses 48/72 of this local magnification.
enum V6CareMotion {
    static let reducedDuration = 0.120
    static func duration(_ kind: V6CareKind) -> TimeInterval { kind == .water ? 0.600 : 0.500 }

    struct Particle {
        var offset: CGPoint
        var opacity: Double
        let size: CGSize
        let asset: String
    }
    struct Frame {
        var toolOffset: CGPoint = .zero
        var toolRotation = 0.0
        var toolOpacity = 0.0
        var plantRotation = 0.0
        var wetOpacity = 0.0
        var highlightOpacity = 0.0
        var rippleOpacity = 0.0
        var particles: [Particle] = []
    }

    static func frame(_ kind: V6CareKind, at time: TimeInterval, reduceMotion: Bool = false) -> Frame {
        guard time >= 0, time < (reduceMotion ? reducedDuration : duration(kind)) else { return Frame() }
        if reduceMotion { return Frame(highlightOpacity: 1 - time / reducedDuration) }
        let progress = time / duration(kind) * 100
        let nodes = kind == .water ? waterNodes : fertilizerNodes
        let tool = nodes[11]
        let particles = (0..<7).map { index -> Particle in
            let node = nodes[4 + index]
            let small = index.isMultiple(of: 2)
            let size = kind == .water ? CGSize(width: 8.8, height: 13.4149)
                : CGSize(width: small ? 6.5 : 7.5, height: small ? 6 : 7)
            // SVG drop includes its stroke bleed: -0.4, -1.265475.
            let origin = kind == .water ? CGPoint(x: 213 - 276 - 0.4, y: 127 - 197 - 1.265475)
                : CGPoint(x: 193 - 276, y: 105 - 197)
            return Particle(offset: CGPoint(x: origin.x + node.x.value(at: progress), y: origin.y + node.y.value(at: progress)),
                            opacity: node.opacity.value(at: progress), size: size,
                            asset: kind == .water ? "V6Care17Drop" : small ? "V6Care17GrainSmall" : "V6Care17GrainLarge")
        }
        return Frame(toolOffset: CGPoint(x: tool.x.value(at: progress), y: tool.y.value(at: progress)),
                     toolRotation: tool.rotation.value(at: progress), toolOpacity: tool.opacity.value(at: progress),
                     plantRotation: nodes[2].rotation.value(at: progress), wetOpacity: nodes[0].opacity.value(at: progress),
                     highlightOpacity: nodes[1].opacity.value(at: progress), rippleOpacity: nodes[3].opacity.value(at: progress),
                     particles: particles)
    }

    struct Node {
        var opacity = Track([0,100], [1,1])
        var rotation = Track([0,100], [0,0])
        var x = Track([0,100], [0,0])
        var y = Track([0,100], [0,0])
    }
    struct Track {
        let times: [Double]
        let values: [Double]
        let eased: Set<Int>
        init(_ times: [Double], _ values: [Double], eased: [Int] = []) {
            precondition(times.count == values.count && times.count >= 2)
            self.times = times; self.values = values; self.eased = Set(eased)
        }
        func value(at time: Double) -> Double {
            guard time > times[0] else { return values[0] }
            guard let end = times.firstIndex(where: { $0 > time }) else { return values.last! }
            let start = end - 1
            let fraction = (time - times[start]) / (times[end] - times[start])
            let progress = eased.contains(start) ? easeOut(fraction) : fraction
            return values[start] + (values[end] - values[start]) * progress
        }
    }
    private static func easeOut(_ fraction: Double) -> Double {
        if fraction <= 0 { return 0 }; if fraction >= 1 { return 1 }
        var low = 0.0, high = 1.0
        for _ in 0..<20 {
            let t = (low + high) / 2, inverse = 1 - t
            let x = 3 * inverse * inverse * t * 0.23 + 3 * inverse * t * t * 0.32 + t * t * t
            if x < fraction { low = t } else { high = t }
        }
        return 1 - pow(1 - (low + high) / 2, 3)
    }
}

struct V6CarePlayback: Identifiable {
    /// Release only this view's completed effects, preserving any other care animation.
    static func updateActiveIDs(_ active: inout Set<UUID>, previous: [UUID], current: [UUID]) {
        active.subtract(Set(previous).subtracting(current))
        active.formUnion(current)
    }

    let id = UUID()
    let plantID: UUID
    let kind: V6CareKind
    let startedAt: Date
    let reduceMotion: Bool
    /// Freeze only the displayed stage while the real care result settles.
    let artworkObject: V6GardenObject
    var endsAt: Date { startedAt.addingTimeInterval(reduceMotion ? V6CareMotion.reducedDuration : V6CareMotion.duration(kind)) }
}
