import Foundation

@main enum CareMotionChecks {
    static func main() throws {
        var checks = 0
        func check(_ result: Bool, _ message: String) { precondition(result, message); checks += 1 }
        func near(_ a: Double, _ b: Double, _ message: String) { check(abs(a - b) < 0.00002, message) }
        near(V6CareMotion.duration(.water), 0.6, "600ms watering")
        near(V6CareMotion.duration(.fertilizer), 0.5, "500ms fertilizing")
        for kind in V6CareKind.allCases {
            let duration = V6CareMotion.duration(kind)
            let zero = V6CareMotion.frame(kind, at: 0)
            check(zero.highlightOpacity == 1 && zero.toolOpacity == 0, "root highlights before tool enters")
            for time in [-1.0, duration, duration + 1] {
                let frame = V6CareMotion.frame(kind, at: time)
                check(frame.toolOpacity == 0 && frame.wetOpacity == 0 && frame.highlightOpacity == 0 && frame.rippleOpacity == 0 && frame.particles.isEmpty && frame.plantRotation == 0,
                      "out-of-range frame is completely clear")
            }
            let active = V6CareMotion.frame(kind, at: kind == .water ? 0.2 : 0.16)
            check(active.particles.count == 7, "seven independent particles")
            near(active.toolRotation, kind == .water ? 0.20944 : 0.349066, "exact maximum tool rotation")
            let reduced = V6CareMotion.frame(kind, at: 0.06, reduceMotion: true)
            near(reduced.highlightOpacity, 0.5, "120ms opacity-only accessibility feedback")
            check(reduced.toolOpacity == 0 && reduced.toolOffset == .zero && reduced.plantRotation == 0 && reduced.particles.isEmpty,
                  "reduced motion removes all displacement and particles")
            check(V6CareMotion.frame(kind, at: 0.12, reduceMotion: true).highlightOpacity == 0, "reduced feedback clears")
            for millisecond in 0...Int(duration * 1000) {
                let sample = V6CareMotion.frame(kind, at: Double(millisecond) / 1000)
                check(sample.toolOpacity >= 0 && sample.toolOpacity <= 1 && sample.highlightOpacity >= 0 && sample.highlightOpacity <= 1,
                      "all sampled alpha remains bounded")
                check(abs(sample.plantRotation) <= 0.0349071, "plant stays within two degrees")
            }
        }
        let waterStart = V6CareMotion.frame(.water, at: 0.07).particles[0]
        let waterHalf = V6CareMotion.frame(.water, at: 0.18).particles[0]
        near(waterHalf.offset.x - waterStart.offset.x, 9.5, "water particle falls linearly in x")
        near(waterHalf.offset.y - waterStart.offset.y, 32.5, "water particle falls linearly in y")
        near(V6CareMotion.frame(.water, at: 0.36).plantRotation, 0.034907, "watering sway at 360ms")
        near(V6CareMotion.frame(.fertilizer, at: 0.28).plantRotation, -0.034907, "fertilizing sway at 280ms")
        let plant = V6GardenObject(id: UUID(), root: CGPoint(x: 276, y: 197))
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let playback = V6CarePlayback(plantID: plant.id, kind: .water, startedAt: start, reduceMotion: false, artworkObject: plant)
        near(playback.endsAt.timeIntervalSince(start), 0.6, "playback deadline is independent of hint lifetime")
        let second = V6CarePlayback(plantID: UUID(), kind: .fertilizer, startedAt: start.addingTimeInterval(0.1), reduceMotion: true, artworkObject: plant)
        near(second.endsAt.timeIntervalSince(second.startedAt), 0.12, "independent reduced playback deadline")
        check(playback.plantID != second.plantID && playback.id != second.id, "different plants own independent playbacks")
        let otherView = UUID()
        var gate: Set<UUID> = [otherView]
        V6CarePlayback.updateActiveIDs(&gate, previous: [], current: [playback.id, second.id])
        check(gate == [otherView, playback.id, second.id], "starting effects blocks rewards and guidance")
        V6CarePlayback.updateActiveIDs(&gate, previous: [playback.id, second.id], current: [second.id])
        check(gate == [otherView, second.id], "completed watering releases only its own gate")
        V6CarePlayback.updateActiveIDs(&gate, previous: [second.id], current: [])
        check(gate == [otherView], "finished care leaves no stale IDs and preserves other views")
        V6CarePlayback.updateActiveIDs(&gate, previous: [otherView], current: [])
        check(gate.isEmpty, "tutorial becomes eligible after the final effect completes")
        print("PASS: \(checks) care timeline checks; no simulator")
    }
}
