import Foundation

struct ShopCheckFailure: Error { let message: String }
@main struct BirdShopChecks {
    @MainActor static func main() throws {
        var count = 0
        func check(_ value: Bool, _ message: String) throws {
            guard value else { throw ShopCheckFailure(message: message) }; count += 1
        }
        let root = URL(fileURLWithPath: "/private/tmp/plantquest-shop-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "PlantQuestShop.\(UUID())", defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        func makeStore(level: Int) throws -> V6ExperienceStore {
            var snapshot = V6ExperienceSnapshot.formal
            snapshot.level = level; snapshot.experience = V6ProgressionPolicy.minimumExperience(for: level)
            snapshot.points = 500; snapshot.didCompleteFirstGardenGuide = true
            let url = root.appendingPathComponent("level-\(level)-\(UUID()).json")
            try JSONEncoder().encode(snapshot).write(to: url)
            return V6ExperienceStore(defaults: defaults, saveURL: url,
                competitionSaveURL: root.appendingPathComponent("competition.json"))
        }
        for level in 1...2 {
            let store = try makeStore(level: level)
            try check(!store.isBirdShopUnlocked && !store.needsBirdShopGuide && store.unseenFurnitureUnlocks.isEmpty,
                      "no shop or furniture announcements before level three")
            for kind in [V6GardenObjectKind.stool, .bench, .flowerbox, .lamp] {
                try check(!store.isShopItemUnlocked(kind), "early furniture must stay locked")
                do { try store.buy(kind); throw ShopCheckFailure(message: "early purchase accepted") }
                catch V6GardenCommandError.seedLocked { }
                try check(store.current.points == 500 && store.current.inventory.isEmpty,
                          "rejected purchase cannot change balance or inventory")
            }
        }
        let store = try makeStore(level: 3)
        let low = try makeStore(level: 2)
        try check(!low.availableFurnitureExperiences.contains(.observationDesk), "locked desk must not have an actionable offer")
        var giftState = low.current
        giftState.inventory[.stool] = 1
        try check(V6FurnitureExperiencePolicy.canOffer(.stool, in: giftState, mode: .formal),
                  "teaching gift can be placed before shop unlock")
        try check(!V6FurnitureExperiencePolicy.canOffer(.birdStation, in: giftState, mode: .formal),
                  "never sell or promise an unearned bird station")
        let time = Date(timeIntervalSince1970: 1793750400)
        try check(!V6GardenResponsePolicy.wasJustCaredFor(nil, now: time), "untouched plants have no care animation")
        try check(V6GardenResponsePolicy.wasJustCaredFor(time.addingTimeInterval(-599), now: time), "recent care gets a quiet visual response")
        try check(!V6GardenResponsePolicy.wasJustCaredFor(time.addingTimeInterval(-600), now: time), "care response expires")
        try check(!V6GardenResponsePolicy.wasJustCaredFor(time.addingTimeInterval(1), now: time), "future care cannot activate a response")
        let first = Set([V6GardenObjectKind.stool, .bench, .flowerbox, .lamp])
        try check(store.isBirdShopUnlocked && store.needsBirdShopGuide, "level three opens first guide")
        try check(Set(store.unseenFurnitureUnlocks) == first, "only actually exchangeable furniture is revealed")
        let points = store.current.points
        try check(store.acknowledgeFurnitureUnlocks(Array(first)), "unlock acknowledgement saves")
        try check(store.unseenFurnitureUnlocks.isEmpty && store.current.inventory.isEmpty && store.current.points == points,
                  "reveal never awards inventory or charges points")
        try check(store.acknowledgeFurnitureUnlocks([.birdBath]), "future furniture acknowledgement is harmless")
        try check(!(store.current.acknowledgedFurnitureUnlocks ?? []).contains(.birdBath), "future unlocks cannot be skipped")
        try check(store.needsBirdShopGuide, "reading the reveal does not finish purchase guidance")
        try store.buy(.stool)
        try check(!store.needsBirdShopGuide && store.current.inventory[.stool] == 1 && store.current.points == points - 45,
                  "actual furniture purchase finishes the guide and charges exactly once")
        let levelSix = try makeStore(level: 6)
        try check(Set(levelSix.unseenFurnitureUnlocks) == first.union([.observationDesk]), "later tier adds only new products")
        // Persisted acknowledgements decode on an old-style formal snapshot too.
        var saved = store.current
        let savedURL = root.appendingPathComponent("saved.json")
        try JSONEncoder().encode(saved).write(to: savedURL)
        let reloaded = V6ExperienceStore(defaults: defaults, saveURL: savedURL)
        try check(reloaded.unseenFurnitureUnlocks.isEmpty && !reloaded.needsBirdShopGuide,
                  "guide and reveal do not repeat after reload")
        saved.level = 6; saved.experience = V6ProgressionPolicy.minimumExperience(for: 6)
        try JSONEncoder().encode(saved).write(to: savedURL)
        let upgraded = V6ExperienceStore(defaults: defaults, saveURL: savedURL)
        try check(upgraded.unseenFurnitureUnlocks == [.observationDesk], "level-up reveals only unacknowledged furniture")
        try check(upgraded.availableFurnitureExperiences.contains(.observationDesk), "desk unlock has a retained entry")
        try check(upgraded.acknowledgeFurnitureUnlocks([.observationDesk]), "desk preview can be deferred")
        try check(upgraded.availableFurnitureExperiences.contains(.observationDesk), "deferring does not hide its use or buy it")
        try check(upgraded.current.inventory[.observationDesk, default: 0] == 0, "viewing a purpose never forces a purchase")
        var photoState = upgraded.current
        let olderCamera = V6ObservationPhoto(origin: .camera, imagePath: "Photos/older.jpg", capturedAt: time)
        let newerCamera = V6ObservationPhoto(origin: .camera, imagePath: "Photos/newer.jpg", capturedAt: time.addingTimeInterval(10))
        let library = V6ObservationPhoto(origin: .library, imagePath: "Photos/import.jpg", capturedAt: time.addingTimeInterval(20))
        let example = V6ObservationPhoto(origin: .example, imagePath: "V6GinkgoExampleWhole", capturedAt: time.addingTimeInterval(30))
        let real = V6PlantArchive(species: "ginkgo", nickname: "实拍银杏", isExample: false, isBoundToRealPlant: true, photos: [olderCamera, newerCamera, library])
        photoState.archives = [real, .init(species: "ginkgo", nickname: "示例", isExample: true, isBoundToRealPlant: false, photos: [example])]
        try JSONEncoder().encode(photoState).write(to: savedURL)
        let deskStore = V6ExperienceStore(defaults: defaults, saveURL: savedURL)
        try check(deskStore.latestRealGardenObservation?.archiveID == real.id && deskStore.latestRealGardenObservation?.photo.id == newerCamera.id,
                  "desk shows latest real camera encounter, never sample or later import")
        photoState.archives = [
            .init(species: "maple", nickname: "实拍枫树", isExample: false, isBoundToRealPlant: true, photos: [newerCamera]),
            .init(species: "ginkgo", nickname: "示例", isExample: true, isBoundToRealPlant: false, photos: [example])
        ]
        try JSONEncoder().encode(photoState).write(to: savedURL)
        let seedStore = V6ExperienceStore(defaults: defaults, saveURL: savedURL)
        try check(seedStore.isShopItemUnlocked(.maple), "an existing real maple archive unlocks the seed")
        try check(!seedStore.isShopItemUnlocked(.ginkgo) && !seedStore.isShopItemUnlocked(.cherry),
                  "teaching examples and undiscovered species do not unlock seeds")
        let discoveredPages = V6BirdShopCategory.seeds.pages(for: seedStore.mode, catalog: seedStore.content,
                                                            seedIsUnlocked: seedStore.isShopItemUnlocked)
        try check(discoveredPages.map { $0.map(\.kind) } == [[.maple]], "the discovered seed is on the first page")
        let allPages = V6BirdShopCategory.seeds.pages(for: seedStore.mode, catalog: seedStore.content)
        try check(allPages.map(\.count) == [4, 4] && Set(allPages.flatMap { $0.map(\.kind) }) ==
                  [.ginkgo, .cherry, .maple, .hydrangea, .sunflower, .dandelion, .rose, .camphor],
                  "all eight plantable species fit in two pages")
        let seedPoints = seedStore.current.points
        try seedStore.buy(.maple)
        try check(seedStore.current.inventory[.maple] == 1 && seedStore.current.points == seedPoints - 40,
                  "a discovered maple seed can be exchanged at the catalog price")
        for level in [3, 4] {
            let legacy = try makeStore(level: level)
            legacy.prepareBirdShopUnlock(); legacy.prepareBirdShopUnlock()
            try check(legacy.isBirdShopUnlocked && legacy.current.inventory[.birdStation] == 1,
                      "existing Lv.3–4 gardens receive their station once")
            let backup = root.appendingPathComponent("legacy-unlock-\(level).json")
            try JSONEncoder().encode(legacy.current).write(to: backup)
            let reopened = V6ExperienceStore(defaults: defaults, saveURL: backup)
            reopened.prepareBirdShopUnlock()
            try check(reopened.current.inventory[.birdStation] == 1 &&
                      reopened.current.experienceEvents?.contains(V6ProgressionPolicy.birdShopUnlockEvent) == true,
                      "unlock claim survives relaunch and cannot duplicate the gift")
            try check(reopened.acknowledgeBirdUnlock(), "unlock introduction can be acknowledged")
            reopened.prepareBirdShopUnlock()
            try check(reopened.current.inventory[.birdStation] == 1, "acknowledgement never grants another station")
        }
        var previousGift = store.current
        previousGift.inventory[.birdStation] = 1
        previousGift.experienceEvents?.remove(V6ProgressionPolicy.birdShopUnlockEvent)
        let previousGiftURL = root.appendingPathComponent("previous-station.json")
        try JSONEncoder().encode(previousGift).write(to: previousGiftURL)
        let retainedGift = V6ExperienceStore(defaults: defaults, saveURL: previousGiftURL)
        retainedGift.prepareBirdShopUnlock()
        try check(retainedGift.current.inventory[.birdStation] == 1, "old gifts are retained without a second station")
        var almostUnlocked = V6ExperienceSnapshot.formal
        almostUnlocked.level = 2; almostUnlocked.experience = 59; almostUnlocked.points = 100
        almostUnlocked.didCompleteFirstGardenGuide = true
        let nearURL = root.appendingPathComponent("near-lv3.json")
        try JSONEncoder().encode(almostUnlocked).write(to: nearURL)
        let crossesThree = V6ExperienceStore(defaults: defaults, saveURL: nearURL)
        try check(crossesThree.confirmRealGinkgo(.init(origin: .camera, imagePath: "Photos/fixture.jpg")), "real discovery gains experience")
        try check(crossesThree.current.level >= 3 && crossesThree.current.inventory[.birdStation] == 1,
                  "crossing Lv.3 grants the bird station immediately")
        crossesThree.prepareBirdShopUnlock()
        try check(crossesThree.current.inventory[.birdStation] == 1, "post-level-up backfill is idempotent")
        let lockedCompetition = try makeStore(level: 2)
        var completedTeaching = V6ExperienceSnapshot.competition(now: .now)
        completedTeaching.level = 2; completedTeaching.experience = V6ProgressionPolicy.minimumExperience(for: 2)
        completedTeaching.didCompleteFirstGardenGuide = true
        try JSONEncoder().encode(completedTeaching).write(to: root.appendingPathComponent("competition.json"))
        lockedCompetition.switchMode(to: .competition)
        lockedCompetition.prepareBirdShopUnlock()
        try check(!lockedCompetition.isBirdShopUnlocked && lockedCompetition.current.inventory[.birdStation, default: 0] == 0,
                  "competition also waits for Lv.3 after teaching")
        store.switchMode(to: .competition)
        try check(!store.isBirdShopUnlocked && !store.needsBirdShopGuide, "competition retains the formal level gate")
        var competition = V6ExperienceSnapshot.competition(now: .now)
        competition.level = 3; competition.experience = V6ProgressionPolicy.minimumExperience(for: 3)
        competition.points = 500
        try JSONEncoder().encode(competition).write(to: root.appendingPathComponent("competition.json"))
        let competitionStore = try makeStore(level: 3)
        competitionStore.switchMode(to: .competition)
        try check(competitionStore.isBirdShopUnlocked && competitionStore.needsBirdShopGuide, "competition shop teaching starts at level three")
        try competitionStore.buy(.bench)
        try check(!competitionStore.needsBirdShopGuide && (competitionStore.pointsDescription == "∞" ? competitionStore.current.points == 500 : competitionStore.current.points < 500), "competition exchange respects its balance policy and completes teaching")
        try competitionStore.resetCompetitionProgress()
        try check(!competitionStore.isBirdShopUnlocked && !competitionStore.needsBirdShopGuide && competitionStore.unseenFurnitureUnlocks.isEmpty,
                  "reset returns shop and furniture to the formal initial locks")
        store.switchMode(to: .demo)
        try check(!store.needsBirdShopGuide && store.unseenFurnitureUnlocks.isEmpty, "demo remains uninterrupted")
        print("PASS: \(count) bird shop checks; actual store and persistence")
    }
}
