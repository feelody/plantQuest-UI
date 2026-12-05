import Foundation

private struct Failure: Error { let message: String }
private struct FakeStateModel: V6PlantStateRecognizing {
    let contract: V6PlantStateContract
    let positives: [String]
    var fails = false
    nonisolated func analyze(input: V6RecognitionInput, speciesID: String, scope: V6PlantPhotoScope) async throws -> V6PlantStateAnalysis? {
        if fails { throw V6PlantStateError.invalidOutput }
        let logits = contract.labels.map { positives.contains($0) ? 8.0 : -8.0 }
        return try contract.evaluate(photoID: input.photoID, speciesID: speciesID, scope: scope,
                                     logits: logits, visibilityLogits: Array(repeating: 8, count: 6))
    }
}

@main struct VerifyStateModelReady {
    @MainActor static func main() async throws {
        var count = 0
        func check(_ condition: Bool, _ message: String) throws {
            guard condition else { throw Failure(message: message) }; count += 1
        }
        func rejects(_ action: () throws -> Void, _ message: String) throws {
            do { try action() } catch { count += 1; return }
            throw Failure(message: message)
        }
        func date(_ value: String) -> Date { ISO8601DateFormatter().date(from: value + "T12:00:00+08:00")! }
        let repo = URL(fileURLWithPath: CommandLine.arguments[1])
        let data = try Data(contentsOf: repo.appendingPathComponent("PlantQuest/Models/plant-state-contract.json"))
        let absent = try JSONDecoder().decode(V6PlantStateContract.self, from: data)
        try absent.validate()
        try check(!absent.isEnabled, "shipping candidate has no automatic production acceptance")
        let noModel = V6PlantStateRecognizer(bundle: .main)
        let input = V6RecognitionInput(photoID: UUID(), fileURL: URL(fileURLWithPath: "/tmp/no-photo-needed.jpg"), crop: CGRect(x: 0, y: 0, width: 1, height: 1))
        let unavailable = try await noModel.analyze(input: input, speciesID: "helianthus_annuus", scope: .unknown)
        try check(unavailable == nil, "missing optional model returns unknown before opening an image")
        var json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        json.removeValue(forKey: "bySpecies")
        json["modelVersion"] = "test-state-v1"
        json["enabledLabelsBySpecies"] = absent.speciesLabels
        json["thresholds"] = Dictionary(uniqueKeysWithValues: absent.labels.map { ($0, ["productionEnabled": true, "positive": 0.9, "negative": 0.1, "visibility": 0.8] as [String: Any]) })
        let contract = try JSONDecoder().decode(V6PlantStateContract.self, from: JSONSerialization.data(withJSONObject: json))
        try contract.validate()
        var malformed = json
        malformed["labels"] = Array(contract.labels.reversed())
        try rejects({ try JSONDecoder().decode(V6PlantStateContract.self, from: JSONSerialization.data(withJSONObject: malformed)).validate() }, "wrong label ordering accepted")
        try rejects({ _ = try contract.evaluate(photoID: input.photoID, speciesID: "ginkgo_biloba", scope: .unknown, logits: [0], visibilityLogits: [0]) }, "output shape mismatch accepted")
        try rejects({ _ = try contract.evaluate(photoID: input.photoID, speciesID: "ginkgo_biloba", scope: .unknown, logits: Array(repeating: .nan, count: 16), visibilityLogits: Array(repeating: 8, count: 6)) }, "nonfinite logits accepted")
        let positives = Array(repeating: 8.0, count: 16)
        let hidden = try contract.evaluate(photoID: input.photoID, speciesID: "ginkgo_biloba", scope: .wholePlant, logits: positives, visibilityLogits: Array(repeating: -8, count: 6))
        try check(hidden.findings.isEmpty && !hidden.abstainedLabels.isEmpty, "hidden organs cannot become present or absent")
        let unknownScope = try contract.evaluate(photoID: input.photoID, speciesID: "ginkgo_biloba", scope: .unknown, logits: positives, visibilityLogits: Array(repeating: 8, count: 6))
        try check(!unknownScope.visibleLabels.contains("canopy.leafless"), "close-up or unknown scope cannot assert leafless canopy")
        try check(!unknownScope.visibleLabels.contains("flower.open"), "inapplicable species labels never accepted")
        let ambiguous = try contract.evaluate(photoID: input.photoID, speciesID: "helianthus_annuus", scope: .organDetail, logits: Array(repeating: 0, count: 16), visibilityLogits: Array(repeating: 8, count: 6))
        try check(ambiguous.findings.isEmpty, "ambiguous scores remain unknown")
        let absentFlower = try contract.evaluate(photoID: input.photoID, speciesID: "helianthus_annuus", scope: .organDetail, logits: Array(repeating: -8, count: 16), visibilityLogits: Array(repeating: 8, count: 6))
        try check(absentFlower.findings.contains { $0.label == "flower.open" && !$0.present }, "negative requires a visible target")
        let root = URL(fileURLWithPath: "/private/tmp/plantquest-state-model-\(UUID())")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Photos"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        var now = date("2026-05-01")
        let store = V6ExperienceStore(saveURL: root.appendingPathComponent("state.json"), photoDirectory: root.appendingPathComponent("Photos"), now: { now })
        func photo(_ name: String, origin: V6PhotoOrigin = .camera) throws -> V6ObservationPhoto {
            // The injectable model exercises the archive path independently of
            // image inference; real preprocessing is checked by its own suite.
            try Data("test-photo".utf8).write(to: root.appendingPathComponent("Photos/" + name))
            return V6ObservationPhoto(origin: origin, imagePath: "Photos/" + name, capturedAt: now)
        }
        let species = V6SpeciesLabel(speciesId: "helianthus_annuus", chineseName: "向日葵", scientificName: "Helianthus annuus", traitsToCheck: [])
        let recognized = V6ConfirmedPlant(species: species, score: 0.99, modelVersion: "test-species", evidence: [])
        let original = try photo("first.jpg")
        let noState = try await store.analyzePlantStates([original], speciesID: species.speciesId, analyzer: noModel)
        try check(noState[0].machineStageIDs == nil && noState[0].stateAnalysis == nil, "normal archive path works with missing model")
        let first = try await store.analyzePlantStates([original], speciesID: species.speciesId, analyzer: FakeStateModel(contract: contract, positives: ["flower.bud", "leaf.new_growth"]), mappingContract: contract)
        try check(first[0].machineStageIDs?.contains("bud") == true, "model result maps to supported artwork")
        let receipt = try store.confirmRealPlant(recognized, photos: first)
        try check(store.current.continuousTwinStates?[receipt.archiveID]?.observed["flower"]?.stageID == "bud", "first recognition automatically creates phenology baseline")
        now = date("2026-05-08")
        try store.refreshObservationInvitations()
        let followup = store.current.taskInstances!.first { $0.archiveID == receipt.archiveID && $0.cycleID?.hasPrefix("evidence:") == true }!
        try check(followup.sourceEvidenceID == original.id, "invitation points to automatically recognized state photo")
        let next = try await store.analyzePlantStates([photo("second.jpg")], speciesID: species.speciesId, analyzer: FakeStateModel(contract: contract, positives: ["flower.open"]), mappingContract: contract)
        try store.saveRevisit(next[0], archiveID: receipt.archiveID, note: "今天花开了", change: "自由观察", intent: .free, organ: "花")
        try check(store.current.continuousTwinStates?[receipt.archiveID]?.observed["flower"]?.stageID == "flower", "new machine state corrects same archive after revisit")
        let comparison = store.current.archives.first { $0.id == receipt.archiveID }!.photos.last!.stateComparison
        try check(comparison?.previousPhotoID == original.id && comparison?.addedLabels.contains("flower.open") == true, "revisit records actual comparable photo-label change")
        var uncertainFindings = next[0].stateAnalysis!.findings
        uncertainFindings.removeAll { $0.label == "flower.bud" }
        let uncertainAnalysis = V6PlantStateAnalysis(photoID: UUID(), speciesID: species.speciesId, modelVersion: contract.modelVersion, scope: .unknown, findings: uncertainFindings, abstainedLabels: ["flower.bud"])
        try check(V6PlantStateComparison.compare(previous: first[0].stateAnalysis!, current: uncertainAnalysis)?.noLongerVisibleLabels.contains("flower.bud") != true, "unknown does not count as a vanished bud")

        now = date("2026-05-09")
        let corrected = try await store.analyzePlantStates([photo("manual.jpg")], speciesID: species.speciesId, analyzer: FakeStateModel(contract: contract, positives: ["flower.open"]), mappingContract: contract)
        try store.saveRevisit(corrected[0], archiveID: receipt.archiveID, note: "拍的是旁边的花苞", change: "自由观察", intent: .free, organ: "花", observedStageID: "bud")
        let recorded = store.current.archives.first { $0.id == receipt.archiveID }!.photos.last!
        try check(recorded.stateAnalysis?.visibleLabels.contains("flower.open") == true && recorded.fieldStageIDs(plant: store.content.plant("sunflower")!) == ["bud"], "manual correction overrides interpretation while preserving raw output")
        let failed = try await store.analyzePlantStates([photo("failure.jpg")], speciesID: species.speciesId, analyzer: FakeStateModel(contract: contract, positives: [], fails: true), mappingContract: contract)
        try check(failed[0].stateAnalysis == nil, "failed optional inference leaves photo usable")
        try store.saveRevisit(failed[0], archiveID: receipt.archiveID, note: "仍可记录", change: "自由观察", intent: .free, organ: "花")
        let library = try await store.analyzePlantStates([photo("library.jpg", origin: .library)], speciesID: species.speciesId, analyzer: FakeStateModel(contract: contract, positives: ["flower.open"]), mappingContract: contract)
        try check(library[0].machineStageIDs == nil, "imported photos cannot silently become a current observation")
        let reload = V6ExperienceStore(saveURL: root.appendingPathComponent("state.json"), photoDirectory: root.appendingPathComponent("Photos"), now: { now })
        try check(reload.current.archives.first?.photos.first?.stateAnalysis == first[0].stateAnalysis, "analysis version and multi-label findings persist")
        try check(reload.current.archives.first?.photos.count == 4, "missing or failed model never prevents photos being saved")
        let olderStore = V6ExperienceStore(saveURL: root.appendingPathComponent("older.json"), photoDirectory: root.appendingPathComponent("Photos"), now: { now })
        let oldPhoto = try photo("legacy.jpg")
        let olderReceipt = try olderStore.confirmRealPlant(recognized, photos: [oldPhoto])
        try await olderStore.refreshPlantStateBaselines()
        try check(olderStore.current.archives[0].photos[0].stateAnalysis == nil, "old archives remain usable before optional model arrives")
        let previousPoints = olderStore.current.points
        now = date("2026-05-16")
        try await olderStore.refreshPlantStateBaselines(analyzer: FakeStateModel(contract: contract, positives: ["flower.bud"]), modelVersion: contract.modelVersion, mappingContract: contract)
        let backfilled = olderStore.current.archives.first { $0.id == olderReceipt.archiveID }!.photos
        try check(backfilled.count == 1 && backfilled[0].capturedAt == oldPhoto.capturedAt && backfilled[0].stateAnalysis != nil, "model availability backfills original observation without inventing a new date")
        try check(olderStore.current.points == previousPoints, "automatic backfill never repeats discovery rewards")
        var suggestionJSON = json
        suggestionJSON["enabledLabelsBySpecies"] = [:] as [String: [String]]
        suggestionJSON["thresholds"] = Dictionary(uniqueKeysWithValues: absent.labels.map { ($0, ["productionEnabled": false] as [String: Any]) })
        suggestionJSON["bySpecies"] = ["helianthus_annuus": ["flower.open": ["productionEnabled": false, "positive": 0.9, "visibility": 0.8,
            "enabledDirections": ["present": false, "absent": false], "candidateDirections": ["present": true, "absent": false]] as [String: Any]]]
        let suggestionContract = try JSONDecoder().decode(V6PlantStateContract.self, from: JSONSerialization.data(withJSONObject: suggestionJSON))
        let suggestions = try await store.analyzePlantStates([photo("suggestion.jpg")], speciesID: species.speciesId, scope: .organDetail,
            analyzer: FakeStateModel(contract: suggestionContract, positives: ["flower.open"]), mappingContract: suggestionContract)
        try check(V6PlantStateText.summary(suggestions.compactMap(\.stateAnalysis)).isEmpty,
                  "candidate-only findings never appear in the confirmed summary")
        try check(V6PlantStateText.suggestionSummary(suggestions.compactMap(\.stateAnalysis)) == "可见开放的花",
                  "candidate-only model still supplies a readable stage reference")
        let suggestedReceipt = try store.confirmRealPlant(recognized, photos: suggestions)
        let suggestedArchive = store.current.archives.first { $0.id == suggestedReceipt.archiveID }!
        try check(suggestedArchive.photos[0].stateAnalysis?.suggestedLabels == ["flower.open"] && suggestedArchive.photos[0].fieldStageIDs(plant: store.content.plant("sunflower")!).isEmpty,
                  "candidate never becomes an automatic observed stage")
        let pointsBeforeConfirmation = store.current.points
        try store.confirmPlantStateSuggestion(archiveID: suggestedReceipt.archiveID, photoID: suggestions[0].id, label: "flower.open", contract: suggestionContract)
        try check(store.current.archives.first { $0.id == suggestedReceipt.archiveID }!.photos[0].observedStageID == "flower" && store.current.points == pointsBeforeConfirmation,
                  "explicit field confirmation establishes state without an extra reward")
        let wrongSpecies = try suggestionContract.evaluate(photoID: UUID(), speciesID: "ginkgo_biloba", scope: .organDetail, logits: positives, visibilityLogits: Array(repeating: 8, count: 6))
        try check(wrongSpecies.suggestedLabels.isEmpty, "per-species candidate thresholds never leak")
        let unconfirmedScope = try suggestionContract.evaluate(photoID: UUID(), speciesID: species.speciesId, scope: .unknown, logits: positives, visibilityLogits: Array(repeating: 8, count: 6))
        try check(unconfirmedScope.suggestedLabels.isEmpty, "unknown scope does not produce a suggestion")
        try rejects({ try store.confirmPlantStateSuggestion(archiveID: suggestedReceipt.archiveID, photoID: suggestions[0].id, label: "flower.bud", contract: suggestionContract) },
                    "a label absent from this photo's suggestions cannot be confirmed through this action")
        try check(store.current.archives.first { $0.id == suggestedReceipt.archiveID }!.recognition == recognized,
                  "state suggestions and confirmation never alter the confirmed species")
        if let directory = ProcessInfo.processInfo.environment["PLANTQUEST_INSTALLED_STATE_BUNDLE"], let bundle = Bundle(path: directory),
           let picture = ProcessInfo.processInfo.environment["PLANTQUEST_INSTALLED_STATE_PHOTO"] {
            let runtime = V6PlantStateRecognizer(bundle: bundle)
            let backgroundVersion = await runtime.availableVersion()
            try check(backgroundVersion == nil, "candidate-only model never scans old archives in the background")
            let result = try await runtime.analyze(input: .init(photoID: UUID(), fileURL: URL(fileURLWithPath: picture), crop: CGRect(x: 0, y: 0, width: 1, height: 1)),
                                                   speciesID: "helianthus_annuus", scope: .organDetail)
            try check(result?.modelVersion == "plantquest-state-20261104-v4", "the built App's actual model and matching contract load")
            try check(result?.findings.isEmpty == true && Set(result?.suggestedLabels ?? []).isSubset(of: ["flower.open"]),
                      "actual v4 only offers applicable suggestions and cannot auto-record unaccepted states")
            let teachingID = UUID()
            let teaching = try await runtime.analyze(input: .init(photoID: teachingID,
                fileURL: URL(fileURLWithPath: picture), crop: CGRect(x: 0, y: 0, width: 1, height: 1)),
                speciesID: "ginkgo_biloba", scope: .organDetail)
            try check(teaching?.photoID == teachingID && teaching?.speciesID == "ginkgo_biloba" && teaching?.scope == .organDetail,
                      "actual v4 accepts the teaching ginkgo image and preserves its identity and scope")
            try check(teaching?.findings.isEmpty == true, "teaching model output remains a reference, never an accepted field observation")
        }
        if let directory = ProcessInfo.processInfo.environment["PLANTQUEST_STATE_FIXTURE_BUNDLE"],
           let bundle = Bundle(path: directory),
           let picture = ProcessInfo.processInfo.environment["PLANTQUEST_STATE_FIXTURE_IMAGE"] {
            let runtime = V6PlantStateRecognizer(bundle: bundle)
            let realInput = V6RecognitionInput(photoID: UUID(), fileURL: URL(fileURLWithPath: picture), crop: CGRect(x: 0, y: 0, width: 1, height: 1))
            let result = try await runtime.analyze(input: realInput, speciesID: species.speciesId, scope: .organDetail)
            try check(result?.modelVersion == "test-constant-graph-v1" && result?.visibleLabels == ["flower.open"], "actual Core ML loader and image pipeline consume converted test graph")
            try check(result!.findings[0].probability > 0.9 && result!.findings[0].probability < 0.99, "logits receive sigmoid exactly once")
        }
        print("PASS: \(count) state-model contract, suggestion and archive checks")
    }
}
