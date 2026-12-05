import Foundation
import CoreGraphics

/// Samples the full finger path, including cells crossed between touch events.
struct V6DigStroke {
    private var previousPoint: CGPoint?
    private var visited: Set<V6GardenCell> = []
    var stopped = false

    mutating func cells(from initialPoint: CGPoint, to point: CGPoint, spacing: CGFloat,
                        cellAt: (CGPoint) -> V6GardenCell) -> [V6GardenCell] {
        guard !stopped, point.x.isFinite, point.y.isFinite else { return [] }
        let start = previousPoint ?? initialPoint
        guard start.x.isFinite, start.y.isFinite else { return [] }
        previousPoint = point
        let distance = hypot(point.x - start.x, point.y - start.y)
        let samples = max(1, Int(min(256, ceil(distance / max(1, spacing)))))
        var result: [V6GardenCell] = []
        for index in 0...samples {
            let fraction = CGFloat(index) / CGFloat(samples)
            let sample = CGPoint(x: start.x + (point.x - start.x) * fraction,
                                 y: start.y + (point.y - start.y) * fraction)
            let cell = cellAt(sample)
            if visited.insert(cell).inserted { result.append(cell) }
        }
        return result
    }
}

/// Figma 1276:811 / Page 14. Values are from its CSS motion export, sampled
/// once per successful dig. The canvas preview loops; the product handoff
/// (1276:1002) explicitly requires one independent, non-restarting playback.
enum V6DigMotion {
    static let duration = 0.280
    static let reducedDuration = 0.120

    struct Frame {
        var soilOpacity: Double
        var soilScale: Double
        var highlightOpacity: Double
        var hoeOpacity: Double
        var hoeOffset: CGPoint
        var hoeRotation: Double
        var particleOpacities: [Double]
        var particleOffsets: [CGPoint]
    }

    static func frame(at time: TimeInterval, reduceMotion: Bool) -> Frame {
        if reduceMotion {
            return Frame(soilOpacity: min(1, max(0, time / reducedDuration)), soilScale: 1,
                         highlightOpacity: 0, hoeOpacity: 0, hoeOffset: .zero, hoeRotation: 0,
                         particleOpacities: [], particleOffsets: [])
        }
        return Frame(soilOpacity: soilOpacity.value(at: time), soilScale: soilScale.value(at: time),
                     highlightOpacity: highlight.value(at: time), hoeOpacity: hoeOpacity.value(at: time),
                     hoeOffset: CGPoint(x: hoeX.value(at: time), y: hoeY.value(at: time)),
                     hoeRotation: hoeRotation.value(at: time),
                     particleOpacities: (0..<6).map { ($0 < 4 ? earlyDust : lateDust).value(at: time) },
                     particleOffsets: particleTracks.map { CGPoint(x: $0.x.value(at: time), y: $0.y.value(at: time)) })
    }

    // Positions remain in the 3× Figma coordinate system. Rendering applies
    // the shared garden scale / 3 once, to geometry and movement together.
    private static let soilOpacity = Track([0,70,100,140,280], [0,0,0.48,1,1], eased: [1,2])
    private static let soilScale = Track([0,100,160,220,280], [1,0.97,1.02,0.99,1], eased: [0,1,2,3])
    private static let highlight = Track([0,40,100,160,220,280], [1,1,0.65,0.3,0,0], eased: [1,2,3])
    private static let hoeOpacity = Track([0,20,100,160,200,280], [0,1,1,0.32,0,0], eased: [0,2])
    private static let hoeRotation = Track([0,40,100,160,220,280], [0.105,0.105,0,0.087,0.105,0.105], eased: [1,2,3])
    private static let hoeX = Track([0,40,100,160,220,280], [28,28,0,22,28,28], eased: [1,2,3])
    private static let hoeY = Track([0,40,100,160,220,280], [-48,-48,0,-35,-45,-45], eased: [1,2,3])
    private static let earlyDust = Track([0,90,100,140,200,240,280], [0,0,0.7,0.8,0.3,0,0], eased: [1,2,3,4])
    private static let lateDust = Track([0,100,140,200,240,280], [0,0,0.8,0.3,0,0], eased: [1,2,3])
    private static let particleTracks: [(x: Track, y: Track)] = [
        dust([-14,-56,-64.4,-64.4], [-7,-28,-26.2,-22.2]),
        dust([10.5,42,48.3,48.3], [-9.75,-39,-38.85,-34.85]),
        dust([17,68,78.2,78.2], [0.75,3,9.45,13.45]),
        dust([-16,-64,-73.6,-73.6], [4.5,18,26.7,30.7]),
        dust([6.25,25,28.75,28.75], [9.75,39,50.85,54.85]),
        dust([-5.5,-22,-25.3,-25.3], [10.5,42,54.3,58.3])
    ]

    private static func dust(_ x: [Double], _ y: [Double]) -> (Track, Track) {
        // The motion export specifies linear particle translations, separately
        // from their eased opacity tracks. Do not apply the hoe's curve here.
        (Track([0,100,160,220,280], [0] + x), Track([0,100,160,220,280], [0] + y))
    }

    private struct Track {
        let times: [Double]
        let values: [Double]
        let eased: Set<Int>

        init(_ milliseconds: [Double], _ values: [Double], eased: Set<Int> = []) {
            precondition(milliseconds.count == values.count && values.count > 1)
            times = milliseconds.map { $0 / 1000 }; self.values = values; self.eased = eased
        }

        func value(at time: TimeInterval) -> Double {
            guard time > times[0] else { return values[0] }
            guard let end = times.firstIndex(where: { $0 > time }) else { return values.last! }
            let start = end - 1
            let fraction = (time - times[start]) / (times[end] - times[start])
            let progress = eased.contains(start) ? V6DigMotion.easeOut(fraction) : fraction
            return values[start] + (values[end] - values[start]) * progress
        }
    }

    /// Invert the exported cubic-bezier(0.23, 1, 0.32, 1) x coordinate to
    /// evaluate y at elapsed time. A linear time-to-y shortcut changes timing.
    private static func easeOut(_ fraction: Double) -> Double {
        if fraction <= 0 { return 0 }
        if fraction >= 1 { return 1 }
        var lower = 0.0, upper = 1.0
        for _ in 0..<18 {
            let t = (lower + upper) / 2, inverse = 1 - t
            let x = 3 * inverse * inverse * t * 0.23 + 3 * inverse * t * t * 0.32 + t * t * t
            if x < fraction { lower = t } else { upper = t }
        }
        let inverse = 1 - (lower + upper) / 2
        return 1 - inverse * inverse * inverse
    }
}

struct V6DigPlayback: Identifiable {
    let id = UUID()
    let cell: V6GardenCell
    let startedAt: Date
    let reduceMotion: Bool
    var endsAt: Date { startedAt.addingTimeInterval(reduceMotion ? V6DigMotion.reducedDuration : V6DigMotion.duration) }
}
