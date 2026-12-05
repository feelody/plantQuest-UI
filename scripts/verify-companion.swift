import Foundation

@main struct CheckCompanion {
    static func main() {
        var checks = 0
        func check(_ condition: @autoclosure () -> Bool, _ name: String) {
            precondition(condition(), name); checks += 1
        }
        var state = V6CompanionInteraction()
        check(state.tap(at: 10, guidance: "开垦", affectionRoll: 0), "first tap accepted")
        check(state.message?.kind == .guidance, "first tap guides even with lucky roll")
        check(!state.tap(at: 10.399, guidance: "开垦", affectionRoll: 0), "400ms debounce")
        check(state.sequence == 1 && state.consecutiveTaps == 1, "ignored tap leaves counters unchanged")
        check(state.tap(at: 10.5, guidance: "开垦", affectionRoll: 0), "second tap accepted")
        check(state.message?.kind == .knowledge, "knowledge alternates")
        check(state.tap(at: 11, guidance: "开垦", affectionRoll: 0.0999), "third tap accepted")
        check(state.message?.kind == .affection, "third consecutive tap can react playfully")
        check(state.tap(at: 11.5, guidance: "新提醒", affectionRoll: 0.1), "fourth tap accepted")
        check(state.message?.kind == .guidance && state.message?.body == "新提醒", "10 percent boundary and current guidance")
        check(state.tap(at: 15, guidance: "新提醒", affectionRoll: 0), "tap after pause")
        check(state.consecutiveTaps == 1 && state.message?.kind == .knowledge, "pause resets only streak")
        let knowledge = state.message?.body
        _ = state.tap(at: 15.5, guidance: "新提醒", affectionRoll: 1)
        _ = state.tap(at: 16, guidance: "新提醒", affectionRoll: 1)
        check(state.message?.body != knowledge, "knowledge advances without repetition")
        state.dismiss(); check(state.message == nil, "single message can be dismissed")
        check(V6CompanionInteraction.bubbleLifetime == 4, "four-second lifetime")
        check(Set(V6CompanionInteraction.facts).count == V6CompanionInteraction.facts.count, "unique facts")
        for size in [CGSize(width: 393,height: 852), .init(width: 375,height: 667),
                     .init(width: 440,height: 956), .init(width: 1024,height: 768)] {
            let scale = V6CompanionProjection.scale(in: size)
            let feet = V6CompanionProjection.feet(in: size)
            let patch = V6CompanionProjection.point(.init(x: 200,y: 166.5),in: size)
            check(abs(feet.x - patch.x + 1.5 * scale) < 0.00001, "shared horizontal background crop")
            check(abs(feet.y - patch.y - 20 * scale) < 0.00001, "feet stay on doorway repair")
            check(V6CompanionProjection.bubbleTop(in: size) > feet.y, "bubble below feet")
        }
        for crown in V6CompanionCrown.allCases {
            let metrics = crown.artworkMetrics
            check(metrics.height > 0 && metrics.offset.isFinite, "finite crown geometry")
        }
        print("Companion interaction and geometry: \(checks) checks passed")
    }
}
