import Foundation
import CoreGraphics

@main struct DiggingChecks {
    @MainActor static func main() throws {
        var checks = 0
        func check(_ condition: Bool, _ message: String) {
            precondition(condition, message); checks += 1
        }
        func near(_ value: Double, _ expected: Double, _ message: String) {
            check(abs(value - expected) < 0.0001, "\(message): \(value) != \(expected)")
        }
        func frame(_ ms: Double) -> V6DigMotion.Frame { V6DigMotion.frame(at: ms/1000, reduceMotion: false) }
        near(frame(0).soilOpacity, 0, "soil starts invisible")
        near(frame(0).highlightOpacity, 1, "target highlights immediately")
        near(frame(40).hoeOpacity, 1, "40ms hoe fully visible")
        near(frame(40).hoeOffset.x, 28, "40ms raised x / 3× source")
        near(frame(40).hoeOffset.y, -48, "40ms raised y / 3× source")
        near(frame(40).hoeRotation, 0.105, "40ms exported rotation radians")
        near(frame(70).soilOpacity, 0, "soil does not appear before impact")
        near(frame(100).soilOpacity, 0.48, "100ms impact opacity")
        near(frame(100).soilScale, 0.97, "100ms compression")
        near(frame(100).hoeOffset.x, 0, "100ms blade at target x")
        near(frame(100).hoeOffset.y, 0, "100ms blade at target y")
        near(frame(100).hoeRotation, 0, "100ms contact angle")
        near(frame(100).particleOpacities[0], 0.7, "first dust appears at impact")
        near(frame(100).particleOpacities[4], 0, "last two particles enter later")
        near(frame(160).soilScale, 1.02, "160ms soil rebound")
        near(frame(160).soilOpacity, 1, "160ms soil fully visible")
        near(frame(160).hoeOpacity, 0.32, "160ms hoe retracts")
        near(frame(160).particleOffsets[0].x, -56, "160ms particle 1 x")
        near(frame(160).particleOffsets[0].y, -28, "160ms particle 1 y")
        near(frame(160).particleOffsets[5].x, -22, "160ms particle 6 x")
        near(frame(160).particleOffsets[5].y, 42, "160ms particle 6 y")
        near(frame(220).soilScale, 0.99, "220ms settling")
        near(frame(220).hoeOpacity, 0, "220ms hoe removed")
        near(frame(220).highlightOpacity, 0, "220ms highlight removed")
        near(frame(280).soilScale, 1, "280ms steady soil")
        near(frame(280).soilOpacity, 1, "280ms final terrain")
        check(frame(280).particleOpacities.allSatisfy { $0 == 0 }, "280ms no remaining particles")
        near(frame(500).hoeOpacity, 0, "animation never loops")
        check(frame(70).hoeOffset.x < 14, "hoe uses the strong Figma ease-out, not linear interpolation")
        for ms in stride(from: 0.0, through: 360, by: 5) {
            let sample = frame(ms)
            check(sample.soilOpacity >= 0 && sample.soilOpacity <= 1, "soil opacity bounded")
            check(sample.particleOffsets.count == 6, "at most six particles")
        }
        let reduced = V6DigMotion.frame(at: 0.06, reduceMotion: true)
        near(reduced.soilOpacity, 0.5, "reduced-motion fade midpoint")
        near(reduced.soilScale, 1, "reduced-motion removes scaling")
        check(reduced.hoeOpacity == 0 && reduced.highlightOpacity == 0 && reduced.particleOffsets.isEmpty,
              "reduced-motion removes hoe, dust and highlight")
        near(V6DigMotion.frame(at: 0.12, reduceMotion: true).soilOpacity, 1, "reduced-motion finishes at 120ms")
        let root = URL(fileURLWithPath: "/private/tmp/plantquest-digging-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        var state = V6ExperienceSnapshot.formal; state.points = 6
        let url = root.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: url)
        let store = V6ExperienceStore(saveURL: url)
        let a = V6GardenCell(column: 2,row: 0), b = V6GardenCell(column: 3,row: 0)
        check(V6GardenGround.pavingOptions == [.path,.grass], "paving no longer offers soil")
        do { try store.pave(.soil,at: a); check(false,"paving must not call dig") }
        catch { check(error as? V6GardenCommandError == .requiresDigTool,"paving rejects soil explicitly") }
        check(store.current.points == 6 && store.current.dugCells.isEmpty,"invalid paving does not debit or dig")
        try store.dig(a)
        check(store.current.points == 4 && store.current.dugCells.contains(a),"successful dig debits exactly once")
        do { try store.dig(a); check(false,"repeated dig rejected") }
        catch { check(store.current.points == 4,"same-cell repeat never charges twice") }
        try store.dig(b)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let first = V6DigPlayback(cell:a,startedAt:now,reduceMotion:false)
        let next = V6DigPlayback(cell:b,startedAt:now.addingTimeInterval(0.04),reduceMotion:false)
        check(first.id != next.id && next.endsAt > first.endsAt,"different cells have independent playback identities and clocks")
        check(store.current.points == 2 && store.current.dugCells.contains(b),"adjacent dig proceeds without waiting for animation")
        try store.pave(.path,at:a)
        check(!store.current.dugCells.contains(a) && store.current.pavedCells?.contains(a) == true,"path replaces soil without new digging")
        check(store.current.points == 2,"paving does not charge digging fee")
        try store.pave(.grass,at:a)
        check(!store.current.dugCells.contains(a) && store.current.pavedCells?.contains(a) == false,"restore grass removes paving")
        let saved = V6ExperienceStore(saveURL:url)
        check(saved.current.dugCells == [b] && saved.current.points == 2,"ground and balance persist without transient animation data")
        var stroke = V6DigStroke()
        let cellAt: (CGPoint) -> V6GardenCell = { .init(column: Int($0.x / 10), row: Int($0.y / 10)) }
        let start = CGPoint(x: 5, y: 5)
        let horizontal = stroke.cells(from: start, to: CGPoint(x: 55, y: 5), spacing: 3, cellAt: cellAt)
        check(horizontal.map(\.column) == Array(0...5), "fast swipes include cells between touch events")
        let vertical = stroke.cells(from: start, to: CGPoint(x: 55, y: 55), spacing: 3, cellAt: cellAt)
        check(vertical.allSatisfy { $0.column == 5 } && vertical.map(\.row) == Array(1...5),
              "a turn follows the latest finger position instead of digging a diagonal back to the start")
        check(stroke.cells(from: start, to: start, spacing: 3, cellAt: cellAt)
            .allSatisfy { !horizontal.contains($0) && !vertical.contains($0) }, "crossing the old path never repeats a cell")
        stroke.stopped = true
        check(stroke.cells(from: start, to: CGPoint(x: 100, y: 100), spacing: 3, cellAt: cellAt).isEmpty,
              "exhausted stroke stays stopped until the next touch")

        var batchState = V6ExperienceSnapshot.formal
        batchState.points = 5
        batchState.dugCells = [a]
        batchState.blockedWaterCells = [b]
        let furnitureCell = V6GardenCell(column: 1, row: 1)
        batchState.objects = [.init(kind: .stool, anchor: furnitureCell)]
        let batchURL = root.appendingPathComponent("continuous.json")
        try JSONEncoder().encode(batchState).write(to: batchURL)
        let batchStore = V6ExperienceStore(saveURL: batchURL)
        let candidates = [V6GardenCell(column: 2, row: 1), .init(column: 3, row: 1), .init(column: 4, row: 1)]
        check(candidates.allSatisfy(V6ExperienceSnapshot.isValid), "continuous dig test cells are inside the garden")
        let dug = try batchStore.digContinuously([a, b, furnitureCell, candidates[0], candidates[0], candidates[1], candidates[2]])
        check(dug == Array(candidates.prefix(2)) && batchStore.current.points == 1,
              "continuous dig skips blocked and duplicate cells, stops at available points, and charges two per new cell")
        check(try batchStore.digContinuously(candidates).isEmpty, "insufficient points do not charge or add cells")
        let restoredBatch = V6ExperienceStore(saveURL: batchURL)
        check(restoredBatch.current.dugCells == Set([a] + dug) && restoredBatch.current.points == 1,
              "the partial stroke is saved consistently with its balance")
        print("PASS: \(checks) Figma keyframe, reduced-motion, duplicate-debit and paving checks")
    }
}
