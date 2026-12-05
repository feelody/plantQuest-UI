import Foundation

private struct Failure: Error { let message: String }
@main struct VerifyInitialState {
    @MainActor static func main() throws {
        var count = 0
        func check(_ value: Bool, _ message: String) throws {
            guard value else { throw Failure(message: message) }; count += 1
        }
        func rejects(_ action: () throws -> Void, _ message: String) throws {
            do { try action() } catch { count += 1; return }; throw Failure(message: message)
        }
        let root = URL(fileURLWithPath: "/private/tmp/plantquest-initial-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("state.json")
        let clock = Date(timeIntervalSince1970: 1792627200)
        var now = clock
        let store = V6ExperienceStore(saveURL: url, now: { now })
        let species = V6SpeciesLabel(speciesId: "ginkgo_biloba", chineseName: "银杏", scientificName: "Ginkgo biloba", traitsToCheck: [])
        let result = V6ConfirmedPlant(species: species, score: 0.99, modelVersion: "fixture-species", evidence: [])
        let plant = V6ContentCatalog.shared.plant(species.speciesId)!
        var photo = V6ObservationPhoto(origin: .camera, imagePath: "Photos/initial.jpg", capturedAt: now)
        photo.stateAnalysis = .init(photoID: photo.id, speciesID: species.speciesId, modelVersion: "fixture-state", scope: .wholePlant,
                                    findings: [], abstainedLabels: [], suggestedFindings: [])
        photo.machineStageIDs = ["green"]
        var draft = V6InitialPlantState.draft(result: result, photos: [photo], plant: plant, seasonalIDs: ["yellow"])
        try check(draft.leaf.value == "green" && draft.leaf.source == .photoRecognition, "photo suggestion precedes seasonal estimate")
        try check(draft.photoStageIDs == ["green"] && draft.seasonalStageIDs == ["yellow"], "both original source sets are retained")
        try check(draft.growth.value == "maturePlant" && draft.growth.source == .defaultPreset, "growth defaults to mature without pretending it was recognized")
        try rejects({ _ = try store.confirmRealPlant(result, photos: [photo], initialState: draft) }, "unconfirmed draft created an archive")
        try check(store.current.archives.isEmpty, "draft makes no archive or rewards")
        draft.nickname = "门前的银杏"
        draft.growth.choose("maturePlant"); draft.leaf.choose("yellow"); draft.reproductive.choose(nil)
        try check(draft.leaf.value == "yellow" && draft.leaf.source == .manualCorrection && draft.leaf.suggestedValue == "green", "manual correction preserves original model suggestion")
        draft.leaf.choose(nil)
        try check(draft.leaf.value == nil && draft.leaf.suggestedValue == "green", "uncertainty does not discard original evidence")
        draft.leaf.choose("yellow"); draft.confirmedAt = now
        let receipt = try store.confirmRealPlant(result, photos: [photo], initialState: draft)
        let archive = store.current.archives.first { $0.id == receipt.archiveID }!
        try check(archive.nickname == "门前的银杏" && archive.species == "ginkgo" && archive.recognition == result, "nickname edit keeps exact recognized taxon")
        try check(archive.initialStateHistory == [draft], "single confirmation persists all fields together")
        try check(archive.photos[0].machineStageIDs == ["green"] && archive.photos[0].stateAnalysis == photo.stateAnalysis, "user correction does not rewrite photo model evidence")
        let access = store.twinStageAccess(archiveID: archive.id)
        try check(access.currentStageID == "yellow" && !access.stageIDs.contains("green") && access.basis == "用户已确认的初始状态", "confirmed state drives twin instead of overwritten raw suggestion")
        try check(store.current.continuousTwinStates?[archive.id]?.observed["leaf"]?.stageID == "yellow", "continuous state starts with user correction")
        let points = store.current.points
        let duplicate = try store.confirmRealPlant(result, photos: [photo], initialState: draft)
        try check(duplicate.archiveID == archive.id && store.current.points == points && store.current.archives.count == 1, "confirmation retry is idempotent")
        var wrongSpecies = draft
        // A state prepared for another recognized species cannot be attached.
        let cherry = V6ConfirmedPlant(species: .init(speciesId: "prunus_serrulata", chineseName: "樱花", scientificName: "Prunus serrulata", traitsToCheck: []), score: 0.99, modelVersion: "fixture-species", evidence: [])
        wrongSpecies.confirmedAt = now
        try rejects({ _ = try store.confirmRealPlant(cherry, photos: [photo], initialState: wrongSpecies) }, "state species mismatch accepted")
        var invalid = draft; invalid.leaf.choose("sapling")
        try rejects({ _ = try store.confirmRealPlant(result, photos: [photo], initialState: invalid) }, "wrong dimension accepted")
        let nextPhoto = V6ObservationPhoto(origin: .camera, imagePath: "Photos/another.jpg", capturedAt: now)
        _ = try store.confirmRealPlant(result, photos: [nextPhoto])
        try check(store.pendingRewards.last?.title == "记录新的植物发现", "repeat species does not announce a new species")
        let fix = V6PlantLocationFix(latitude: 31.23, longitude: 121.47, accuracy: 12, capturedAt: now, address: "上海市 · 校门前", city: "上海市")
        try store.setPlantLocation(archiveID: archive.id, fix: fix, locationHint: "校门右边的草地")
        try check(store.current.archives.first { $0.id == archive.id }?.locationFix == fix, "automatic location is persisted")
        try check(store.current.archives.first { $0.id == archive.id }?.locationHint == "校门右边的草地", "late location preserves manually entered hint")
        now = clock.addingTimeInterval(86400)
        let revisit = V6ObservationPhoto(origin: .camera, imagePath: "Photos/revisit.jpg", capturedAt: now)
        try store.saveRevisit(revisit, archiveID: archive.id, note: "今天叶片转绿了", change: "叶片变化", intent: .free, organ: "叶片", observedStageID: "green")
        try check(store.twinStageAccess(archiveID: archive.id).currentStageID == "green", "later field revisit updates current twin")
        try check(store.current.archives.first { $0.id == archive.id }?.initialStateHistory == [draft], "revisit keeps original confirmed history")
        let resumed = V6ExperienceStore(saveURL: url, now: { now })
        let saved = resumed.current.archives.first { $0.id == archive.id }!
        try check(saved.initialStateHistory == [draft] && saved.locationFix == fix && saved.photos.count == 2, "initial history, location and later visit survive relaunch")
        let seasonal = V6InitialPlantState.draft(result: result, photos: [nextPhoto], plant: plant, seasonalIDs: ["yellow"])
        try check(seasonal.leaf.value == "yellow" && seasonal.leaf.source == .seasonalEstimate, "seasonal suggestion has an explicit separate source")
        var uncertain = V6InitialPlantState.draft(result: result, photos: [nextPhoto], plant: plant, seasonalIDs: [])
        uncertain.growth.choose(nil); uncertain.leaf.choose(nil); uncertain.reproductive.choose(nil)
        uncertain.confirmedAt = now
        try check(uncertain.isValid(for: plant) && uncertain.stageIDs(for: plant).isEmpty, "whole-page confirmation accepts all fields uncertain")
        try check(uncertain.previewStageID(for: plant, focusing: .reproductive) == nil, "all-uncertain selection never invents a known preview stage")
        let libraryPhoto = V6ObservationPhoto(origin: .library, imagePath: "Photos/library.jpg", capturedAt: now)
        var libraryDraft = V6InitialPlantState.draft(result: result, photos: [libraryPhoto], plant: plant, seasonalIDs: [])
        libraryDraft.leaf.choose("green"); libraryDraft.confirmedAt = now
        let libraryReceipt = try store.confirmRealPlant(result, photos: [libraryPhoto], initialState: libraryDraft, locationFix: fix, locationHint: "图书馆旁")
        try check(store.current.continuousTwinStates?[libraryReceipt.archiveID]?.observed["leaf"]?.stageID == "green", "confirmed state also works for imported photos")
        try check(store.current.archives.first { $0.id == libraryReceipt.archiveID }?.locationHint == "图书馆旁" &&
                  store.current.archives.first { $0.id == libraryReceipt.archiveID }?.locationFix == fix, "initial confirmation saves location and state together")
        let hydrangea = V6ContentCatalog.shared.plant("hydrangea")!
        let hydrangeaResult = V6ConfirmedPlant(species: .init(speciesId: hydrangea.modelIDs[0], chineseName: "绣球", scientificName: "Hydrangea", traitsToCheck: []), score: 0.99, modelVersion: "fixture", evidence: [])
        var hydrangeaDraft = V6InitialPlantState.draft(result: hydrangeaResult, photos: [nextPhoto], plant: hydrangea, seasonalIDs: [])
        try check(hydrangeaDraft.growth.value == "maturePlant" && hydrangeaDraft.reproductive.value == "notSeen", "confirmation has usable defaults")
        hydrangeaDraft.leaf.choose("unfolding")
        for id in ["bud", "flower", "faded"] {
            hydrangeaDraft.reproductive.choose(id)
            try check(hydrangeaDraft.previewStageID(for: hydrangea, focusing: .reproductive) == id, "each flower selection immediately changes the preview despite selected leaf state")
        }
        try check(hydrangeaDraft.previewStageID(for: hydrangea, focusing: .leaf) == "unfolding", "leaf editing still updates its own preview")
        hydrangeaDraft.growth.choose("sapling")
        try check(hydrangeaDraft.previewStageID(for: hydrangea, focusing: .growth) == "sapling", "growth editing shows the young plant")
        hydrangeaDraft.growth.choose("maturePlant"); hydrangeaDraft.reproductive.choose("notSeen")
        try check(hydrangeaDraft.previewStageID(for: hydrangea, focusing: .reproductive) == "unfolding", "not-seen flower state removes flower-stage art")
        let flowerPhoto = V6ObservationPhoto(origin: .camera, imagePath: "Photos/hydrangea.jpg", capturedAt: now)
        hydrangeaDraft = V6InitialPlantState.draft(result: hydrangeaResult, photos: [flowerPhoto], plant: hydrangea, seasonalIDs: [])
        hydrangeaDraft.leaf.choose("unfolding"); hydrangeaDraft.reproductive.choose("flower"); hydrangeaDraft.confirmedAt = now
        let flowerReceipt = try store.confirmRealPlant(hydrangeaResult, photos: [flowerPhoto], initialState: hydrangeaDraft)
        try check(store.twinStageAccess(archiveID: flowerReceipt.archiveID).currentStageID == "flower", "created twin retains the selected flower shape instead of reverting to leaf priority")
        print("PASS: \(count) initial state, provenance, nickname, revisit and persistence checks")
    }
}
