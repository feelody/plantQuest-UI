import Foundation

@main struct RevisitSelectionChecks {
    @MainActor static func main() throws {
        let root = URL(fileURLWithPath: "/private/tmp/plantquest-revisit-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        var state = V6ExperienceSnapshot.formal
        let sample = V6PlantArchive(species: "ginkgo", nickname: "银杏示例", isExample: true, isBoundToRealPlant: false,
                                    photos: [.init(origin: .example, imagePath: "V6GinkgoExamplePhoto")])
        let first = V6PlantArchive(species: "ginkgo", nickname: "校门银杏", isExample: false, isBoundToRealPlant: true,
                                   photos: [.init(origin: .camera, imagePath: "Photos/first.jpg")])
        let second = V6PlantArchive(species: "camphor", nickname: "操场香樟", isExample: false, isBoundToRealPlant: true,
                                    photos: [.init(origin: .camera, imagePath: "Photos/second.jpg")])
        state.archives = [sample, first, second]
        let url = root.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: url)
        let store = V6ExperienceStore(saveURL: url)
        precondition(store.revisitableArchives.map(\.id) == [first.id, second.id])
        precondition(!store.canRevisitArchive(sample.id) && !store.canRevisitArchive(UUID()))
        precondition(store.ownedTwinArchives.map(\.id) == [first.id, second.id], "Teaching receipt must not appear as a digital twin")
        precondition(store.canRevisitArchive(first.id) && store.canRevisitArchive(second.id), "Real plant confirmations and revisit remain available")
        do {
            try store.saveRevisit(.init(origin: .camera, imagePath: "Photos/revisit-example.jpg"), archiveID: sample.id,
                                  note: "叶子还是绿色", change: "自由观察", intent: .free, organ: "叶")
            preconditionFailure("Teaching archive must not become a real revisit silently")
        } catch {
            // Reproduces the screenshot: there is an archive, but it is a teaching
            // example, so telling the child to select a plant is misleading.
            precondition(error.localizedDescription != "请先选择一株植物", "REPRO: selected teaching archive incorrectly reports missing plant")
        }
        let photo = V6ObservationPhoto(origin: .camera, imagePath: "Photos/real-revisit.jpg")
        try store.saveRevisit(photo, archiveID: second.id, note: "新叶颜色更浅", change: "自由观察", intent: .free, organ: "叶")
        precondition(store.current.archives.first { $0.id == second.id }?.photos.contains { $0.id == photo.id } == true)
        precondition(store.current.archives.first { $0.id == first.id }?.photos.count == 1)
        precondition(store.current.archives.first { $0.id == sample.id }?.photos.count == 1)
        let reloaded = V6ExperienceStore(saveURL: url)
        precondition(reloaded.current.archives.first { $0.id == second.id }?.photos.contains { $0.id == photo.id } == true)
        try verifyTwinComparison(root: root)
        print("PASS: selected-archive validation, alternate-plant save, isolation and persistence")
    }

