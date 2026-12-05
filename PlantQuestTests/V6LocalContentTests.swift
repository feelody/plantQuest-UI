import Foundation
import Testing
@testable import PlantQuest

@MainActor
struct V6LocalContentTests {
    @Test func legacyMigrationPreservesClaimsUnknownInventoryAndOriginalBackup() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("formal.json")
        var legacy = V6ExperienceSnapshot.formal
        legacy.points = 777; legacy.experience = 321; legacy.level = 6
        let unknown = try #require(V6GardenObjectKind(rawValue: "retired-species"))
        legacy.inventory[unknown] = 2
        let photo = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/legacy.jpg")
        legacy.archives = [.init(species:"ginkgo", nickname:"校门银杏", isExample:false,
                                isBoundToRealPlant:true, photos:[photo])]
        legacy.readLetterIDs = [photo.id]
        legacy.modelObservations = [photo.id: "叶子变黄了"]
        legacy.experienceEvents = ["letter-observation:\(photo.id)"]
        let original = try JSONEncoder().encode(legacy)
        try original.write(to: url, options:.atomic)
        let store = V6ExperienceStore(saveURL:url)
        #expect(store.current.points == 777)
        #expect(store.current.experience == 321)
        #expect(store.current.inventory[unknown] == 2)
        #expect(store.current.taskInstances?.first?.issueLetterID == photo.id)
        #expect(store.current.taskInstances?.first?.virtualFinding == "叶子变黄了")
        #expect(store.pendingRewards.isEmpty)
        #expect(try Data(contentsOf: url.appendingPathExtension("pre-content-backup")) == original)
        try store.saveTwinObservation(archiveID: legacy.archives[0].id, finding:"重复保存")
        #expect(store.current.points == 777)
        let restored = V6ExperienceStore(saveURL:url)
        #expect(restored.current.taskInstances == store.current.taskInstances)
        #expect(restored.current.inventory[unknown] == 2)
    }

    @Test func rewardOutboxSurvivesRelaunchAndCollectionIsPersistent() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("formal.json")
        let store = V6ExperienceStore(saveURL:url)
        #expect(store.finishGinkgoExample())
        let receipt = try #require(store.pendingRewards.first)
        #expect(receipt.points == 80 && receipt.experience == 25)
        let reopened = V6ExperienceStore(saveURL:url)
        #expect(reopened.pendingRewards.first?.id == receipt.id)
        #expect(reopened.finishGinkgoExample())
        #expect(reopened.pendingRewards.count == 1)
        reopened.collectReward()
        let collected = V6ExperienceStore(saveURL:url)
        #expect(collected.pendingRewards.isEmpty)
        #expect(collected.current.points == store.current.points)
    }

    @Test func legacyUncollectedAdjustmentRestoresConfirmationWithoutRecredit() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:directory, withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:directory) }
        let url = directory.appendingPathComponent("formal.json")
        var old = V6ExperienceSnapshot.formal
        old.points = 520; old.level = 5; old.experience = 220
        var plant = V6GardenObject(kind:.sunflower, anchor:.init(column:11, row:8))
        plant.growth = 100; old.objects = [plant]; old.dugCells = plant.occupiedCells
        var event = V6GardenEnvironmentEvent(plantID:plant.id)
        event.adjustedAt = .now; old.environmentEvent = event
        old.experienceEvents = ["environment:\(event.id)"]
        try JSONEncoder().encode(old).write(to:url)
        let migrated = V6ExperienceStore(saveURL:url)
        #expect(migrated.current.points == 520)
        #expect(migrated.pendingRewards.count == 1)
        let id = try #require(migrated.pendingRewards.first?.id)
        let reopened = V6ExperienceStore(saveURL:url)
        #expect(reopened.pendingRewards.first?.id == id)
        reopened.collectReward()
        #expect(reopened.current.environmentEvent?.recoveryStartedAt != nil)
        #expect(reopened.current.points == 520)
    }

    @Test func failedRewardConfirmationRetainsThePendingReceipt() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:directory) }
        let url = directory.appendingPathComponent("formal.json")
        let store = V6ExperienceStore(saveURL:url)
        #expect(store.finishGinkgoExample())
        let id = try #require(store.pendingRewards.first?.id)
        try FileManager.default.removeItem(at:url)
        try FileManager.default.createDirectory(at:url, withIntermediateDirectories:true)
        #expect(!store.collectReward())
        #expect(store.pendingRewards.first?.id == id)
        #expect(store.current.points == 80)
    }

    @Test func malformedSaveIsNotOverwrittenByCommands() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("formal.json")
        let invalid = Data("incomplete-save".utf8)
        try invalid.write(to:url)
        let store = V6ExperienceStore(saveURL:url)
        #expect(store.feedback != nil)
        #expect(!store.finishGinkgoExample())
        #expect(store.pendingRewards.isEmpty)
        #expect(try Data(contentsOf:url) == invalid)
    }

    @Test func formalEnvironmentTaskUsesSpatialFactsAndRewardsOnce() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("formal.json")
        var state = V6ExperienceSnapshot.formal
        state.points = 500; state.level = 5; state.experience = 200
        let wet = V6GardenCell(column:6, row:8)
        let dry = V6GardenCell(column:11, row:8)
        var sunflower = V6GardenObject(kind:.sunflower, anchor:wet)
        sunflower.growth = 100
        state.objects = [sunflower]; state.dugCells = [wet]
        try JSONEncoder().encode(state).write(to:url)
        let store = V6ExperienceStore(saveURL:url)
        #expect(store.environmentLetters.isEmpty)
        try store.updateEnvironmentLayout([wet:.init(wetSoil:true)])
        let letter = try #require(store.environmentLetters.first)
        #expect(store.pendingRewards.isEmpty)
        try store.readEnvironmentLetter(letter.id)
        store.inspectEnvironmentPlant()
        #expect(store.current.points == 500)
        let request = store.environmentInspectionRequestID
        store.inspectEnvironmentPlant()
        #expect(request != nil && store.environmentInspectionRequestID != request)
        try store.move(sunflower.id, to:dry)
        #expect(store.current.points == 520)
        #expect(store.current.totalExperience == 220)
        #expect(store.pendingRewards.first?.taskIDs == [letter.taskID!])
        try store.move(sunflower.id, to:wet)
        try store.move(sunflower.id, to:dry)
        #expect(store.current.points == 520)
        #expect(store.pendingRewards.count == 1)
        let resumed = V6ExperienceStore(saveURL:url)
        #expect(resumed.environmentLetters.first?.id == letter.id)
        #expect(resumed.pendingRewards.first?.id == store.pendingRewards.first?.id)
        let start = Date.now
        resumed.collectReward(now:start)
        resumed.refreshDemoTwoRecovery(now:start.addingTimeInterval(86_400))
        #expect(resumed.environmentLetters.count == 2)
        #expect(resumed.pendingRewards.isEmpty)
        let recovered = V6ExperienceStore(saveURL:url)
        #expect(recovered.environmentLetters.count == 2)
        #expect(recovered.current.points == 520)
    }
}
