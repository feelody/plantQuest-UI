import Foundation

struct CheckFailure: Error { let message: String }
@main struct OnboardingChecks {
    @MainActor static func main() throws {
        var count = 0
        func check(_ value: Bool, _ message: String) throws {
            guard value else { throw CheckFailure(message: message) }; count += 1
        }
        let root = URL(fileURLWithPath: "/private/tmp/plantquest-onboarding-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "PlantQuestOnboarding.\(UUID())", defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let formal = root.appendingPathComponent("formal.json"), competition = root.appendingPathComponent("Competition/state.json")
        let now = Date(timeIntervalSince1970: 1792627200)
        func makeStore(_ url: URL? = nil) -> V6ExperienceStore {
            V6ExperienceStore(defaults: defaults, saveURL: formal, competitionSaveURL: url ?? competition, now: { now })
        }
        let store = makeStore()
        store.switchMode(to: .competition)
        try check(store.firstGardenGuideStep == .explore, "competition must offer initial teaching")
        try check(store.needsOpeningCity, "competition does not silently choose Hangzhou")
        try check(store.setProfile(name: "评委", city: "上海市") && !store.needsOpeningCity, "explicit city choice saves")
        try check(store.current.objects.isEmpty, "competition starts with the same empty formal garden")
        try check(store.finishGinkgoExample(), "teaching example saved")
        try check(store.current.archives.first?.isExample == true && store.current.archives.first?.isBoundToRealPlant == false,
                  "teaching is not fabricated real recognition")
        try check(store.ownedTwinArchives.isEmpty && store.ownedTwinGardenKinds.isEmpty,
                  "teaching rewards a seed without acquiring a real plant twin")
        try check(store.firstGardenGuideStep == .dig, "example advances to digging")
        for row in 7...9 { for column in 7...9 { try store.dig(.init(column: column, row: row)) } }
        try check(store.firstGardenGuideStep == .plant, "prepared 3x3 plot advances teaching")
        let seedID = UUID()
        try store.placeFromBag(.ginkgo, at: .init(column: 7, row: 7), id: seedID)
        try check(store.firstGardenGuideStep == .water && store.current.objects.contains { $0.id == seedID },
                  "newly planted tutorial ginkgo is tracked")
        let reloaded = makeStore(); reloaded.switchMode(to: .competition)
        try check(!reloaded.needsOpeningCity && reloaded.current.city == "上海市" && reloaded.firstGardenGuideStep == .water,
                  "city and partial teaching survive relaunch")
        _ = try store.care(for: seedID, fertilize: true)
        try check(store.firstGardenGuideStep == .water, "fertilizer cannot replace tutorial watering")
        _ = try store.care(for: seedID, fertilize: false, now: now.addingTimeInterval(601))
        try check(store.firstGardenGuideStep == .decorate, "watering leads directly to the backpack lesson")
        let archiveID = store.current.archives.first { $0.species == "ginkgo" }!.id
        try check(!store.canRevisitArchive(archiveID), "the teaching gift is still not a real revisit target")
        store.prepareFirstGardenGuide(); store.prepareFirstGardenGuide()
        try check(store.current.inventory[.stool] == 1, "preparing the backpack lesson gifts exactly one stool")
        let decorated = makeStore(); decorated.switchMode(to: .competition)
        decorated.prepareFirstGardenGuide()
        try check(decorated.firstGardenGuideStep == .decorate && decorated.current.inventory[.stool] == 1,
                  "the pending backpack lesson survives relaunch without another stool")
        let stoolID = UUID()
        let stoolCell = V6GardenCell(column: 2, row: 0)
        try store.placeFromBag(.stool, at: stoolCell, id: stoolID)
        try check(store.current.didPlaceFirstGardenFurniture == true && store.current.didCompleteFirstGardenGuide != true,
                  "placing the gifted stool proceeds to moving it")
        try check(store.firstGardenGuideStep == .moveFurniture, "movement lesson follows placement")
        try store.move(stoolID, to: stoolCell)
        try check(store.firstGardenGuideStep == .moveFurniture, "tapping the same cell cannot complete the movement lesson")
        let beforeMove = makeStore(); beforeMove.switchMode(to: .competition)
        try check(beforeMove.firstGardenGuideStep == .moveFurniture, "movement lesson survives relaunch")
        try store.move(stoolID, to: .init(column: 0, row: 0))
        try check(store.current.didMoveFirstGardenFurniture == true && store.current.didCompleteFirstGardenGuide == true,
                  "moving the stool completes the garden arrangement lesson")
        try check(store.firstGardenGuideStep == nil, "movement is the last initial guide")
        try check(store.needsGardenWrapUp, "moving the stool must lead to an explicit wrap-up")
        let pendingSummary = makeStore(); pendingSummary.switchMode(to: .competition)
        try check(pendingSummary.needsGardenWrapUp, "unfinished wrap-up survives relaunch")
        let beforeSummary = store.current.points
        try check(store.acknowledgeGardenWrapUp() && !store.needsGardenWrapUp, "acknowledging the wrap-up enables the next activity")
        try check(store.acknowledgeGardenWrapUp() && store.current.points == beforeSummary, "wrap-up cannot credit duplicate rewards")
        let completed = makeStore(); completed.switchMode(to: .competition)
        try check(completed.firstGardenGuideStep == nil && !completed.needsOpeningCity && !completed.needsGardenWrapUp, "completed teaching and summary do not repeat")
        store.switchMode(to: .formal)
        try check(store.firstGardenGuideStep == .explore && store.current.city.isEmpty, "formal guide/city stay separate")
        for mode in [V6ExperienceMode.demo, .demoTwo] {
            store.switchMode(to: mode)
            try check(store.firstGardenGuideStep == nil, "legacy demo guide unchanged")
        }
        store.switchMode(to: .competition)
        try store.resetCompetitionProgress()
        try check(store.needsOpeningCity && store.firstGardenGuideStep == .explore, "reset restores complete initial guide")

        var legacy = V6ExperienceSnapshot.competition(now: now)
        legacy.competitionGuideVersion = nil; legacy.competitionDidChooseCity = nil
        legacy.didCompleteFirstGardenGuide = true; legacy.city = "杭州市"
        legacy.competitionTimeOffset = 86400; legacy.inventory[.bench] = 3
        let legacyURL = root.appendingPathComponent("legacy.json")
        try JSONEncoder().encode(legacy).write(to: legacyURL)
        let migrated = makeStore(legacyURL); migrated.switchMode(to: .competition)
        try check(!migrated.needsOpeningCity && migrated.firstGardenGuideStep == .explore, "old city is preserved while pre-skipped teaching is restored")
        try check(migrated.current.inventory[.bench] == 3 && migrated.current.competitionTimeOffset == 86400
                  && migrated.current.objects.map(\.id) == legacy.objects.map(\.id), "migration preserves old progress")
        try check(migrated.setProfile(name: "评委", city: "杭州市") && !migrated.needsOpeningCity, "old city can be explicitly confirmed")

        var unfinished = V6ExperienceSnapshot.competition(now: now)
        unfinished.didCompleteGinkgoExample = true
        unfinished.didCompleteFirstGardenGuide = false
        unfinished.didReceiveFirstGardenFurniture = nil
        unfinished.didPlaceFirstGardenFurniture = nil
        unfinished.competitionGuideWatered = true
        unfinished.earnedBadgeIDs = ["album-09"]
        unfinished.archives = [.init(species: "ginkgo", nickname: "旧示例", isExample: true, isBoundToRealPlant: false, photos: [])]
        let unfinishedURL = root.appendingPathComponent("unfinished.json")
        try JSONEncoder().encode(unfinished).write(to: unfinishedURL)
        let resumed = makeStore(unfinishedURL); resumed.switchMode(to: .competition)
        resumed.prepareFirstGardenGuide(); resumed.prepareFirstGardenGuide()
        try check(resumed.current.inventory[.stool] == 1 && resumed.firstGardenGuideStep == .decorate,
                  "older tutorials waiting for revisit proceed to the backpack and get one stool")
        let resumedAgain = makeStore(unfinishedURL); resumedAgain.switchMode(to: .competition)
        resumedAgain.prepareFirstGardenGuide()
        try check(resumedAgain.current.inventory[.stool] == 1, "old tutorial gift receipt survives relaunch")
        unfinished.didCompleteFirstGardenGuide = true
        try JSONEncoder().encode(unfinished).write(to: unfinishedURL)
        let oldCompleted = makeStore(unfinishedURL); oldCompleted.switchMode(to: .competition)
        oldCompleted.prepareFirstGardenGuide()
        try check(oldCompleted.firstGardenGuideStep == nil && oldCompleted.current.inventory[.stool, default: 0] == 0,
                  "completed old tutorials are not restarted")

        unfinished.didCompleteFirstGardenGuide = false
        unfinished.didReceiveFirstGardenFurniture = true
        unfinished.didPlaceFirstGardenFurniture = true
        unfinished.didMoveFirstGardenFurniture = true
        try JSONEncoder().encode(unfinished).write(to: unfinishedURL)
        let moved = makeStore(unfinishedURL); moved.switchMode(to: .competition)
        moved.prepareFirstGardenGuide()
        try check(moved.firstGardenGuideStep == nil && moved.needsGardenWrapUp,
                  "an older garden that already moved its stool resumes at the wrap-up")

        unfinished.didCompleteFirstGardenGuide = true
        unfinished.didCompleteBirdShopGuide = true
        try JSONEncoder().encode(unfinished).write(to: unfinishedURL)
        let shoppedBeforeMoving = makeStore(unfinishedURL); shoppedBeforeMoving.switchMode(to: .competition)
        try check(shoppedBeforeMoving.needsGardenWrapUp,
                  "an earlier shop purchase must not skip the free-exploration finale after moving the stool")
        try check(shoppedBeforeMoving.acknowledgeGardenWrapUp(), "the exploration finale can be acknowledged after shopping")
        let explored = makeStore(unfinishedURL); explored.switchMode(to: .competition)
        try check(!explored.needsGardenWrapUp, "acknowledged exploration finale stays complete after relaunch")

        let blocked = root.appendingPathComponent("blocked.json")
        let failure = makeStore(blocked); failure.switchMode(to: .competition)
        try FileManager.default.removeItem(at: blocked)
        try FileManager.default.createDirectory(at: blocked, withIntermediateDirectories: false)
        try check(!failure.setProfile(name: "评委", city: "北京市") && failure.needsOpeningCity,
                  "failed city save cannot advance opening guide")
        var laterCare = V6ExperienceSnapshot.formal
        laterCare.objects = [.init(kind: .ginkgo, anchor: .init(column: 7, row: 7))]
        laterCare.presentedCareRewards = ["water", "fertilize"]
        let laterURL = root.appendingPathComponent("later-care.json")
        try JSONEncoder().encode(laterCare).write(to: laterURL)
        let laterStore = V6ExperienceStore(defaults: defaults, saveURL: laterURL, now: { now })
        try check(!laterStore.shouldPresentCareReward(fertilize: false), "routine care has already shown its introduction")
        _ = try laterStore.care(for: laterCare.objects[0].id, fertilize: false, now: now)
        try check(laterStore.pendingRewards.count == 1, "new badge uses one combined reward receipt even after routine care introduction")
        let combined = laterStore.pendingRewards[0]
        try check(combined.badgeIDs.contains("album-09") && combined.points > 0 && combined.experience > 0,
                  "badge, points and experience share the same receipt")
        try check(laterStore.collectReward() && laterStore.pendingRewards.isEmpty, "one collection dismisses all combined rewards")
        print("PASS: \(count) onboarding checks; actual store and persistence")
    }
}
