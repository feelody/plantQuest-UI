import Foundation

// Compiled against the real store and task sources by verify-local-state.py.
// UI-only avatar image payloads are excluded; no simulator or UI is launched.
struct Fail: Error { let message:String }
@main struct Check {
    @MainActor static func main() async throws {
        var checks=0
        func check(_ value:Bool,_ message:String) throws { guard value else { throw Fail(message:message) }; checks += 1 }
        try check(V6ContentCatalog.shared.plants.count == 14, "bundled native catalog")
        let root=URL(fileURLWithPath:"/private/tmp/plantquest-native-state-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let url=root.appendingPathComponent("formal.json")
        var old=V6ExperienceSnapshot.formal
        old.points=777;old.experience=321;old.level=6
        let unknown=V6GardenObjectKind(rawValue:"retired-species")!
        old.inventory[unknown]=2
        let photo=V6ObservationPhoto(origin:.camera,imagePath:"/tmp/old.jpg")
        old.archives=[.init(species:"ginkgo",nickname:"校门银杏",isExample:false,isBoundToRealPlant:true,photos:[photo])]
        old.readLetterIDs=[photo.id];old.modelObservations=[photo.id:"变黄了"];old.experienceEvents=["letter-observation:\(photo.id)"]
        let bytes=try JSONEncoder().encode(old);try bytes.write(to:url)
        let store=V6ExperienceStore(saveURL:url)
        try check(store.current.points==777 && store.current.inventory[unknown]==2,"legacy assets")
        try check(store.current.taskInstances?.first?.issueLetterID==photo.id,"legacy letter UUID")
        try check(store.current.taskInstances?.first?.virtualFinding=="变黄了","legacy progress")
        try check(try Data(contentsOf:url.appendingPathExtension("pre-content-backup"))==bytes,"original backup")
        try store.saveTwinObservation(archiveID:old.archives[0].id,finding:"重复")
        try check(store.current.points==777 && store.pendingRewards.isEmpty,"legacy duplicate claim")
        let resumed=V6ExperienceStore(saveURL:url)
        try check(resumed.current.taskInstances==store.current.taskInstances,"stable reload")
        let rewardURL=root.appendingPathComponent("reward.json")
        let reward=V6ExperienceStore(saveURL:rewardURL)
        try check(reward.finishGinkgoExample(),"first exploration")
        let receipt=reward.pendingRewards.first!
        try check(receipt.points==80 && receipt.experience==25,"first reward")
        let reopened=V6ExperienceStore(saveURL:rewardURL)
        try check(reopened.pendingRewards.first?.id==receipt.id,"persisted outbox")
        _=reopened.finishGinkgoExample()
        try check(reopened.pendingRewards.count==1,"no repeat receipt")
        reopened.collectReward()
        try check(V6ExperienceStore(saveURL:rewardURL).pendingRewards.isEmpty,"persisted collection")
        let failedURL=root.appendingPathComponent("failed-confirm.json")
        let failedConfirm=V6ExperienceStore(saveURL:failedURL);_ = failedConfirm.finishGinkgoExample()
        let pendingID=failedConfirm.pendingRewards.first!.id
        try FileManager.default.removeItem(at:failedURL)
        try FileManager.default.createDirectory(at:failedURL,withIntermediateDirectories:true)
        try check(!failedConfirm.collectReward() && failedConfirm.pendingRewards.first?.id==pendingID,"failed confirmation retains receipt")
        try check(failedConfirm.current.points==80,"failed confirmation cannot recredit")
        let badURL=root.appendingPathComponent("bad.json");let bad=Data("bad-save".utf8);try bad.write(to:badURL)
        let badStore=V6ExperienceStore(saveURL:badURL)
        try check(!badStore.finishGinkgoExample() && badStore.pendingRewards.isEmpty,"failed save cannot credit")
        try check(try Data(contentsOf:badURL)==bad,"bad save untouched")
        let orphanURL=root.appendingPathComponent("orphan.json")
        var orphan=V6ExperienceSnapshot.formal;orphan.points=520;orphan.level=5;orphan.experience=220
        var orphanPlant=V6GardenObject(kind:.sunflower,anchor:.init(column:11,row:8));orphanPlant.growth=100
        orphan.objects=[orphanPlant];orphan.dugCells=orphanPlant.occupiedCells
        var orphanEvent=V6GardenEnvironmentEvent(plantID:orphanPlant.id);orphanEvent.adjustedAt=Date.now
        orphan.environmentEvent=orphanEvent;orphan.experienceEvents=["environment:\(orphanEvent.id)"]
        try JSONEncoder().encode(orphan).write(to:orphanURL)
        let recoveredReceipt=V6ExperienceStore(saveURL:orphanURL)
        try check(recoveredReceipt.pendingRewards.count==1 && recoveredReceipt.current.points==520,"legacy orphan receipt")
        let recoveryReceiptID=recoveredReceipt.pendingRewards[0].id
        let restoredReceipt=V6ExperienceStore(saveURL:orphanURL)
        try check(restoredReceipt.pendingRewards.first?.id==recoveryReceiptID,"legacy receipt stable")
        restoredReceipt.collectReward()
        try check(restoredReceipt.current.environmentEvent?.recoveryStartedAt != nil && restoredReceipt.current.points==520,"legacy recovery unblocked without recredit")
        let envURL=root.appendingPathComponent("environment.json")
        var state=V6ExperienceSnapshot.formal;state.points=500;state.level=5;state.experience=200
        let wet=V6GardenCell(column:6,row:8);let dry=V6GardenCell(column:11,row:8)
        var plant=V6GardenObject(kind:.sunflower,anchor:wet);plant.growth=100;state.objects=[plant];state.dugCells=[wet]
        try JSONEncoder().encode(state).write(to:envURL)
        let environment=V6ExperienceStore(saveURL:envURL)
        try environment.updateEnvironmentLayout([wet:.init(wetSoil:true)])
        try check(environment.environmentLetters.count==1 && environment.pendingRewards.isEmpty,"formal issue without reward")
        let letter=environment.environmentLetters[0]
        try environment.readEnvironmentLetter(letter.id);environment.inspectEnvironmentPlant()
        try check(environment.current.points==500,"formal read without reward")
        let inspectionRequest = environment.environmentInspectionRequestID
        environment.inspectEnvironmentPlant()
        try check(inspectionRequest != nil && environment.environmentInspectionRequestID != inspectionRequest,"reopening inspection request")
        try environment.move(plant.id,to:dry)
        try check(environment.current.points==520 && environment.current.totalExperience==220,"formal adjustment credit")
        try check(environment.pendingRewards.first?.taskIDs==[letter.taskID!],"task outbox linkage")
        try environment.move(plant.id,to:wet);try environment.move(plant.id,to:dry)
        try check(environment.pendingRewards.count==1 && environment.current.points==520,"formal adjustment once")
        let envResume=V6ExperienceStore(saveURL:envURL)
        try check(envResume.pendingRewards.first?.id==environment.pendingRewards.first?.id,"formal outbox reload")
        let start=Date.now;envResume.collectReward(now:start);envResume.refreshDemoTwoRecovery(now:start.addingTimeInterval(86400))
        try check(envResume.environmentLetters.count==2 && envResume.pendingRewards.isEmpty,"formal recovery and retained letters")
        try check(V6ExperienceStore(saveURL:envURL).environmentLetters.count==2,"recovery letter reload")
        let demo=V6ExperienceStore(saveURL:root.appendingPathComponent("demo.json"));demo.switchMode(to:.demoTwo)
        let event=demo.current.environmentEvent!;try demo.move(event.plantID,to:dry)
        try check(demo.current.points==10019 && demo.pendingRewards.count==1,"demo same engine reward")
        demo.collectReward(now:start);demo.refreshDemoTwoRecovery(now:start.addingTimeInterval(7.5))
        try check(demo.demoTwoRecoveryProgress==0.5,"demo accelerated recovery")
        demo.refreshDemoTwoRecovery(now:start.addingTimeInterval(15))
        try check(demo.environmentLetters.count==2,"demo retained letters")
        demo.switchMode(to:.formal)
        try check(demo.environmentLetters.isEmpty && demo.pendingRewards.isEmpty,"mode isolation")
        // Formal care: shared per-plant schedule, persisted independently of rewards.
        let careURL=root.appendingPathComponent("care.json")
        var careSeed=V6ExperienceSnapshot.formal
        let carePlant=V6GardenObject(kind:.sunflower,anchor:dry)
        let otherPlant=V6GardenObject(kind:.sunflower,anchor:.init(column:13,row:8))
        careSeed.objects=[carePlant,otherPlant];careSeed.dugCells=[dry,otherPlant.anchor]
        try JSONEncoder().encode(careSeed).write(to:careURL)
        let care=V6ExperienceStore(saveURL:careURL)
        let midnight=Calendar.current.startOfDay(for:Date.now)
        var careTime=midnight
        try care.care(for:carePlant.id,fertilize:false,now:careTime)
        // Ten minutes after the first action must be allowed, not the old fifteen.
        careTime=careTime.addingTimeInterval(600)
        try care.care(for:carePlant.id,fertilize:true,now:careTime)
        for delay in [1800.0,5400,16200,48600] {
            let before=care.current
            do {
                try care.care(for:carePlant.id,fertilize:false,now:careTime.addingTimeInterval(delay-1))
                throw Fail(message:"care allowed before cooldown boundary")
            } catch V6GardenCommandError.cooldown {}
            try check(care.current.objects==before.objects && care.current.points==before.points
                      && care.current.experienceEvents==before.experienceEvents
                      && care.current.pendingRewardReceipts?.map(\.id)==before.pendingRewardReceipts?.map(\.id),"rejected care is atomic")
            careTime=careTime.addingTimeInterval(delay)
            try care.care(for:carePlant.id,fertilize:false,now:careTime)
        }
        try check(care.current.objects.first!.careCount==6,"six shared care actions")
        let careReload=V6ExperienceStore(saveURL:careURL)
        do { try careReload.care(for:carePlant.id,fertilize:true,now:careTime); throw Fail(message:"reload lost cooldown") }
        catch V6GardenCommandError.cooldown {}
        try careReload.care(for:otherPlant.id,fertilize:true,now:careTime)
        try check(careReload.current.objects.last!.careCount==1,"separate plants have separate cooldowns")
        try careReload.retrieve(carePlant.id)
        try careReload.placeFromBag(.sunflower,at:dry)
        try check(careReload.current.objects.first { $0.id==carePlant.id }?.careCount==6,"retrieve retains care count")
        do { try careReload.care(for:carePlant.id,fertilize:false,now:careTime); throw Fail(message:"retrieval bypassed cooldown") }
        catch V6GardenCommandError.cooldown {}
        let reset=midnight.addingTimeInterval(23*3600+59*60)
        do { try careReload.care(for:carePlant.id,fertilize:false,now:reset.addingTimeInterval(-1)); throw Fail(message:"reset a second early") }
        catch V6GardenCommandError.cooldown {}
        try careReload.care(for:carePlant.id,fertilize:true,now:reset)
        try check(careReload.current.objects.first { $0.id==carePlant.id }?.careCount==1,"23:59 cycle reset")
        do { try careReload.care(for:carePlant.id,fertilize:false,now:reset.addingTimeInterval(59)); throw Fail(message:"midnight double reset") }
        catch V6GardenCommandError.cooldown {}
        let capURL=root.appendingPathComponent("care-cap.json")
        var capSeed=V6ExperienceSnapshot.formal
        capSeed.earnedBadgeIDs=["album-09"]
        capSeed.objects=(0..<11).map { V6GardenObject(kind:.sunflower,anchor:.init(column:$0,row:12)) }
        try JSONEncoder().encode(capSeed).write(to:capURL)
        let cap=V6ExperienceStore(saveURL:capURL)
        for object in capSeed.objects { try cap.care(for:object.id,fertilize:false,now:midnight) }
        try check(cap.current.points==capSeed.points+20 && cap.current.objects.allSatisfy { $0.growth==4 },"formal cap does not block care")
        try check(cap.pendingRewards.count==1,"later care has no repeated modal")
        try cap.care(for:capSeed.objects[0].id,fertilize:true,now:midnight.addingTimeInterval(600))
        try check(cap.current.points==capSeed.points+20 && cap.current.objects[0].growth>=10,"capped care still grows")
        var legacyCare=V6GardenObject(kind:.sunflower,anchor:dry,lastCareAt:midnight)
        legacyCare.careCount=nil;legacyCare.careDay=nil
        try check(legacyCare.nextCareAt(at:midnight)==midnight.addingTimeInterval(600),"legacy timestamp without count")
        // Mature plants follow the same availability; demos remain unrestricted.
        var mature=V6GardenObject(kind:.sunflower,anchor:dry,growth:100,lastCareAt:careTime)
        mature.careCount=6
        try check(mature.careState(at:careTime) == .cooldown,"mature UI follows shared cooldown")
        let demoCare=V6ExperienceStore(saveURL:root.appendingPathComponent("demo-care.json"));demoCare.switchMode(to:.demoTwo)
        let demoPlant=demoCare.current.objects.first { $0.kind.isPlant }!
        let demoPoints=demoCare.current.points
        for _ in 0..<12 { try demoCare.care(for:demoPlant.id,fertilize:false,now:midnight) }
        try check(demoCare.current.points==demoPoints+20,"demo no cooldown, global twenty point cap")
        // Real file lifecycle: no UIKit encoding is used by this macOS harness.
        let files = V6PhotoFiles(photos: root.appendingPathComponent("photo-flow/Photos"))
        let session = UUID()
        let staged = try files.writeDraft(Data([1,2,3]), sessionID: session)
        try check(staged.hasPrefix("PhotoDrafts/") && files.resolve(staged) != nil, "relative draft reference")
        try check(files.resolve("Photos/../outside.jpg") == nil && files.resolve("PhotoDrafts//bad.jpg") == nil, "reject path traversal")
        let stagedPhoto = V6ObservationPhoto(origin: .camera, imagePath: staged)
        let photoStore = V6ExperienceStore(saveURL: root.appendingPathComponent("photo-flow/formal.json"), photoDirectory: files.photos)
        let (_, committedPhotos) = try await photoStore.withStoredPhotos([stagedPhoto]) { try photoStore.savePendingPhotos($0) }
        try check(committedPhotos[0].imagePath.hasPrefix("Photos/"), "pending promotes relative file")
        let savedURL = files.resolve(committedPhotos[0].imagePath)!
        try check(FileManager.default.fileExists(atPath: savedURL.path), "promoted photo exists")
        await V6PhotoStorage.discardSession(session, files: files)
        try check(!FileManager.default.fileExists(atPath: files.resolve(staged)!.path), "exit deletes draft including unreferenced writes")
        try check(FileManager.default.fileExists(atPath: savedURL.path), "exit preserves pending photo")
        let photoReload = V6ExperienceStore(saveURL: root.appendingPathComponent("photo-flow/formal.json"), photoDirectory: files.photos)
        try check(photoReload.current.pendingPhotos[0].imagePath == committedPhotos[0].imagePath, "resume pending after relaunch")
        let (_, again) = try await photoReload.withStoredPhotos(committedPhotos) { try photoReload.savePendingPhotos($0) }
        try check(again[0].imagePath == committedPhotos[0].imagePath && photoReload.current.pendingPhotos.count == 1, "repeat pending save reuses file and record")
        do {
            _ = try await V6PhotoStorage.saveAsync(Data([4]), files: files, sessionID: session)
            throw Fail(message: "closed session accepts late writer")
        } catch is CancellationError {}
        try check(!FileManager.default.fileExists(atPath: files.drafts.appendingPathComponent(session.uuidString).path), "closed session cannot recreate directory")
        let abandonedSession = UUID()
        _ = try await V6PhotoStorage.saveAsync(Data([4,5]), files: files, sessionID: abandonedSession)
        await V6PhotoStorage.discardSession(abandonedSession, files: files)
        try check(!FileManager.default.fileExists(atPath: files.drafts.appendingPathComponent(abandonedSession.uuidString).path), "completed write without photo record cleaned on exit")
        let queuedSession = UUID()
        let queuedWrites = (0..<8).map { _ in Task { try await V6PhotoStorage.saveAsync(Data([1]), files: files, sessionID: queuedSession) } }
        await V6PhotoStorage.discardSession(queuedSession, files: files)
        for queued in queuedWrites {
            do { _ = try await queued.value } catch is CancellationError {}
        }
        try check(!FileManager.default.fileExists(atPath: files.drafts.appendingPathComponent(queuedSession.uuidString).path), "queued writers cannot leave files after session close")
        let failedSession = UUID()
        let retryDraft = try files.writeDraft(Data([5,6]), sessionID: failedSession)
        let block = root.appendingPathComponent("blocked-photo-save")
        try Data([1]).write(to: block)
        let failing = V6ExperienceStore(saveURL: block.appendingPathComponent("formal.json"), photoDirectory: files.photos)
        let beforeFiles = try FileManager.default.contentsOfDirectory(atPath: files.photos.path).count
        do {
            _ = try await failing.withStoredPhotos([.init(origin: .camera, imagePath: retryDraft)]) { try failing.savePendingPhotos($0) }
            throw Fail(message: "blocked snapshot saved")
        } catch is CocoaError {}
        let afterFiles = try FileManager.default.contentsOfDirectory(atPath: files.photos.path).count
        try check(afterFiles == beforeFiles, "snapshot failure rolls back new formal file")
        try check(FileManager.default.fileExists(atPath: files.resolve(retryDraft)!.path), "failed save keeps retry draft")
        try check(failing.current.pendingPhotos.isEmpty && failing.pendingRewards.isEmpty, "failed save has no record or reward")
        let cancelledSession = UUID()
        let cancelled = Task {
            try Task.checkCancellation()
            return try await V6PhotoStorage.saveAsync(Data([7]), files: files, sessionID: cancelledSession)
        }
        cancelled.cancel()
        do { _ = try await cancelled.value; throw Fail(message: "cancelled photo written") } catch is CancellationError {}
        await V6PhotoStorage.discardSession(cancelledSession, files: files)
        try check(!FileManager.default.fileExists(atPath: files.drafts.appendingPathComponent(cancelledSession.uuidString).path), "cancelled write leaves no draft")
        // Restored container: old absolute path resolves to the existing filename.
        let legacyPath = "/missing-old-container/Library/Application Support/PlantQuestV6/Photos/\(savedURL.lastPathComponent)"
        try check(files.resolve(legacyPath) == savedURL && files.migratedReference(legacyPath) == committedPhotos[0].imagePath, "legacy absolute path recovers in new container")
        var legacyPhotos = V6ExperienceSnapshot.formal
        legacyPhotos.pendingPhotos = [.init(origin: .camera, imagePath: legacyPath)]
        let migrationURL = root.appendingPathComponent("photo-flow/legacy.json")
        try JSONEncoder().encode(legacyPhotos).write(to: migrationURL)
        let migrated = V6ExperienceStore(saveURL: migrationURL, photoDirectory: files.photos)
        try check(migrated.current.pendingPhotos[0].imagePath == committedPhotos[0].imagePath, "snapshot path migration")
        try check(FileManager.default.fileExists(atPath: migrationURL.appendingPathExtension("pre-content-backup").path), "migration keeps original backup")
        let missing = "/missing-old-container/Photos/not-restored.jpg"
        try check(files.migratedReference(missing) == missing, "missing reference retained")
        // Old orphans only: protected and recent files survive the sweep.
        let oldDate = Date.now.addingTimeInterval(-7200)
        let orphanFile = files.photos.appendingPathComponent("orphan.jpg")
        try Data([8]).write(to: orphanFile)
        for url in [orphanFile, savedURL] { try FileManager.default.setAttributes([.modificationDate: oldDate], ofItemAtPath: url.path) }
        try files.cleanOrphans(references: committedPhotos.map(\.imagePath) + [retryDraft], olderThan: Date.now.addingTimeInterval(-3600))
        try check(!FileManager.default.fileExists(atPath: orphanFile.path), "startup sweep removes old orphan")
        try check(FileManager.default.fileExists(atPath: savedURL.path) && FileManager.default.fileExists(atPath: files.resolve(retryDraft)!.path), "sweep protects referenced files")
        let fresh = files.photos.appendingPathComponent("recent.jpg")
        try Data([9]).write(to: fresh)
        try files.cleanOrphans(references: committedPhotos.map(\.imagePath), olderThan: Date.now.addingTimeInterval(-3600))
        try check(FileManager.default.fileExists(atPath: fresh.path), "grace period protects active promotion")
        // Prototype identity is separate from garden mode and contains no password.
        let suite = "plantquest.session-test.\(UUID().uuidString)"
        let sessionDefaults = UserDefaults(suiteName: suite)!
        defer { sessionDefaults.removePersistentDomain(forName: suite) }
        let loginURL = root.appendingPathComponent("login/formal.json")
        let login = V6ExperienceStore(defaults: sessionDefaults, saveURL: loginURL)
        try check(!login.isSignedInThisRun, "fresh launch has no session")
        login.switchMode(to: .demoTwo); login.switchMode(to: .formal)
        try check(!login.isSignedInThisRun, "mode switch cannot authenticate")
        login.completeLocalSignIn(name: "  学长  ")
        try check(login.signedInAccount == "学长", "prototype session captures account label")
        login.completeLocalSignIn(name: "  ")
        try check(login.signedInAccount == "学长", "empty sign-in cannot overwrite session")
        _ = login.finishGinkgoExample()
        let progress = login.current.points
        let authenticated = V6ExperienceStore(defaults: sessionDefaults, saveURL: loginURL)
        try check(authenticated.isSignedInThisRun, "session restored independently of mode")
        authenticated.switchMode(to: .demoTwo)
        try check(authenticated.signedInAccount == "学长", "demo leaves formal session intact")
        authenticated.signOut()
        let signedOut = V6ExperienceStore(defaults: sessionDefaults, saveURL: loginURL)
        try check(!signedOut.isSignedInThisRun && signedOut.current.points == progress, "sign-out preserves formal garden")
        let clearingFiles = V6PhotoFiles(photos: root.appendingPathComponent("clear/Photos"))
        let clearingURL = root.appendingPathComponent("clear/formal.json")
        let clearing = V6ExperienceStore(defaults: sessionDefaults, saveURL: clearingURL, photoDirectory: clearingFiles.photos)
        clearing.completeLocalSignIn(name: "学长")
        _ = clearing.finishGinkgoExample()
        _ = try clearingFiles.writeDraft(Data([1]), sessionID: UUID())
        try FileManager.default.createDirectory(at: clearingFiles.photos, withIntermediateDirectories: true)
        try Data([2]).write(to: clearingFiles.photos.appendingPathComponent("photo.jpg"))
        let clearingBackup = clearingURL.appendingPathExtension("pre-content-backup")
        try JSONEncoder().encode(clearing.current).write(to: clearingBackup)
        try clearing.clearFormalProgress()
        try check(!FileManager.default.fileExists(atPath: clearingFiles.photos.path) && !FileManager.default.fileExists(atPath: clearingFiles.drafts.path), "clear removes photos and draft directory")
        try check(!FileManager.default.fileExists(atPath: clearingBackup.path) && !FileManager.default.fileExists(atPath: clearingURL.path), "clear removes recovery backup and snapshot")
        try check(!clearing.isSignedInThisRun && clearing.current.archives.isEmpty, "clear signs out and resets formal progress")
        let auth = V6LocalAuthenticationService()
        try await auth.authorize(.init(flow: .login, account: "a", password: "anything"))
        for flow in [V6AuthenticationRequest.Flow.register, .resetPassword] {
            do { try await auth.authorize(.init(flow: flow, account: "a", password: "p")); throw Fail(message: "unsupported auth flow succeeded") }
            catch V6AuthenticationError.unavailableFlow { checks += 1 }
        }
        do { try await auth.authorize(.init(flow: .login, account: "", password: "p")); throw Fail(message: "empty account accepted") }
        catch V6AuthenticationError.missingAccount { checks += 1 }
        do { try await auth.authorize(.init(flow: .login, account: "a", password: "")); throw Fail(message: "empty password accepted") }
        catch V6AuthenticationError.missingPassword { checks += 1 }
        // Page 13: both paths retain evidence, drafts and exactly-once rewards.
        let observationURL = root.appendingPathComponent("observations.json")
        var observationState = V6ExperienceSnapshot.formal
        let archiveA = V6PlantArchive(species: "ginkgo", nickname: "校门银杏", isExample: false, isBoundToRealPlant: true,
                                      photos: [.init(origin: .camera, imagePath: "/tmp/first-a.jpg")])
        let archiveB = V6PlantArchive(species: "ginkgo", nickname: "操场银杏", isExample: false, isBoundToRealPlant: true,
                                      photos: [.init(origin: .camera, imagePath: "/tmp/first-b.jpg")])
        observationState.archives = [archiveA, archiveB]
        observationState.archives[0].photos[0].observedStageID = "yellow"
        try JSONEncoder().encode(observationState).write(to: observationURL)
        let observing = V6ExperienceStore(saveURL: observationURL)
        let invitation = observing.letters.first { $0.archiveID == archiveA.id }!
        try observing.readLetter(invitation.id)
        let modelDraft = V6ObservationDraft(note: "我还没看清叶缘", organ: "叶片", stageID: "yellow")
        try observing.saveObservationDraft(modelDraft, archiveID: archiveA.id, letterID: invitation.id, digital: true)
        let restoredDraft = V6ExperienceStore(saveURL: observationURL)
        try check(restoredDraft.observationDraft(archiveID: archiveA.id, letterID: invitation.id, digital: true)?.note == modelDraft.note, "digital draft survives relaunch")
        try check(restoredDraft.observationDraft(archiveID: archiveB.id, letterID: nil, digital: true) == nil, "draft cannot move between plants")
        do {
            try observing.saveTwinObservation(archiveID: archiveA.id, finding: "记录", letterID: invitation.id, organ: "花", stageID: "yellow")
            throw Fail(message: "wrong model organ accepted")
        } catch V6GardenCommandError.wrongObject { checks += 1 }
        do {
            try observing.saveTwinObservation(archiveID: archiveA.id, finding: "记录", letterID: invitation.id, organ: "叶片", stageID: "fruit")
            throw Fail(message: "wrong model stage accepted")
        } catch V6GardenCommandError.wrongObject { checks += 1 }
        try observing.saveTwinObservation(archiveID: archiveA.id, finding: modelDraft.note, letterID: invitation.id, organ: "叶片", stageID: "yellow")
        let afterDigital = observing.current.points
        try check(observing.isVirtualRevisitCompleted(invitation.id) && !observing.isRealRevisitCompleted(invitation.id), "digital does not complete onsite")
        try check(observing.current.modelObservationContexts?[invitation.id]?.organ == "叶片", "model organ retained")
        try check(observing.observationDraft(archiveID: archiveA.id, letterID: invitation.id, digital: true) == nil, "completed digital draft removed")
        try observing.saveTwinObservation(archiveID: archiveA.id, finding: "重复", letterID: invitation.id, organ: "叶片", stageID: "yellow")
        try check(observing.current.points == afterDigital, "model repeat cannot recredit")
        let onsitePhoto = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/onsite-record-a.jpg")
        let onsiteDraft = V6ObservationDraft(note: "观察过，叶子还是绿色", outcome: "没有明显变化", organ: "叶片", photo: onsitePhoto, confirmedSamePlant: true)
        try observing.saveObservationDraft(onsiteDraft, archiveID: archiveA.id, letterID: invitation.id, digital: false)
        let resumedOnsite = V6ExperienceStore(saveURL: observationURL)
        try check(resumedOnsite.observationDraft(archiveID: archiveA.id, letterID: invitation.id, digital: false)?.photo?.id == onsitePhoto.id, "onsite photo draft survives relaunch")
        try observing.saveRevisit(.init(origin: .library, imagePath: "/tmp/library-record-a.jpg"), archiveID: archiveA.id,
                                 note: "相册中的叶片", change: "没有明显变化", intent: .leafColor, letterID: invitation.id, organ: "叶片")
        try check(!observing.isRealRevisitCompleted(invitation.id) && observing.current.points == afterDigital, "library cannot complete onsite or award")
        try observing.saveRevisit(onsitePhoto, archiveID: archiveA.id, note: onsiteDraft.note, change: onsiteDraft.outcome,
                                 intent: .leafColor, letterID: invitation.id, organ: "叶片")
        try check(observing.isVirtualRevisitCompleted(invitation.id) && observing.isRealRevisitCompleted(invitation.id), "both paths survive completion")
        try check(observing.current.archives.first { $0.id == archiveA.id }?.photos.last?.observationOrgan == "叶片", "onsite organ independent of optional point")
        let afterOnsite = observing.current.points
        try observing.saveRevisit(.init(origin: .camera, imagePath: onsitePhoto.imagePath), archiveID: archiveB.id,
                                 note: "同一照片再次提交", change: "自由观察", intent: .free)
        try check(observing.current.points == afterOnsite && observing.current.archives.first { $0.id == archiveB.id }?.photos.count == 1, "same file cannot recredit against another plant")
        let completedObservations = V6ExperienceStore(saveURL: observationURL)
        try check(completedObservations.current.modelObservations?[invitation.id] == modelDraft.note && completedObservations.current.resolvedLetterRecords?[invitation.id] == onsitePhoto.id, "both results survive relaunch")
        let fruitURL = root.appendingPathComponent("fruit-observation.json")
        var fruitState = observationState
        fruitState.letterTargets = [archiveA.photos[0].id: .fruit]
        try JSONEncoder().encode(fruitState).write(to: fruitURL)
        let fruitStore = V6ExperienceStore(saveURL: fruitURL)
        let fruitLetter = fruitStore.letters.first { $0.archiveID == archiveA.id }!
        try fruitStore.readLetter(fruitLetter.id)
        do {
            try fruitStore.saveTwinObservation(archiveID:archiveA.id,finding:"未获得的种实阶段",letterID:fruitLetter.id,organ:"种子",stageID:"fruit")
            throw Fail(message:"reference-only fruit bypassed stage availability")
        } catch V6GardenCommandError.notReady { checks += 1 }
        try check(!fruitStore.isVirtualRevisitCompleted(fruitLetter.id), "manual topic cannot unlock a reference-only future stage")
        try check(!fruitStore.isRealRevisitCompleted(fruitLetter.id), "species reference is not onsite evidence")
        print("PASS: \(checks) real-store checks on macOS; no simulator or device")
    }
}