    @MainActor static func verifyTwinComparison(root: URL) throws {
        var checks = 0
        func check(_ value: Bool, _ message: String) {
            precondition(value, message); checks += 1
        }
        var now = Date(timeIntervalSince1970: 1792627200)
        let plant = V6ContentCatalog.shared.plant("ginkgo")!
        let result = V6ConfirmedPlant(species: .init(speciesId: "ginkgo_biloba", chineseName: "银杏", scientificName: "Ginkgo biloba", traitsToCheck: []), score: 0.99, modelVersion: "fixture", evidence: [])
        let original = V6ObservationPhoto(origin: .camera, imagePath: "Photos/initial.jpg", capturedAt: now)
        var initial = V6InitialPlantState.draft(result: result, photos: [original], plant: plant, seasonalIDs: [])
        initial.leaf.choose("green"); initial.confirmedAt = now
        var archive = V6PlantArchive(species: "ginkgo", nickname: "校门银杏", isExample: false, isBoundToRealPlant: true, photos: [original])
        archive.recognition = result; archive.initialStateHistory = [initial]
        var state = V6ExperienceSnapshot.formal; state.archives = [archive]
        let url = root.appendingPathComponent("twin-comparison.json")
        try JSONEncoder().encode(state).write(to: url)
        let store = V6ExperienceStore(saveURL: url, now: { now })
        now = now.addingTimeInterval(86400)
        var next = V6ObservationPhoto(origin: .camera, imagePath: "Photos/next.jpg", capturedAt: now)
        next.stateAnalysis = .init(photoID: next.id, speciesID: "ginkgo_biloba", modelVersion: "fixture-state", scope: .wholePlant, findings: [], abstainedLabels: [], suggestedFindings: [])
        next.machineStageIDs = ["yellow", "fruit"]
        var selection = V6InitialPlantState.revisitDraft(archive: archive, photo: next, previous: original, plant: plant)
        check(selection.leaf.value == "yellow" && selection.leaf.source == .photoRecognition, "current photo initializes this visit's leaf suggestion")
        check(selection.previousPhotoID == original.id, "comparison keeps its old-photo identity while a new record is being edited")
        check(selection.reproductive.value == "notSeen", "reference-only fruit artwork is not promoted to an observed state")
        let flowering = V6ContentCatalog.shared.plant("hydrangea")!
        var floweringArchive = archive; floweringArchive.species = "hydrangea"; floweringArchive.recognition = nil; floweringArchive.initialStateHistory = nil
        var floweringPhoto = next
        floweringPhoto.stateAnalysis = .init(photoID: next.id, speciesID: flowering.modelIDs[0], modelVersion: "fixture-state", scope: .wholePlant, findings: [], abstainedLabels: [], suggestedFindings: [])
        floweringPhoto.machineStageIDs = ["unfolding", "flower"]
        var floweringSelection = V6InitialPlantState.revisitDraft(archive: floweringArchive, photo: floweringPhoto, previous: nil, plant: flowering)
        check(floweringSelection.leaf.value == "unfolding" && floweringSelection.reproductive.value == "flower", "leaf and flower states are selected independently")
        floweringSelection.reproductive.choose("bud")
        check(floweringSelection.previewStageID(for: flowering, focusing: .reproductive) == "bud", "changing flower selector immediately changes its preview")
        check(archive.savedPlantState(for: original, plant: plant)?.leaf.value == "green", "left twin stays attached to old photo despite this visit's new suggestions")
        check(store.current.archives[0].photos.count == 1, "editing a preview never writes a completed observation")
        selection.growth.choose("sapling"); selection.leaf.choose(nil); selection.reproductive.choose("notSeen")
        selection.preferredStageID = "sapling"; selection.confirmedAt = now
        check(selection.previewStageID(for: plant, focusing: .growth) == "sapling", "growth editing changes its preview")
        check(selection.revisitPreviewStageID(for: plant, focusing: .leaf) == "sapling", "uncertain leaf never invents unselected mature green artwork")
        let observationDraft = V6ObservationDraft(note: "", outcome: "", organ: "整株", photo: next, confirmedSamePlant: true, plantState: selection, plantStatePreviewField: .growth)
        try store.saveObservationDraft(observationDraft, archiveID: archive.id, letterID: nil, digital: false)
        let resumed = V6ExperienceStore(saveURL: url, now: { now })
        check(resumed.observationDraft(archiveID: archive.id, letterID: nil, digital: false)?.plantState == selection, "all three edited fields survive leaving and resuming")
        check(resumed.observationDraft(archiveID: archive.id, letterID: nil, digital: false)?.plantStatePreviewField == .growth, "resuming restores the preview dimension")
        try store.saveRevisit(next, archiveID: archive.id, note: selection.summary(for: plant), change: "自由观察", intent: .free, organ: "整株", confirmedState: selection)
        let saved = store.current.archives[0].photos.last!
        check(saved.confirmedState == selection, "one confirmation stores the complete snapshot with its photo")
        check(saved.fieldStageIDs(plant: plant) == ["sapling"], "explicit uncertainty and no-fruit override model yellow and fruit suggestions")
        check(saved.machineStageIDs == next.machineStageIDs && saved.stateAnalysis == next.stateAnalysis, "model evidence is retained separately without overwriting student selections")
        check(store.twinStageAccess(archiveID: archive.id).currentStageID == "sapling", "saved twin matches the preview the student confirmed")
        check(store.current.continuousTwinStates?[archive.id]?.observed["leaf"] == nil, "uncertain leaf removes stale green from current observed state")
        check(store.current.archives[0].initialStateHistory == [initial], "initial confirmation history stays unchanged")
        check(store.observationDraft(archiveID: archive.id, letterID: nil, digital: false) == nil, "successful confirmation consumes the draft")
        let points = store.current.points
        try store.saveRevisit(next, archiveID: archive.id, note: selection.summary(for: plant), change: "自由观察", intent: .free, organ: "整株", confirmedState: selection)
        check(store.current.points == points && store.current.archives[0].photos.count == 2, "save retry never duplicates observations or rewards")
        archive = store.current.archives[0]
        now = now.addingTimeInterval(86400)
        let third = V6ObservationPhoto(origin: .camera, imagePath: "Photos/third.jpg", capturedAt: now)
        var uncertain = V6InitialPlantState.revisitDraft(archive: archive, photo: third, previous: saved, plant: plant)
        check(uncertain.growth.value == "sapling" && uncertain.leaf.value == nil && uncertain.reproductive.value == "notSeen", "next visit starts from prior selections, including uncertainty")
        check(uncertain.growth.source == .previousObservation && uncertain.seasonalStageIDs.isEmpty, "previous snapshot is distinct from seasonal or photo inference")
        check(uncertain.currentStageID(for: plant) == "sapling", "unchanged visit preserves the previous visible twin")
        uncertain.growth.choose(nil); uncertain.reproductive.choose(nil); uncertain.preferredStageID = nil; uncertain.confirmedAt = now
        try store.saveRevisit(third, archiveID: archive.id, note: uncertain.summary(for: plant), change: "自由观察", intent: .free, organ: "整株", confirmedState: uncertain)
        check(store.twinStageAccess(archiveID: archive.id).currentStageID == nil, "all-uncertain confirmation never revives a past or model stage")
        let updated = store.current.archives[0]
        check(updated.savedPlantState(for: saved, plant: plant) == selection && updated.savedPlantState(for: original, plant: plant) == initial, "both previous snapshots remain available after further revisits")
        now = now.addingTimeInterval(86400)
        let imported = V6ObservationPhoto(origin: .library, imagePath: "Photos/imported.jpg", capturedAt: now.addingTimeInterval(-2 * 86400))
        var importedState = V6InitialPlantState.revisitDraft(archive: updated, photo: imported, previous: third, plant: plant)
        importedState.leaf.choose("yellow"); importedState.preferredStageID = "yellow"; importedState.confirmedAt = now
        let beforeImport = store.current.points
        try store.saveRevisit(imported, archiveID: archive.id, note: importedState.summary(for: plant), change: "自由观察", intent: .free, organ: "叶", confirmedState: importedState)
        check(store.current.points == beforeImport && store.current.archives[0].photos.last?.isRevisit == false, "imported photo can store a confirmed twin without claiming onsite rewards")
        check(store.twinStageAccess(archiveID: archive.id).currentStageID == "yellow", "explicit imported-photo confirmation updates the displayed twin")
        check(store.current.continuousTwinStates?[archive.id]?.predicted.isEmpty == true, "confirming an older draft protects the selected state for today's whole day")
        let final = V6ExperienceStore(saveURL: url, now: { now })
        check(final.current.archives[0].photos.last?.confirmedState == importedState && final.current.archives[0].photos[1].confirmedState == selection, "current and historical snapshots round-trip through persistence")
        var invalid = importedState
        invalid.leaf.choose("sapling")
        do {
            try store.saveRevisit(imported, archiveID: archive.id, note: "测试", change: "自由观察", intent: .free, organ: "叶", confirmedState: invalid)
            preconditionFailure("invalid dimension accepted")
        } catch { checks += 1 }
        do {
            try store.saveRevisit(third, archiveID: archive.id, note: "测试", change: "自由观察", intent: .free, organ: "叶", confirmedState: importedState)
            preconditionFailure("snapshot attached to wrong photo")
        } catch { checks += 1 }
        print("PASS: \(checks) editable revisit twin, source separation, history, uncertainty and persistence checks")
    }
}
