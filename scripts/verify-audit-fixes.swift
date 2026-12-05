import Foundation
import CoreGraphics
import ImageIO

struct AuditFailure: Error { let failures: [String] }

@main struct AuditChecks {
    @MainActor static func main() async throws {
        var checks = 0
        var failures: [String] = []
        func check(_ value: Bool, _ message: String) {
            checks += 1
            if !value { failures.append(message); print("FAIL: \(message)") }
        }
        func rejects(_ message: String, _ action: () throws -> Void) {
            do { try action(); check(false, message) } catch { check(true, message) }
        }
        let root = URL(fileURLWithPath: "/private/tmp/plantquest-audit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "PlantQuestAudit.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func write(_ state: V6ExperienceSnapshot, named name: String) throws -> URL {
            let url = root.appendingPathComponent(name + ".json")
            try JSONEncoder().encode(state).write(to: url, options: .atomic)
            return url
        }
        func result(_ id: String, _ name: String) -> V6ConfirmedPlant {
            .init(species: .init(speciesId: id, chineseName: name, scientificName: id, traitsToCheck: []),
                  score: 0.99, modelVersion: "audit-fixture", evidence: [])
        }

        // Exercise the real recognizer's quality path, before model inference.
        let context = CGContext(data: nil, width: 100, height: 100, bitsPerComponent: 8,
                                bytesPerRow: 400, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        let dark = NSMutableData()
        let destination = CGImageDestinationCreateWithData(dark, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(destination))
        let oldID = UUID(), newestID = UUID()
        let crop = CGRect(x: 0, y: 0, width: 1, height: 1)
        let badInput = V6RecognitionInput(photoID: oldID, imageData: dark as Data, crop: crop)
        let nextInput = V6RecognitionInput(photoID: newestID, imageData: Data(), crop: crop)
        let quality = try await V6CoreMLRecognizer().recognize(photos: [badInput, nextInput], evidenceRound: 1)
        check(quality == .quality(.tooDark, photoID: oldID), "real quality failure identifies the old rejected photo, not the newest supplement")
        let teaching = try await V6ExampleRecognizer().recognize(photos: [badInput, nextInput], evidenceRound: 1)
        check(teaching == .quality(.blurry, photoID: newestID), "teaching fixture identifies its failed leaf photo")

        // The actual product lookup used by the view must tolerate absent content.
        let missing = V6ContentCatalog.load(source: V6DirectoryContentSource(directory: root.appendingPathComponent("missing-content")))
        check(missing.loadError != nil && missing.plants.isEmpty, "catalog load failure remains explicit")
        for mode in V6ExperienceMode.allCases {
            for category in V6BirdShopCategory.allCases {
                check(category.products(on: 0, mode: mode, catalog: missing).isEmpty, "\(mode) \(category) handles empty catalog without indexing")
            }
        }
        let firstPage = V6BirdShopCategory.seeds.pages(for: .competition).first!
        check(V6BirdShopCategory.seeds.products(on: -1, mode: .competition).map(\.kind) == firstPage.map(\.kind), "shop clamps a stale negative page")
        let lastPage = V6BirdShopCategory.seeds.pages(for: .competition).last!
        check(V6BirdShopCategory.seeds.products(on: Int.max, mode: .competition).map(\.kind) == lastPage.map(\.kind), "shop clamps a stale oversized page")

        // Confirmed evidence is immutable; retries may not silently reuse another result.
        let recognitionURL = root.appendingPathComponent("recognition.json")
        let recognition = V6ExperienceStore(defaults: defaults, saveURL: recognitionURL)
        let ginkgo = result("ginkgo_biloba", "银杏")
        let photo = V6ObservationPhoto(origin: .camera, imagePath: "Photos/source.jpg",
                                       cropRect: .init(CGRect(x: 0, y: 0, width: 0.5, height: 1)))
        let receipt = try recognition.confirmRealPlant(ginkgo, photos: [photo])
        let before = try Data(contentsOf: recognitionURL)
        let repeated = try recognition.confirmRealPlant(ginkgo, photos: [photo])
        check(repeated.archiveID == receipt.archiveID && repeated.rewardedSeed == nil, "unchanged confirmation is idempotent")
        let changedCrop = V6ObservationPhoto(id: photo.id, origin: photo.origin, imagePath: photo.imagePath,
                                             cropRect: .init(CGRect(x: 0.5, y: 0, width: 0.5, height: 1)))
        rejects("confirmed crop cannot silently change") { _ = try recognition.confirmRealPlant(ginkgo, photos: [changedCrop]) }
        rejects("confirmed species cannot silently change") {
            _ = try recognition.confirmRealPlant(result("taraxacum_mongolicum", "蒲公英"), photos: [changedCrop])
        }
        rejects("old evidence cannot be reused in a second confirmation") {
            _ = try recognition.confirmRealPlant(ginkgo, photos: [photo, .init(origin: .camera, imagePath: "Photos/new.jpg")])
        }
        check((try Data(contentsOf: recognitionURL)) == before && recognition.current.archives.count == 1,
              "rejected changes preserve archive, rewards and original evidence")

        // Replacing rejected evidence must also replace the persisted pending group.
        let pending = V6ExperienceStore(defaults: defaults, saveURL: root.appendingPathComponent("pending.json"))
        var rejected = V6ObservationPhoto(origin: .camera, imagePath: "Photos/bad.jpg")
        let group = UUID()
        rejected.recognitionGroupID = group
        var replacement = V6ObservationPhoto(origin: .camera, imagePath: "Photos/replacement.jpg")
        replacement.recognitionGroupID = group
        let unrelated = V6ObservationPhoto(origin: .library, imagePath: "Photos/unrelated.jpg")
        try pending.savePendingPhotos([rejected, unrelated])
        try pending.savePendingPhotos([replacement])
        check(!pending.current.pendingPhotos.contains { $0.id == rejected.id }, "saving repaired evidence replaces the old pending group")
        check(pending.current.pendingPhotos.contains { $0.id == unrelated.id }, "repair preserves unrelated pending discoveries")
        // Restored groups may still contain a rejected old item until confirmation.
        try pending.savePendingPhotos([rejected, replacement])
        _ = try pending.confirmRealPlant(ginkgo, photos: [replacement])
        check(pending.current.pendingPhotos.map(\.id) == [unrelated.id], "confirmation clears the entire repaired group only")
        let legacyPending = V6ObservationPhoto(origin: .camera, imagePath: "Photos/legacy-bad.jpg")
        replacement = V6ObservationPhoto(origin: .camera, imagePath: "Photos/legacy-replacement.jpg")
        replacement.recognitionGroupID = legacyPending.id
        try pending.savePendingPhotos([legacyPending])
        try pending.savePendingPhotos([replacement])
        check(!pending.current.pendingPhotos.contains { $0.id == legacyPending.id }, "legacy pending photo ID is respected as its group identity")

        // Free and directed revisits must retain separate claim identities.
        let letter = recognition.letters.first!
        try recognition.readLetter(letter.id)
        let free = V6ObservationPhoto(origin: .camera, imagePath: "Photos/free.jpg")
        try recognition.saveRevisit(free, archiveID: receipt.archiveID, note: "叶子仍然是绿色", change: "自由观察", intent: .free)
        check(!(recognition.current.experienceEvents ?? []).contains("letter-observation:\(letter.id)"), "free revisit does not claim a directed observation")
        check(!recognition.isLetterResolved(letter.id), "free revisit does not resolve a directed letter")
        var poisoned = recognition.current
        try recognition.saveTwinObservation(archiveID: receipt.archiveID, finding: "分身叶色变黄", letterID: letter.id)
        check(recognition.isVirtualRevisitCompleted(letter.id), "virtual observation remains available after free revisit")
        let virtualXP = recognition.current.totalExperience
        try recognition.saveTwinObservation(archiveID: receipt.archiveID, finding: "重复", letterID: letter.id)
        check(recognition.current.totalExperience == virtualXP, "virtual reward remains idempotent")
        poisoned.experienceEvents?.insert("letter-observation:\(letter.id)")
        let repaired = V6ExperienceStore(defaults: defaults, saveURL: try write(poisoned, named: "poisoned-free"))
        try repaired.saveTwinObservation(archiveID: receipt.archiveID, finding: "现在可以保存", letterID: letter.id)
        check(repaired.isVirtualRevisitCompleted(letter.id), "old free-revisit claim no longer blocks an unresolved finding")

        // Natural progression crossed by a care command still earns every milestone.
        for (threshold, stage) in [(15, "sprout"), (40, "sapling"), (80, "mature")] {
            var state = V6ExperienceSnapshot.formal
            state.contentSchemaVersion = 1
            var plant = V6GardenObject(kind: .sunflower, anchor: .init(column: 11, row: 8), growth: threshold - 1)
            plant.preciseGrowth = Double(plant.growth); plant.plantedAt = start; plant.growthUpdatedAt = start
            state.objects = [plant]; state.dugCells = plant.occupiedCells
            let now = start.addingTimeInterval(V6ProgressionPolicy.growthDuration(for: .sunflower) * 0.025)
            let store = V6ExperienceStore(defaults: defaults, saveURL: try write(state, named: "growth-\(threshold)"), now: { now })
            _ = try store.care(for: plant.id, fertilize: false)
            check((store.current.experienceEvents ?? []).contains("growth:sunflower:\(stage)"), "formal care credits passive \(stage) milestone")
            let earned = store.current.totalExperience
            try store.refreshGrowth(now: now.addingTimeInterval(61))
            check(store.current.totalExperience == earned, "formal \(stage) milestone is not repeated")
        }

        // Both placement APIs must exclude bag time and retain actual garden time.
        for useBagAPI in [false, true] {
            var clock = start
            var state = V6ExperienceSnapshot.formal
            state.contentSchemaVersion = 1
            var plant = V6GardenObject(kind: .sunflower, anchor: .init(column: 11, row: 8), growth: 14)
            plant.preciseGrowth = 14; plant.plantedAt = start; plant.growthUpdatedAt = start
            state.objects = [plant]; state.dugCells = plant.occupiedCells
            let url = try write(state, named: "bag-\(useBagAPI)")
            let store = V6ExperienceStore(defaults: defaults, saveURL: url, now: { clock })
            clock = start.addingTimeInterval(3600)
            try store.retrieve(plant.id)
            let stored = store.current.retrievedPlants![0]
            check(stored.growth > 14, "retrieval settles actual garden time before pausing")
            clock = clock.addingTimeInterval(72 * 3600)
            let reopened = V6ExperienceStore(defaults: defaults, saveURL: url, now: { clock })
            if useBagAPI { try reopened.placeFromBag(.sunflower, at: plant.anchor) }
            else { try reopened.place(.sunflower, at: plant.anchor) }
            try reopened.refreshGrowth()
            check(reopened.current.objects[0].growth == stored.growth, "\(useBagAPI) placement does not backfill bag growth")
            check(reopened.careState(for: reopened.current.objects[0]) != .paused, "bag time does not consume the formal care grace period")
            clock = clock.addingTimeInterval(3600)
            try reopened.refreshGrowth()
            check(reopened.current.objects[0].growth > stored.growth, "growth resumes after replanting")
        }
        var treeState = V6ExperienceSnapshot.formal
        treeState.contentSchemaVersion = 1
        var tree = V6GardenObject(kind: .ginkgo, anchor: .init(column: 3, row: 3))
        tree.plantedAt = start; tree.growthUpdatedAt = start
        tree.lastCareAt = start; tree.careCount = 1
        treeState.objects = [tree]; treeState.dugCells = tree.occupiedCells
        var treeTime = start.addingTimeInterval(3600)
        let treeStore = V6ExperienceStore(defaults: defaults, saveURL: try write(treeState, named: "tree-grace"), now: { treeTime })
        try treeStore.retrieve(tree.id)
        treeTime = treeTime.addingTimeInterval(72 * 3600)
        try treeStore.placeFromBag(.ginkgo, at: tree.anchor)
        let replanted = treeStore.current.objects[0]
        check(replanted.lastCareAt == start, "bag pause preserves the real care timestamp and cooldown history")
        check(treeStore.careState(for: replanted) == .growing, "expired cooldown is not extended by bag storage")
        treeTime = treeTime.addingTimeInterval(47 * 3600)
        try treeStore.refreshGrowth()
        check(treeStore.current.objects[0].growth < 100 && treeStore.careState(for: treeStore.current.objects[0]) == .paused,
              "formal no-care pause still applies after 48 active garden hours")
        _ = try treeStore.care(for: tree.id, fertilize: false)
        check(treeStore.current.objects[0].growthPausedDuration == 0, "new care starts a fresh grace period")

        // Even an unreadable competition JSON must not hide old media from reset.
        let formalURL = root.appendingPathComponent("formal.json")
        let competitionURL = root.appendingPathComponent("Competition/state.json")
        let comp = V6ExperienceStore(defaults: defaults, saveURL: formalURL, competitionSaveURL: competitionURL)
        let formalDraft = try comp.photoFiles.writeDraft(Data([4]), sessionID: UUID())
        let (_, formalPhotos) = try await comp.withStoredPhotos([.init(origin: .camera, imagePath: formalDraft)]) { try comp.savePendingPhotos($0) }
        let formalPhotoURL = comp.photoURL(formalPhotos[0])!
        comp.switchMode(to: .competition)
        let draft = try comp.photoFiles.writeDraft(Data([1, 2, 3]), sessionID: UUID())
        let (_, saved) = try await comp.withStoredPhotos([.init(origin: .camera, imagePath: draft)]) { try comp.savePendingPhotos($0) }
        let oldPhoto = comp.photoURL(saved[0])!
        let broken = Data("corrupt".utf8)
        try broken.write(to: competitionURL, options: .atomic)
        let damaged = V6ExperienceStore(defaults: defaults, saveURL: formalURL, competitionSaveURL: competitionURL)
        damaged.switchMode(to: .competition)
        let preservedSave = try Data(contentsOf: competitionURL)
        check(FileManager.default.fileExists(atPath: oldPhoto.path) && preservedSave == broken,
              "bad save and photos survive until explicit reset")
        try damaged.resetCompetitionProgress()
        check(!FileManager.default.fileExists(atPath: oldPhoto.path), "bad-save reset deletes old competition media")
        check(FileManager.default.fileExists(atPath: formalPhotoURL.path), "competition media cleanup preserves formal photos")
        check(damaged.current.pendingPhotos.isEmpty && damaged.current.competitionTimeOffset == 0, "bad-save reset remains usable")

        guard failures.isEmpty else { throw AuditFailure(failures: failures) }
        print("PASS: \(checks) audit regression checks; actual store on macOS, no simulator/device")
    }
}
