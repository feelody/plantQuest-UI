import Foundation

struct VerificationFailure: Error { let message: String }

@main struct CompetitionChecks {
    @MainActor static func main() async throws {
        var checks = 0
        func check(_ condition: Bool, _ message: String) throws {
            guard condition else { throw VerificationFailure(message: message) }
            checks += 1
        }
        func rejects(_ message: String, _ action: () throws -> Void) throws {
            do { try action() } catch { checks += 1; return }
            throw VerificationFailure(message: message)
        }
        let root = URL(fileURLWithPath: "/private/tmp/plantquest-competition-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "PlantQuestCompetition.\(UUID())", defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let start = Date(timeIntervalSince1970: 1792627200)
        let formalURL = root.appendingPathComponent("formal.json")
        let competitionURL = root.appendingPathComponent("Competition/state.json")
        func makeStore() -> V6ExperienceStore {
            V6ExperienceStore(defaults: defaults, saveURL: formalURL, competitionSaveURL: competitionURL, now: { start })
        }
        let store = makeStore()
        store.completeLocalSignIn(name: "formal-account")
        try check(store.finishGinkgoExample(), "formal progress exists before competition")
        let formalBytes = try Data(contentsOf: formalURL)
        let formalPhotos = store.photoFiles.photos
        let originalDemo = store.demo, originalDemoTwo = store.demoTwo
        var cloudWrites = 0
        store.onCloudWrite = { cloudWrites += 1 }
        store.onCloudProfileChange = { _, _ in cloudWrites += 1 }
        store.switchMode(to: .competition)
        let reference = V6ExperienceStore(saveURL: root.appendingPathComponent("reference.json"), now: { start })
        try check(store.isCompetition && !store.isDemo, "persistent competition is distinct from scripted demos")
        try check(store.current.objects.isEmpty && store.current.archives.isEmpty && store.current.inventory.isEmpty,
                  "competition starts with the formal empty garden")
        try check(store.pointsDescription == "∞" && reference.pointsDescription == "0"
                  && store.current.points == reference.current.points,
                  "competition shows unlimited spending while retaining the formal initial balance")
        try check(store.firstGardenGuideStep == reference.firstGardenGuideStep && store.needsOpeningCity,
                  "competition uses the formal onboarding")
        try check(store.collectedPlantKinds.isEmpty && !store.isBirdShopUnlocked, "no pre-unlocked catalogue or shop")
        try check(store.photoFiles.photos != formalPhotos && store.pendingRewards.isEmpty, "photos and rewards are isolated")
        for category in V6BirdShopCategory.allCases {
            try check(category.pages(for: .competition).flatMap { $0 }.map(\.kind)
                      == category.pages(for: .formal).flatMap { $0 }.map(\.kind), "shop catalogue matches formal")
        }
        let freePlot = V6GardenCell(column: 6, row: 7)
        try rejects("formal digging requires points") { try reference.dig(freePlot) }
        try store.dig(freePlot)
        try check(store.current.points == 0 && store.current.dugCells.contains(freePlot),
                  "competition allows digging with an empty balance")
        try rejects("locked furniture cannot be exchanged") { try store.buy(.bench) }
        func beginGarden(_ target: V6ExperienceStore) throws -> UUID {
            try check(target.setProfile(name: "评委", city: "上海市"), "city persists")
            try check(target.finishGinkgoExample(), "teaching grants its normal seed and reward")
            let beforeDig = target.current.points
            for row in 7...9 { for column in 7...9 { try target.dig(.init(column: column, row: row)) } }
            let diggingCost = target.isCompetition ? 0 : 18
            try check(target.current.points == beforeDig - diggingCost, "nine plots use the mode-specific cost")
            let id = UUID()
            try target.placeFromBag(.ginkgo, at: .init(column: 7, row: 7), id: id)
            _ = try target.care(for: id, fertilize: false)
            return id
        }
        let plantID = try beginGarden(store)
        let referenceID = try beginGarden(reference)
        try check(store.current.points - reference.current.points == 18
                  && store.current.totalExperience == reference.current.totalExperience,
                  "both modes earn the same rewards and only formal digging spends points")
        try check(store.current.inventory == reference.current.inventory && store.current.earnedBadgeIDs == reference.current.earnedBadgeIDs,
                  "same actions grant the same inventory and badges")
        try check(store.firstGardenGuideStep == .decorate && store.firstGardenGuideStep == reference.firstGardenGuideStep,
                  "both modes advance from watering to furniture")
        for kind in [V6GardenObjectKind.ginkgo, .sunflower] {
            try check(store.isShopItemUnlocked(kind) == reference.isShopItemUnlocked(kind)
                      && store.shopPrice(for: kind) == reference.shopPrice(for: kind), "seed gates and prices match formal")
        }
        try check(store.isBirdShopUnlocked == reference.isBirdShopUnlocked,
                  "both modes retain the shop-opening threshold")
        let event = store.nextCompetitionEvent!
        try check(event.date.timeIntervalSince(store.gardenNow) == 600, "next event chooses the real care cooldown")
        try store.advanceToNextCompetitionEvent()
        _ = try store.care(for: plantID, fertilize: true)
        _ = try reference.care(for: referenceID, fertilize: true, now: store.gardenNow)
        try store.advanceCompetitionTime(by: 3600)
        try reference.refreshGrowth(now: store.gardenNow)
        try check(store.current.objects.first { $0.id == plantID }!.growth
                  == reference.current.objects.first { $0.id == referenceID }!.growth,
                  "fast-forward applies formal growth at the advanced time")
        let beforeInvalidClock = try Data(contentsOf: competitionURL)
        for interval in [0.0, -1, Double.infinity, Double.nan] {
            try rejects("invalid clock must fail") { try store.advanceCompetitionTime(by: interval) }
        }
        try check(try Data(contentsOf: competitionURL) == beforeInvalidClock, "invalid clock is atomic")
        let capturedAt = start.addingTimeInterval(123)
        let draft = try store.photoFiles.writeDraft(Data([1, 2, 3]), sessionID: UUID())
        let photo = V6ObservationPhoto(origin: .camera, imagePath: draft, capturedAt: capturedAt)
        let (_, savedPhotos) = try await store.withStoredPhotos([photo]) { try store.savePendingPhotos($0) }
        let savedPhotoURL = store.photoURL(savedPhotos[0])!
        store.activeCareAnimationIDs.insert(UUID())
        store.renameGarden("评委的比赛小院")
        let reopened = makeStore(); reopened.switchMode(to: .competition)
        try check(reopened.current.displayedGardenName == "评委的比赛小院"
                  && reopened.current.competitionTimeOffset == store.current.competitionTimeOffset, "name and clock survive relaunch")
        try check(reopened.current.inventory == store.current.inventory
                  && reopened.pendingRewards.map(\.id) == store.pendingRewards.map(\.id), "inventory and reward outbox survive relaunch")
        try check(reopened.activeCareAnimationIDs.isEmpty && !reopened.pendingRewards.isEmpty,
                  "animation presentation is transient while uncollected rewards persist")
        try check(reopened.current.pendingPhotos[0].capturedAt == capturedAt
                  && reopened.photoURL(reopened.current.pendingPhotos[0]) == savedPhotoURL, "photo path and real date survive relaunch")
        try check(cloudWrites == 0 && store.current.cloudPendingWrites?.isEmpty != false,
                  "competition actions never queue cloud mutations or profiles")
        try check(try Data(contentsOf: formalURL) == formalBytes, "formal save remains untouched")
        try check(store.demo.objects == originalDemo.objects && store.demoTwo.objects == originalDemoTwo.objects, "scripted demos remain untouched")

        // Compare unattended plants through the same real-time growth path.
        var plant = V6GardenObject(kind: .ginkgo, anchor: .init(column: 7, row: 7), growth: 0)
        plant.plantedAt = start; plant.growthUpdatedAt = start; plant.preciseGrowth = 0
        var paused = V6ExperienceSnapshot.competition(now: start)
        paused.objects = [plant]; paused.dugCells = plant.occupiedCells
        let pausedURL = root.appendingPathComponent("paused-competition.json")
        try JSONEncoder().encode(paused).write(to: pausedURL)
        let accelerated = V6ExperienceStore(saveURL: root.appendingPathComponent("unused.json"), competitionSaveURL: pausedURL, now: { start })
        accelerated.switchMode(to: .competition)
        var formalPlant = V6ExperienceSnapshot.formal
        formalPlant.objects = [plant]; formalPlant.dugCells = plant.occupiedCells
        let formalPlantURL = root.appendingPathComponent("paused-formal.json")
        try JSONEncoder().encode(formalPlant).write(to: formalPlantURL)
        let realTime = V6ExperienceStore(saveURL: formalPlantURL, now: { start })
        try accelerated.advanceCompetitionTime(by: 72 * 3600)
        try realTime.refreshGrowth(now: accelerated.gardenNow)
        try check(accelerated.current.objects[0].growth == realTime.current.objects[0].growth
                  && accelerated.careState(for: accelerated.current.objects[0]) == .paused, "fast-forward retains the formal unattended-growth pause")
        try check(accelerated.nextCompetitionEvent == nil, "paused plants do not advertise an impossible growth event")

        let oldIdentity = store.gardenIdentity
        try store.resetCompetitionProgress()
        try check(store.current.objects.isEmpty && store.collectedPlantKinds.isEmpty && store.current.inventory.isEmpty,
                  "reset restores formal initial contents")
        try check(store.current.competitionTimeOffset == 0 && store.gardenIdentity != oldIdentity
                  && store.pendingRewards.isEmpty && store.activeCareAnimationIDs.isEmpty,
                  "reset clears clock, animation presentation and rewards and creates a new garden identity")
        try check(!FileManager.default.fileExists(atPath: savedPhotoURL.path), "reset removes only competition photos")
        try check(store.signedInAccount == "formal-account" && (try Data(contentsOf: formalURL)) == formalBytes,
                  "reset preserves the formal account and save")
        try FileManager.default.removeItem(at: competitionURL)
        try FileManager.default.createDirectory(at: competitionURL, withIntermediateDirectories: true)
        let beforeFailure = store.current
        try rejects("failed clock write must fail") { try store.advanceCompetitionTime(by: 3600) }
        try rejects("failed reset must fail") { try store.resetCompetitionProgress() }
        try check(store.current.competitionTimeOffset == beforeFailure.competitionTimeOffset
                  && store.current.competitionPhotosID == beforeFailure.competitionPhotosID, "failed writes preserve in-memory state")
        try FileManager.default.removeItem(at: competitionURL)
        let broken = Data("broken competition save".utf8)
        try broken.write(to: competitionURL)
        let damaged = makeStore(); damaged.switchMode(to: .competition)
        try rejects("broken save prevents a skip") { try damaged.advanceCompetitionTime(by: 3600) }
        try check(try Data(contentsOf: competitionURL) == broken, "broken saves are never silently overwritten")
        try damaged.resetCompetitionProgress()
        try check(damaged.finishGinkgoExample(), "explicit reset recovers competition")
        damaged.switchMode(to: .formal)
        try check(damaged.current.points == 80 && damaged.current.archives.count == 1, "formal garden remains usable")
        try rejects("formal mode cannot fast forward") { try damaged.advanceCompetitionTime(by: 3600) }
        print("PASS: \(checks) competition/formal parity, persistence, clock and isolation checks; no simulator/device")
    }
}
