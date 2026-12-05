import Foundation

private struct Failure: Error { let message: String }
@main struct VerifyArchiveLinks {
    @MainActor static func main() throws {
        var checks = 0
        func check(_ condition: Bool, _ message: String) throws {
            guard condition else { throw Failure(message: message) }; checks += 1
        }
        let root = URL(fileURLWithPath: "/private/tmp/plantquest-archive-links-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("formal.json")
        let rulesURL = Bundle.main.bundleURL.appendingPathComponent("recognition-contract.json")
        let contract = try JSONDecoder().decode(V6RecognitionContract.self, from: Data(contentsOf: rulesURL))
        func confirmed(_ id: String) throws -> V6ConfirmedPlant {
            var scores = Array(repeating: 0.01 / Double(contract.labels.count - 1), count: contract.labels.count)
            scores[contract.labels.firstIndex { $0.speciesId == id }!] = 0.99
            let prediction = V6PhotoPrediction(photoID: UUID(), scores: scores, plantProbability: 1, organConfidence: 0.9,
                                              hasLeaf: true, visibleFeatures: ["叶片区域"])
            guard case let .confirmed(result) = V6RecognitionPolicy.evaluate([prediction], round: 0, contract: contract) else {
                throw Failure(message: "known model output failed policy")
            }
            return result
        }
        let store = V6ExperienceStore(saveURL: url)
        var results: [V6ConfirmedPlant] = []
        for (index, id) in ["prunus_serrulata", "acer_palmatum", "acer_buergerianum"].enumerated() {
            let result = try confirmed(id); results.append(result)
            let kind: V6GardenObjectKind = index == 0 ? .cherry : .maple
            let photo = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/\(UUID()).jpg")
            let receipt = try store.confirmRealPlant(result, photos: [photo])
            let archive = store.current.archives.first { $0.id == receipt.archiveID }!
            try check(archive.species == kind.rawValue && archive.recognition == result, "canonical group preserves exact taxon")
            try check(archive.photos[0].id == photo.id && archive.isBoundToRealPlant && !archive.isExample, "real evidence remains attached")
            try check(receipt.rewardedSeed == (index == 2 ? nil : kind), "one first seed per product group")
            try check(V6DesignedSpecies.gardenKind(for: id) == kind, "confirmed taxon links to designed plant")
            try check(store.observationTopics(for: archive.id).count == 1, "archive has observation topic")
            let taskID = try store.requestObservation(archiveID: archive.id, definitionID: store.observationTopics(for: archive.id)[0].id)
            try check(store.letters.contains { $0.id == taskID && $0.archiveID == archive.id }, "letter reaches correct archive")
            let points = store.current.points, seeds = store.current.inventory[kind]
            let duplicate = try store.confirmRealPlant(result, photos: [photo])
            try check(duplicate.archiveID == archive.id && duplicate.rewardedSeed == nil && store.current.points == points && store.current.inventory[kind] == seeds, "retry does not duplicate archive or rewards")
        }
        try check(store.current.archives.count == 3 && store.current.inventory[.maple] == 1 && store.current.inventory[.cherry] == 1, "two maple taxa share one designed group")
        let resumed = V6ExperienceStore(saveURL: url)
        try check(resumed.current.archives.map(\.recognition) == results.map(Optional.some), "precise identities survive relaunch")
        for id in ["prunus_persica", "prunus_mume", "prunus_cerasifera"] {
            try check(V6DesignedSpecies.gardenKind(for: id) == nil, "nearby taxon must not unlock cherry")
        }
        var legacy = store.current
        for index in legacy.archives.indices { legacy.archives[index].species = legacy.archives[index].recognition!.species.speciesId }
        legacy.points = 777; legacy.experience = 321; legacy.inventory[.cherry] = 4; legacy.inventory[.maple] = 5
        let legacyURL = root.appendingPathComponent("legacy.json")
        let original = try JSONEncoder().encode(legacy); try original.write(to: legacyURL)
        let migrated = V6ExperienceStore(saveURL: legacyURL)
        try check(migrated.current.archives.map(\.species) == ["cherry", "maple", "maple"], "old exact-ID archives link into product groups")
        try check(migrated.current.archives.map(\.id) == legacy.archives.map(\.id) && migrated.current.archives.map(\.recognition) == legacy.archives.map(\.recognition), "migration preserves identity and recognition evidence")
        try check(migrated.current.points == 777 && migrated.current.experience == 321 && migrated.current.inventory == legacy.inventory, "migration credits no new rewards")
        try check(migrated.current.taskInstances == legacy.taskInstances, "migration preserves task identities and progress")
        try check(try Data(contentsOf: legacyURL.appendingPathExtension("pre-content-backup")) == original, "migration keeps original backup")
        let again = V6ExperienceStore(saveURL: legacyURL)
        try check(again.current.archives.map(\.species) == ["cherry", "maple", "maple"] && again.current.points == 777, "canonical mapping persisted")

        // Optional isolated simulator fixture, explicitly synthetic policy inputs.
        if let path = ProcessInfo.processInfo.environment["PLANTQUEST_ARCHIVE_PREVIEW_DIR"] {
            let preview = URL(fileURLWithPath: path, isDirectory: true)
            try FileManager.default.createDirectory(at: preview, withIntermediateDirectories: true)
            var snapshot = store.current
            snapshot.pendingRewardReceipts = []; snapshot.didCompleteFirstGardenGuide = true
            for index in snapshot.archives.indices {
                snapshot.archives[index].nickname = "验收样例 · \(snapshot.archives[index].recognition!.species.chineseName)"
                snapshot.archives[index].observationCity = "杭州市"
                snapshot.archives[index].locationHint = "模拟器合成验收档案，用于检查入口与界面"
            }
            try JSONEncoder().encode(snapshot).write(to: preview.appendingPathComponent("formal-v2.json"), options: .atomic)
        }
        print("PASS: \(checks) recognition/archive integration checks; synthetic policy scores do not measure model accuracy")
    }
}
