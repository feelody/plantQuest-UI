import Foundation
import CoreGraphics
import Testing
@testable import PlantQuest

@MainActor
struct V6DemoTwoTests {
    @Test func creekPlacementFollowsThePageElevenWaterOutline() {
        #expect(V6DemoTwoGardenPolicy.riverRect == CGRect(x: 0, y: 325, width: 166, height: 345))
        // The tile's edge touches water even though its center is on the bank.
        #expect(V6DemoTwoGardenPolicy.riverCells.contains(.init(column: 3, row: 7)))
        // The new creek reaches below the old y=625 cutoff.
        #expect(V6DemoTwoGardenPolicy.riverCells.contains(.init(column: 11, row: 15)))
        // A tile inside the image rectangle, but outside the channel, stays usable.
        #expect(!V6DemoTwoGardenPolicy.riverCells.contains(.init(column: 4, row: 7)))
        #expect(!V6DemoTwoGardenPolicy.riverCells.contains(.init(column: 6, row: 8)))
        #expect(!V6DemoTwoGardenPolicy.riverCells.contains(.init(column: 4, row: 2)))
        #expect(!V6DemoTwoGardenPolicy.isSuitable(.init(column: 6, row: 8)))
        #expect(V6DemoTwoGardenPolicy.isSuitable(.init(column: 11, row: 8)))
    }

