import Foundation

private struct Failure: Error { let message: String }
@main struct VerifyObservationRhythm {
    @MainActor static func main() throws {
        var count = 0
        func check(_ value: Bool, _ message: String) throws {
            guard value else { throw Failure(message: message) }; count += 1
        }
        func rejects(_ action: () throws -> Void, _ message: String) throws {
            do { try action() } catch { count += 1; return }; throw Failure(message: message)
        }
        func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text + "T12:00:00+08:00")! }
        let catalog = V6ContentCatalog.shared
        let ginkgo = catalog.task("ginkgo-leaf-color")!
        let rose = catalog.task("rose-flower-change")!
        let sunflower = catalog.task("sunflower-flowerhead")!
        let evidenceID = UUID()
        func signals(_ task: V6TaskDefinition, _ city: String?, _ stage: String?, _ recorded: String, _ now: String) -> [V6ObservationRhythm.Signal] {
            V6ObservationRhythm.signals(for: task, city: city, latest: .init(id: evidenceID, date: date(recorded), stageID: stage), now: date(now))
        }
        try check(signals(ginkgo, "杭州", nil, "2026-10-01", "2026-11-20").count == 1, "Hangzhou invitation")
        try check(signals(ginkgo, "上海市", nil, "2026-10-01", "2026-11-20").count == 1, "Shanghai invitation")
        try check(signals(ginkgo, "北京", nil, "2026-10-01", "2026-11-20").isEmpty, "no nationwide fallback")
        try check(signals(ginkgo, nil, nil, "2026-10-01", "2026-11-20").isEmpty, "city is required for calendar")
        try check(signals(ginkgo, "杭州", nil, "2026-10-01", "2026-12-16").isEmpty, "end boundary")
        try check(signals(ginkgo, "杭州", nil, "2026-12-08", "2026-12-15").count == 1, "inclusive last day and seven-day cooldown")
        try check(signals(ginkgo, "杭州", nil, "2026-11-20", "2026-11-20").isEmpty, "same-day encounter stays quiet")
        try check(signals(ginkgo, "杭州", nil, "2026-11-21", "2026-11-20").isEmpty, "future evidence rejected")
        try check(signals(ginkgo, "杭州", "yellow", "2026-11-15", "2026-11-25").isEmpty, "confirmed seasonal state suppresses same window")
        try check(signals(ginkgo, "杭州", "yellow", "2025-11-20", "2026-11-25").count == 1, "old evidence does not suppress next year")
        try check(signals(sunflower, "杭州", nil, "2026-05-01", "2026-06-01").allSatisfy { $0.cycleID.hasPrefix("checkin:") }, "no invented sunflower calendar")
        let followUp = signals(sunflower, nil, "bud", "2026-05-01", "2026-05-08")
        try check(followUp.count == 1 && followUp[0].cycleID == "evidence:\(evidenceID)" && followUp[0].suggestedStageID == "bud", "evidence invitation without advancing stage")
        try check(signals(sunflower, nil, "bud", "2026-05-01", "2026-05-31").allSatisfy { $0.cycleID.hasPrefix("checkin:") }, "stale evidence expires")
        try check(signals(rose, "上海", nil, "2026-03-01", "2026-05-10").first?.cycleID != signals(rose, "上海", nil, "2026-03-01", "2026-10-10").first?.cycleID, "rose flowering windows distinct")
        var crossing = ginkgo
        crossing.schedule = .init(windows: [.init(id: "winter", city: "杭州市", startMonthDay: 1201, endMonthDay: 115,
                                                  suggestedStageID: "yellow", sourceURLs: ["https://example.org"])], evidenceFollowUp: nil, quietDays: 7)
        try check(signals(crossing, "杭州", nil, "2026-10-01", "2026-12-20").first?.cycleID == signals(crossing, "杭州", nil, "2026-10-01", "2027-01-10").first?.cycleID, "cross-year cycle identity")
        try check(V6ObservationRhythm.dayKey(ISO8601DateFormatter().date(from: "2026-11-20T17:00:00Z")!) == "2026-11-21", "Shanghai timezone day boundary")

        let root = URL(fileURLWithPath: "/private/tmp/plantquest-rhythm-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        var now = date("2026-11-20")
        func archive(_ species: String, city: String? = "杭州市", stage: String? = nil, origin: V6PhotoOrigin = .camera,
                     recorded:String = "2026-11-01") -> V6PlantArchive {
            var photo = V6ObservationPhoto(origin: origin, imagePath: "/tmp/\(UUID()).jpg", capturedAt: date(recorded))
            photo.observedStageID = stage
            var archive = V6PlantArchive(species: species, nickname: "校园植物", isExample: false, isBoundToRealPlant: true, photos: [photo])
            archive.observationCity = city
            return archive
        }
        func store(_ archives: [V6PlantArchive], tasks: [V6TaskInstance] = [], active: UUID? = nil,
                   city:String = "", objects:[V6GardenObject] = []) throws -> (V6ExperienceStore, URL) {
            var snapshot = V6ExperienceSnapshot.formal
            snapshot.archives = archives; snapshot.objects = objects;snapshot.city = city
            snapshot.taskInstances = tasks; snapshot.activeInteractiveTaskID = active
            let url = root.appendingPathComponent("\(UUID()).json")
            try JSONEncoder().encode(snapshot).write(to: url)
            return (V6ExperienceStore(saveURL: url, now: { now }), url)
        }
        func seasonal(_ store: V6ExperienceStore) -> [V6TaskInstance] { (store.current.taskInstances ?? []).filter { $0.cycleID?.hasPrefix("window:") == true } }
        let a = archive("ginkgo"), b = archive("maple", city: "上海市")
        let (observing, url) = try store([a, b])
        try check(seasonal(observing).count == 2, "two species get archive-bound tasks")
        let initial = seasonal(observing)
        try check(initial.allSatisfy { $0.archiveID != nil && $0.triggerBasis != nil && $0.sourceEvidenceID != nil }, "frozen invitation provenance")
        try check(initial.filter { $0.highlightedAt != nil }.count == 1, "one proactive highlight per day")
        try check(observing.current.lastProactiveDay == "2026-11-20", "daily budget persisted")
        try observing.refreshObservationInvitations()
        try check(seasonal(observing) == initial, "reconcile idempotence")
        let reload = V6ExperienceStore(saveURL: url, now: { now })
        try check(reload.current.taskInstances == observing.current.taskInstances, "relaunch keeps queue and identity")
        let letterA = initial.first { $0.archiveID == a.id }!.issueLetterID
        let letterB = initial.first { $0.archiveID == b.id }!.issueLetterID
        try check(!observing.unreadArrivalLetterIDs.isEmpty, "arrival banner has actionable unread letters")
        try observing.beginObservation(letterID: letterA)
        try observing.saveObservationDraft(.init(note: "写到一半", organ: "叶片", stageID: "green"), archiveID: a.id, letterID: letterA, digital: true)
        try observing.beginObservation(letterID: letterB)
        try check(observing.current.activeInteractiveTaskID == observing.task(forLetter: letterB)?.id && observing.task(forLetter: letterA)?.pausedAt != nil, "switching pauses previous interactive task")
        try check(observing.observationDraft(archiveID: a.id, letterID: letterA, digital: true)?.note == "写到一半", "paused draft retained")
        let pausedReload = V6ExperienceStore(saveURL: url, now: { now })
        try check(pausedReload.current.activeInteractiveTaskID == nil && pausedReload.task(forLetter: letterB)?.pausedAt != nil, "relaunch pauses interaction without losing progress")
        now = date("2026-11-21")
        try observing.refreshObservationInvitations()
        try check(seasonal(observing).filter { $0.highlightedAt != nil }.count == 1, "interactive task blocks queue highlight")
        try observing.pauseObservation(letterID: letterB)
        try check(observing.current.activeInteractiveTaskID == nil && seasonal(observing).filter { $0.highlightedAt != nil }.count == 2, "pausing releases next daily invitation")
        try observing.skipObservation(letterID: letterA)
        let points = observing.current.points
        try observing.readLetter(letterA)
        try observing.saveTwinObservation(archiveID: a.id, finding: "黄色叶片", letterID: letterA, organ: "叶片", stageID: "yellow")
        try check(observing.current.points == points && observing.task(forLetter: letterA)?.virtualFinding == nil, "skipped task cannot reward")
        try observing.refreshObservationInvitations()
        try check(seasonal(observing).count == 2, "skipped cycle not reissued")
        try observing.updateObservationSettings(archiveID: a.id, city: "上海", paused: false)
        try check(seasonal(observing).count == 2, "changing city does not duplicate cycle")
        try rejects({ try observing.updateObservationSettings(archiveID: a.id, city: "北京", paused: false) }, "unsupported city accepted")
        now = date("2026-12-16")
        try observing.refreshObservationInvitations()
        try check(observing.task(forLetter: letterB)?.expiredAt != nil && !observing.canRespondToObservation(letterB), "window expiry stops directed responses")
        now = date("2027-11-20")
        try observing.refreshObservationInvitations()
        try check(seasonal(observing).count == 4 && seasonal(observing).filter { $0.isOpen }.count == 2, "new year issues only current cycles")

        now = date("2026-11-20")
        let (paused, _) = try store([archive("maple")])
        let pending = seasonal(paused).first!
        try paused.updateObservationSettings(archiveID: pending.archiveID!, city: "杭州", paused: true)
        try check(!paused.hasUnreadLetters, "paused archive does not show unread invitation badge")
        try check(paused.unreadArrivalLetterIDs.isEmpty, "paused archives do not trigger arrival banners")
        let noCity = archive("rose", city: nil)
        let (manual, manualURL) = try store([noCity])
        try check((manual.current.taskInstances ?? []).isEmpty, "no invented city or stage")
        let manualID = try manual.requestObservation(archiveID: noCity.id, definitionID: rose.id)
        try check(try manual.requestObservation(archiveID: noCity.id, definitionID: rose.id) == manualID, "manual topic idempotence")
        try manual.readLetter(manualID)
        try rejects({ try manual.saveTwinObservation(archiveID:noCity.id,finding:"不能预览未开放的花蕾",letterID:manualID,organ:"花",stageID:"bud") },"manual topic bypassed stage availability")
        try check(manual.current.twinStateEstimates?[noCity.id]?.isEmpty == true, "digital finding is not field evidence")
        let record = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/\(UUID()).jpg", capturedAt: now)
        try manual.saveRevisit(record, archiveID: noCity.id, note: "这株有紧紧合着的花蕾", change: "有新的变化", intent: .flower, letterID: manualID, organ: "花", observedStageID: "bud")
        let afterRecord = manual.current.points
        try check(manual.current.twinStateEstimates?[noCity.id]?["flower"]?.isPrediction == false, "field confirmation updates same archive only")
        try manual.saveRevisit(record, archiveID: noCity.id, note: "重复", change: "有新的变化", intent: .flower, letterID: manualID, organ: "花", observedStageID: "bud")
        try check(manual.current.points == afterRecord, "onsite reward deduplicated")
        let manualReload = V6ExperienceStore(saveURL: manualURL, now: { now })
        try check(manualReload.current.archives[0].photos.last?.observedStageID == "bud", "field stage survives relaunch")
        now = date("2026-11-26")
        try manual.refreshObservationInvitations()
        try check(manual.current.taskInstances?.count == 1, "not early evidence follow-up")
        now = date("2026-11-27")
        try manual.refreshObservationInvitations()
        let evidenceTask = manual.current.taskInstances!.first { $0.cycleID?.hasPrefix("evidence:") == true }!
        try check(evidenceTask.archiveID == noCity.id && evidenceTask.suggestedStageID == "bud", "seven-day follow-up remains neutral")
        let libraryRecord = V6ObservationPhoto(origin: .library, imagePath: "/tmp/\(UUID()).jpg", capturedAt: now)
        try manual.saveRevisit(libraryRecord, archiveID: noCity.id, note: "补充", change: "有新的变化", intent: .flower, letterID: evidenceTask.issueLetterID, organ: "花", observedStageID: "flower")
        try check(manual.current.archives[0].photos.last?.observedStageID == nil && manual.task(forLetter: evidenceTask.issueLetterID)?.realRecordID == nil, "library cannot confirm field state or resolve task")
        let unclear = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/\(UUID()).jpg", capturedAt: now)
        try rejects({ try manual.saveRevisit(unclear, archiveID: noCity.id, note: "看不清", change: "这次没看清", intent: .flower, letterID: evidenceTask.issueLetterID, organ: "花", observedStageID: "flower") }, "uncertain outcome cannot assert stage")
        try manual.saveRevisit(unclear, archiveID: noCity.id, note: "看不清花的样子", change: "这次没看清", intent: .flower, letterID: evidenceTask.issueLetterID, organ: "花")
        now = date("2026-12-04")
        try manual.refreshObservationInvitations()
        try check(manual.current.taskInstances?.count == 2, "uncertain latest response does not recycle old stage into new invitations")
        now = date("2026-11-20")
        let confirmedArchive = archive("maple")
        let (confirmed, _) = try store([confirmedArchive])
        let queued = seasonal(confirmed).first!
        let newPhoto = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/\(UUID()).jpg", capturedAt: now)
        try confirmed.saveRevisit(newPhoto, archiveID: confirmedArchive.id, note: "现场叶片已变色", change: "自由观察", intent: .free, organ: "叶片", observedStageID: "autumn")
        try check(confirmed.task(forLetter: queued.issueLetterID)?.expiredAt != nil, "new confirmation cancels obsolete seasonal prompt")
        try check(confirmed.current.twinStateEstimates?[confirmedArchive.id]?["leaf"]?.isPrediction == false, "confirmed state overrides prediction")
        let (libraryOnly, _) = try store([archive("maple", stage: "autumn", origin: .library)])
        try check(seasonal(libraryOnly).isEmpty && libraryOnly.current.twinStateEstimates?.isEmpty == true, "library-only archive supplies no automatic field evidence")

        // Ownership, real observations and the selected city's authored window
        // govern every stage entry point; a task or catalog alone grants none.
        now = date("2026-11-04")
        let maple = archive("maple",city:nil,stage:"green",recorded:"2026-10-01")
        let (hangzhou, _) = try store([maple],city:"杭州市")
        let (shanghai, _) = try store([maple],city:"上海市")
        try check(hangzhou.ownedTwinArchives.map(\.id) == [maple.id] && hangzhou.ownedTwinGardenKinds.isEmpty,"catalog species do not appear without ownership")
        let hzAccess = hangzhou.twinStageAccess(archiveID:maple.id)
        let shAccess = shanghai.twinStageAccess(archiveID:maple.id)
        try check(hzAccess.currentStageID == "green" && !hzAccess.stageIDs.contains("autumn"),"Hangzhou cannot preview autumn before its window")
        try check(shAccess.currentStageID == "autumn" && shAccess.stageIDs == ["green","autumn"],"Shanghai seasonal stage is shown together with its delivered letter")
        try check(seasonal(shanghai).count == 1 && seasonal(hangzhou).isEmpty,"home city also drives invitation windows")
        try check(!shAccess.stageIDs.contains("fruit") && !shAccess.stageIDs.contains("bare"),"unrecorded fruit and later winter remain locked")
        try check(shanghai.twinStageAccess(archiveID:UUID()).stageIDs.isEmpty && shanghai.twinStageAccess(gardenKind:.rose).stageIDs.isEmpty,"unowned deep links have no stages")
        var placeholder = maple;placeholder.isBoundToRealPlant = false
        let (unbound, _) = try store([placeholder])
        try check(unbound.ownedTwinArchives.isEmpty,"unbound placeholders do not acquire a twin")
        var recent = archive("maple",city:nil,stage:"green",recorded:"2026-11-03")
        recent.photos[0].isRevisit = true
        let (onsite, _) = try store([recent],city:"上海市")
        try check(onsite.twinStageAccess(archiveID:recent.id).currentStageID == "green","new onsite confirmation overrides seasonal prediction")
        let young = V6GardenObject(kind:.maple,anchor:.init(column:7,row:7),growth:0)
        let (youngGarden, _) = try store([],city:"上海市",objects:[young])
        try check(youngGarden.ownedTwinGardenKinds.isEmpty && youngGarden.twinStageAccess(gardenKind:.maple).stageIDs == ["sapling"],"garden seedlings retain growth references without acquiring real plant twins")
        var grown = young;grown.growth = 100
        let (grownGarden, _) = try store([],city:"上海市",objects:[grown])
        try check(grownGarden.twinStageAccess(gardenKind:.maple).currentStageID == "autumn","mature garden twin follows selected city window")
        now = date("2026-12-16")
        try shanghai.refreshObservationInvitations()
        try check(shanghai.twinStageAccess(archiveID:maple.id).stageIDs == ["green", "autumn"],"a delivered seasonal change persists until a field correction without unlocking unseen future stages")

        for plant in catalog.plants {
            let anchors = (plant.twinStages ?? []).map { $0.groundAnchor ?? [180,360] }
            let placement = V6TwinStagePlacement(width:300,height:320,anchors:anchors)
            for anchor in anchors {
                let origin = placement.origin(anchor:anchor)
                try check(abs(origin.x + anchor[0] * placement.scale - placement.groundX) < 0.0001 &&
                          abs(origin.y + anchor[1] * placement.scale - placement.groundY) < 0.0001,"stage roots share one ground anchor")
            }
        }

        now = date("2026-11-20")
        let environment = catalog.task("sunflower-environment") ?? catalog.tasks.first { $0.template == .environmentAdjustment }!
        let env = V6TaskInstance(definition: environment, plantID: UUID(), issuedAt: now)
        let (combined, _) = try store([archive("maple")], tasks: [env])
        try check(combined.current.highlightedLetterID == env.issueLetterID && seasonal(combined).allSatisfy { $0.highlightedAt == nil }, "environment takes shared daily budget first")
        try check(combined.unreadArrivalLetterIDs.contains(env.issueLetterID), "environment letters share the prominent arrival banner")
        try combined.readEnvironmentLetter(env.issueLetterID)
        try check(!combined.unreadArrivalLetterIDs.contains(env.issueLetterID), "read letters no longer appear in the arrival reminder")
        combined.inspectEnvironmentPlant()
        try check(combined.current.activeInteractiveTaskID == env.id, "environment inspection uses same interaction slot")
        combined.pauseEnvironmentInspection()
        try check(combined.current.activeInteractiveTaskID == nil, "closing environment inspection releases slot")
        print("PASS: \(count) observation rhythm/store checks; no simulator or device")
    }
}
