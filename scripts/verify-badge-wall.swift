import Foundation

@main struct BadgeWallChecks {
    @MainActor static func main() throws {
        var checks = 0
        func check(_ condition: Bool, _ message: String) {
            precondition(condition, message)
            checks += 1
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("plantquest-wall-\(UUID())")
        let suite = "plantquest-wall-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        let formalURL = root.appendingPathComponent("formal.json")
        let competitionURL = root.appendingPathComponent("competition.json")
        let ids = (1...33).map { String(format: "album-%02d", $0) }
        var formal = V6ExperienceSnapshot.formal
        formal.earnedBadgeIDs = Set(ids)
        try JSONEncoder().encode(formal).write(to: formalURL)
        var competition = V6ExperienceSnapshot.competition(now: .now)
        competition.earnedBadgeIDs = Set(ids)
        try JSONEncoder().encode(competition).write(to: competitionURL)
        func makeStore() -> V6ExperienceStore {
            V6ExperienceStore(defaults: defaults, saveURL: formalURL, competitionSaveURL: competitionURL)
        }
        let placements = ids.enumerated().map {
            V6BadgeWallPlacement(badgeID: $0.element,
                                x: 0.12 + Double($0.offset % 6) * 0.15,
                                y: 0.25 + Double($0.offset / 6) * 0.10)
        }
        let store = makeStore()
        store.saveBadgeWall(placements + [placements[0], .init(badgeID: "album-999", x: 0.5, y: 0.5)])
        check(store.displayedBadgeWall == placements, "all 33 earned badges survive, while duplicates and unearned badges are filtered")
        check(makeStore().displayedBadgeWall == placements, "formal wall restores every badge after reopening")
        store.switchMode(to: .competition)
        store.saveBadgeWall(placements)
        check(store.displayedBadgeWall == placements, "competition wall has no six-badge limit")
        let reopened = makeStore()
        reopened.switchMode(to: .competition)
        check(reopened.displayedBadgeWall == placements, "competition wall restores every saved badge")
        var edited = placements
        edited[32] = .init(badgeID: ids[32], x: 0.6, y: 0.7)
        edited.removeFirst()
        reopened.saveBadgeWall(edited)
        check(reopened.displayedBadgeWall == edited, "badges beyond the sixth can still be moved and removed")
        reopened.switchMode(to: .formal)
        check(reopened.displayedBadgeWall == placements, "editing the competition wall preserves the formal wall")
        print("PASS: \(checks) unlimited badge wall, persistence, filtering and mode-isolation checks")
    }
}