    @Test func initialGardenAndShopFollowTheIndependentDemoTwoSetup() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        let formalPoints = store.formal.points
        let demoOnePoints = store.demo.points
        store.switchMode(to: .demoTwo)
        #expect(store.current.points == 9_999)
        #expect(store.current.level == 5)
        #expect(store.current.totalExperience == 200)
        #expect(store.current.objects.count == 2)
        #expect(store.current.objects.contains { $0.kind == .birdStation })
        let sunflower = try #require(store.current.objects.first { $0.kind == .sunflower })
        #expect(sunflower.occupiedCells.count == 1)
        #expect(store.current.dugCells == sunflower.occupiedCells)
        #expect(store.environmentLetters.count == 1)
        #expect(store.hasUnreadLetters)
        #expect(!V6DemoTwoGardenPolicy.riverCells.isEmpty)
        for kind in V6GardenObjectKind.allCases where kind.shopCost != nil {
            #expect(store.isShopItemUnlocked(kind))
        }
        try store.buy(.bench)
        #expect(store.current.points == 9_999 - V6GardenObjectKind.bench.pointCost)
        store.switchMode(to: .demo)
        #expect(store.current.points == demoOnePoints)
        #expect(store.environmentLetters.isEmpty)
        store.switchMode(to: .formal)
        #expect(store.current.points == formalPoints)
        store.switchMode(to: .demoTwo)
        #expect(store.current.inventory[.bench] == 1)
        let reopened = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(reopened.demoTwo.points == 9_999)
        #expect(reopened.demoTwo.inventory[.bench, default: 0] == 0)
    }

    @Test func environmentAdjustmentIsAtomicAndRewardedOnlyOnce() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.switchMode(to: .demoTwo)
        let event = try #require(store.current.environmentEvent)
        let plant = try #require(store.current.objects.first { $0.id == event.plantID })
        #expect(!V6DemoTwoGardenPolicy.isSuitable(plant.anchor))
        try store.readEnvironmentLetter(event.issueLetterID)
        store.inspectEnvironmentPlant()
        try store.move(plant.id, to: plant.anchor)
        #expect(store.pendingRewards.isEmpty)
        #expect(store.current.points == 9_999)
        let river = try #require(V6DemoTwoGardenPolicy.riverCells.first)
        #expect(!store.canPlace(.sunflower, at: river, moving: plant.id))
        #expect(throws: V6GardenCommandError.self) { try store.move(plant.id, to: river) }
        #expect(store.current.objects.first { $0.id == plant.id }?.anchor == plant.anchor)
        #expect(store.current.points == 9_999)
        let dry = V6GardenCell(column: 11, row: 8)
        #expect(V6DemoTwoGardenPolicy.isSuitable(dry))
        #expect(store.canPlace(.sunflower, at: dry, moving: plant.id))
        try store.move(plant.id, to: dry)
        #expect(store.current.points == 10_019)
        #expect(store.current.totalExperience == 220)
        #expect(store.pendingRewards.count == 1)
        #expect(store.pendingRewards.first?.points == 20)
        #expect(store.pendingRewards.first?.experience == 20)
        #expect(store.pendingRewards.first?.knowledge == V6DemoTwoGardenPolicy.knowledge)
        #expect(store.pendingRewards.first?.environmentEventID == event.id)
        try store.move(plant.id, to: .init(column: 11, row: 9))
        try store.readEnvironmentLetter(event.issueLetterID)
        #expect(store.current.points == 10_019)
        #expect(store.current.totalExperience == 220)
        #expect(store.pendingRewards.count == 1)
        #expect(store.current.environmentEvent?.recoveryStartedAt == nil)
        // The credited reward must still be collectable after switching demos.
        let receiptID = store.pendingRewards.first?.id
        store.switchMode(to: .demo)
        #expect(store.pendingRewards.isEmpty)
        store.switchMode(to: .demoTwo)
        #expect(store.pendingRewards.first?.id == receiptID)
    }

    @Test func recoveryStartsAfterCollectionAndBothLettersRemainReadable() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.switchMode(to: .demoTwo)
        let event = try #require(store.current.environmentEvent)
        try store.readEnvironmentLetter(event.issueLetterID)
        try store.move(event.plantID, to: .init(column: 11, row: 8))
        let wilted = try #require(store.current.objects.first { $0.id == event.plantID })
        let originalGeometry = V6GardenArtworkGeometry.forObject(wilted)
        let start = Date.now
        store.refreshDemoTwoRecovery(now: start.addingTimeInterval(30))
        #expect(store.environmentLetters.count == 1)
        #expect(store.demoTwoRecoveryProgress == 0)
        store.collectReward(now: start)
        store.refreshDemoTwoRecovery(now: start.addingTimeInterval(7.5))
        #expect(store.demoTwoRecoveryProgress == 0.5)
        #expect(store.environmentLetters.count == 1)
        store.refreshDemoTwoRecovery(now: start.addingTimeInterval(15))
        #expect(store.demoTwoRecoveryProgress == 1)
        #expect(store.environmentLetters.map(\.id) == [event.recoveryLetterID, event.issueLetterID])
        #expect(store.current.objects.first { $0.id == event.plantID }?.sceneArtwork == "V6DemoTwoSunflowerHealthy")
        let recovered = try #require(store.current.objects.first { $0.id == event.plantID })
        #expect(recovered.occupiedCells == wilted.occupiedCells)
        #expect(V6GardenArtworkGeometry.forObject(recovered).size == originalGeometry.size)
        #expect(V6GardenArtworkGeometry.forObject(recovered).offset == originalGeometry.offset)
        #expect(store.hasUnreadEnvironmentLetters)
        try store.readEnvironmentLetter(event.recoveryLetterID)
        try store.readEnvironmentLetter(event.issueLetterID)
        store.refreshDemoTwoRecovery(now: start.addingTimeInterval(60))
        #expect(!store.hasUnreadLetters)
        #expect(store.environmentLetters.count == 2)
        #expect(store.pendingRewards.isEmpty)
        #expect(store.current.points == 10_019)
        #expect(store.current.totalExperience == 220)
        store.switchMode(to: .demo)
        store.switchMode(to: .demoTwo)
        #expect(store.environmentLetters.count == 2)
        #expect(!store.hasUnreadLetters)
    }

    @Test func retrievalCannotBypassAdjustmentOrCreateDuplicateRewards() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.switchMode(to: .demoTwo)
        let event = try #require(store.current.environmentEvent)
        let dry = V6GardenCell(column: 11, row: 8)
        try store.retrieve(event.plantID)
        #expect(store.canPlace(.sunflower, at: dry))
        try store.placeFromBag(.sunflower, at: dry)
        #expect(store.current.objects.contains { $0.id == event.plantID })
        #expect(store.current.points == 10_019)
        #expect(store.current.totalExperience == 220)
        #expect(store.pendingRewards.first?.environmentEventID == event.id)
        store.collectReward()
        try store.retrieve(event.plantID)
        #expect(store.demoTwoRecoveryProgress == 0)
        #expect(store.current.environmentEvent?.recoveryStartedAt == nil)
        try store.place(.sunflower, at: dry)
        #expect(store.current.environmentEvent?.recoveryStartedAt != nil)
        #expect(store.pendingRewards.isEmpty)
        #expect(store.current.points == 10_019)
        #expect(store.current.totalExperience == 220)
    }

    private func makeStore() -> (V6ExperienceStore, UserDefaults, String, URL) {
        let suite = "PlantQuestDemoTwoTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(suite).json")
        return (V6ExperienceStore(defaults: defaults, saveURL: url), defaults, suite, url)
    }
}
