import Foundation

final class MemoryCredentials: V6CloudCredentialStorage {
    var value: Data?
    func read() -> Data? { value }
    func save(_ data: Data?) throws { value = data }
}
func fakeBody(_ request: URLRequest) -> Data {
    if let bytes = request.httpBody { return bytes }
    guard let stream = request.httpBodyStream else { return Data() }
    stream.open();defer { stream.close() }
    var result = Data();var buffer = [UInt8](repeating:0,count:4096)
    while stream.hasBytesAvailable {
        let count = stream.read(&buffer,maxLength:buffer.count)
        if count <= 0 { break };result.append(contentsOf:buffer.prefix(count))
    }
    return result
}
@MainActor enum FakeNetwork {
    static var handler: ((URLRequest) async -> (Int,Data))!
}
final class FakeProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Task { @MainActor in
            let (status,data) = await FakeNetwork.handler(request)
            client?.urlProtocol(self,didReceive:HTTPURLResponse(url:request.url!,statusCode:status,httpVersion:nil,headerFields:nil)!,cacheStoragePolicy:.notAllowed)
            client?.urlProtocol(self,didLoad:data);client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() {}
}

struct Fail: Error { let message: String }
@main struct Check {
    @MainActor static func main() async throws {
        var checks = 0
        func check(_ value: Bool, _ message: String) throws {
            guard value else { throw Fail(message:message) }; checks += 1
        }
        let fixture = try JSONDecoder().decode(V6CloudGarden.self,from:Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1])))
        let apiBase = URL(string:"https://8.133.214.65/plantquest/")!
        try check(V6CloudAccount.endpointURL("/api/v1/me",baseURL:apiBase)?.absoluteString == "https://8.133.214.65/plantquest/api/v1/me","API prefix survives absolute route paths")
        try check(V6CloudAccount.endpointURL("/api/v1/auth/request-code?purpose=verify",baseURL:apiBase)?.query == "purpose=verify","API prefix retains query parameters")
        try check(V6CloudAccount.endpointURL("https://outside.invalid/",baseURL:apiBase) == nil,"absolute URLs cannot forward account credentials to another host")
        try check(V6CloudAccount.endpointURL("/../other-api",baseURL:apiBase) == nil,"API routes cannot escape prefix")
        try check(fixture.snapshot.points == 0 && fixture.snapshot.earnedBadgeDates.isEmpty,"real backend envelope decodes")
        let root = URL(fileURLWithPath:"/private/tmp/plantquest-cloud-state-\(UUID())")
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let legacy = root.appendingPathComponent("formal.json")
        var old = V6ExperienceSnapshot.formal;old.points = 123
        try JSONEncoder().encode(old).write(to:legacy)
        let suite = "plantquest-cloud-check-\(UUID())"
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let store = V6ExperienceStore(defaults:defaults,saveURL:legacy)
        let a = V6CloudProfile(id:UUID(),email:"a@example.com",displayName:"甲",city:"杭州",presetAvatar:"companion",version:0)
        let b = V6CloudProfile(id:UUID(),email:"b@example.com",displayName:"乙",city:"上海",presetAvatar:"companion",version:0)
        try store.attachCloudAccount(a)
        try check(store.current.points == 0 && store.current.displayName == "甲","legacy data not silently assigned")
        try check(store.canImportLegacyCloudData,"legacy import requires explicit action")
        try check(store.setProfile(name:"甲",city:"上海市"),"opening city choice is saved for a connected account")
        try check(store.current.cloudPendingProfile?.city == "上海市" && store.current.cloudPendingWrites?.isEmpty != false,
                  "opening city uses only the profile queue, never a garden mutation")
        try check(store.canImportLegacyCloudData && store.shouldOfferLegacyCloudImport,
                  "city selection preserves the first-run legacy import choice")
        try store.acceptCloudGarden(fixture)
        store.cloudIsOnline = { false }
        store.renameGarden("甲的离线花园")
        try check(store.current.cloudPendingWrites?.count == 1,"offline metadata durably queued")
        try store.queueCloudProfile(name:"离线昵称",city:"杭州",preset:"2")
        try check(store.current.cloudPendingProfile?.displayName == "离线昵称","profile edit durably queued offline")
        let pending = store.current.cloudPendingWrites!.first!
        let bytes = try store.prepareCloudWrite(pending)
        try check(try store.prepareCloudWrite(pending) == bytes,"retry preserves exact idempotency payload")
        let wire = try JSONSerialization.jsonObject(with:bytes) as! [String:Any]
        let snapshot = wire["snapshot"] as! [String:Any]
        try check(snapshot["cloudPendingWrites"] == nil && snapshot["cloudConfirmedSnapshot"] == nil && snapshot["cloudLocalOnlyPhotoIDs"] == nil,"local queues and backup choices never uploaded")
        store.detachCloudAccount()
        try store.attachCloudAccount(b)
        try check(store.current.cloudPendingWrites?.isEmpty != false && store.current.gardenName == nil,"second account cannot see first account queue")
        do { try store.acknowledgeCloudWrite(pending.id,garden:fixture);throw Fail(message:"stale acknowledgement accepted") }
        catch is CancellationError { checks += 1 }
        try store.attachCloudAccount(a)
        try check(store.current.gardenName == "甲的离线花园" && store.current.cloudPendingWrites?.count == 1,"account queue survives relaunch and switch")
        try check(store.current.cloudPendingProfile?.displayName == "离线昵称" && store.current.displayName == "离线昵称","cached session never replaces pending profile edits")
        try store.backupAndAcceptCloudGarden(fixture)
        let folder = root.appendingPathComponent("Accounts/\(a.id.uuidString)")
        var avatarWrites = 0
        store.onCloudAvatar = { _ in avatarWrites += 1 }
        let queueBeforeLocalAvatar = store.current.cloudPendingWrites?.count
        try store.chooseLocalAvatar(Data([1,2,3]))
        let localAvatar = folder.appendingPathComponent("local-avatar.jpg")
        try check(FileManager.default.fileExists(atPath:localAvatar.path),"device avatar persists within its private account folder")
        try check(avatarWrites == 0 && store.current.cloudPendingWrites?.count == queueBeforeLocalAvatar,"device avatar never invokes upload or garden sync")
        try store.attachCloudAccount(b)
        if case .photo = store.selectedAvatar { throw Fail(message:"device avatar leaked to another account") }
        checks += 1
        try check(FileManager.default.fileExists(atPath:localAvatar.path),"switching accounts retains the original device avatar")
        try store.attachCloudAccount(a)
        store.chooseAvatar(.preset(.daisy))
        try check(!FileManager.default.fileExists(atPath:localAvatar.path),"explicit preset choice removes the device override")
        try check(try FileManager.default.contentsOfDirectory(atPath:folder.appendingPathComponent("ConflictBackups").path).count == 1,"conflict recovery saves pending data first")
        try check(store.current.cloudPendingWrites?.isEmpty == true,"cloud recovery clears only active pending queue")
        let importBody = try store.legacyCloudImportBody()
        try check(try store.legacyCloudImportBody() == importBody,"legacy import stable request identity")
        var imported = V6ExperienceSnapshot.formal;imported.points = 123
        try store.finishLegacyCloudImport(.init(revision:1,snapshot:imported,photoBackupEnabled:false,serverTime:0))
        try check(!store.canImportLegacyCloudData && store.current.points == 123,"legacy import once")
        try check(FileManager.default.fileExists(atPath:legacy.appendingPathExtension("pre-cloud-backup").path),"original legacy backup retained")
        try store.attachCloudAccount(b)
        try check(!store.canImportLegacyCloudData && store.current.points == 0,"legacy ownership not offered to second account")
        try store.attachCloudAccount(a)
        var photos = store.current
        let photo = V6ObservationPhoto(origin:.camera,imagePath:"/private/sensitive/original.jpg")
        photos.archives = [.init(species:"ginkgo",nickname:"树",isExample:false,isBoundToRealPlant:true,photos:[photo])]
        try store.acceptCloudGarden(.init(revision:2,snapshot:photos,photoBackupEnabled:false,serverTime:0))
        try store.markExistingPhotosAsLocalOnly()
        try check(store.current.cloudLocalOnlyPhotoIDs == [photo.id],"enabling new photo backup excludes existing photos")
        store.renameGarden("更新")
        let photoWrite = try store.prepareCloudWrite(store.current.cloudPendingWrites!.first!)
        let photoJSON = String(decoding:photoWrite,as:UTF8.self)
        try check(!photoJSON.contains("sensitive") && photoJSON.contains(photo.id.uuidString),"wire photos contain no absolute device paths")
        let balance = store.current.points
        try check(store.finishGinkgoExample(),"offline observation accepted")
        try check(store.current.points > balance && !store.pendingRewards.isEmpty,"local rewards are visible and durable before synchronization")
        let beforeObjects = store.current.objects
        try store.dig(.init(column:7,row:7))
        try check(store.current.dugCells.contains(.init(column:7,row:7)), "offline garden edits are saved locally")
        try check(store.current.objects == beforeObjects,"offline digging preserves existing plants")
        try store.eraseCloudAccountCache()
        try check(!FileManager.default.fileExists(atPath:folder.path),"account deletion removes private cache and conflict backups")
        try check(FileManager.default.fileExists(atPath:legacy.path),"original migration backup managed separately")
        let verificationConfiguration = URLSessionConfiguration.ephemeral
        verificationConfiguration.protocolClasses = [FakeProtocol.self]
        let unverified = V6CloudAccount(baseURL:URL(string:"https://private.invalid")!,configuration:verificationConfiguration,credentials:MemoryCredentials(),automaticSync:false)
        var registrations: [[String:Any]] = []
        let registrationID = UUID()
        FakeNetwork.handler = { request in
            registrations.append(try! JSONSerialization.jsonObject(with:fakeBody(request)) as! [String:Any])
            return (202,Data("{\"challengeId\":\"\(registrationID)\",\"message\":\"sent\"}".utf8))
        }
        do {
            _ = try await unverified.register(email:"child@example.com",password:"PrivatePassword123",ageBand:"under14",guardianConfirmed:false)
            throw Fail(message:"child registration before parent confirmation accepted")
        } catch V6CloudError.message { checks += 1 }
        try check(registrations.isEmpty,"child details are never sent before parent confirmation")
        let childChallenge = try await unverified.register(email:"child@example.com",password:"PrivatePassword123",ageBand:"under14",guardianConfirmed:true)
        let declaration = registrations[0]["childConsent"] as? [String:Any]
        try check(childChallenge.challengeId == registrationID && declaration?["policyVersion"] as? String == "2026-10-31","single-email registration sends the current child policy declaration")
        try check(registrations[0]["guardianGrant"] == nil && registrations[0]["guardianEmail"] == nil,"single-email registration needs no second mailbox or grant")
        try check(unverified.childrenPrivacyURL.path == "/privacy/children","dedicated child privacy guide is reachable")
        FakeNetwork.handler = { _ in (403,Data("{\"detail\":\"请先验证邮箱\"}".utf8)) }
        do { try await unverified.login(email:a.email,password:"PrivatePassword123");throw Fail(message:"unverified login accepted") }
        catch V6CloudError.emailUnverified { checks += 1 }
        try check(unverified.session == nil,"unverified login resumes email flow without creating a session")
        // Exercise the real automatic sync driver with fake transport: a failed
        // request must retry with the same body without any manual sync action.
        let autoStore = V6ExperienceStore(defaults:defaults,saveURL:root.appendingPathComponent("auto/formal.json"))
        let autoCredentials = MemoryCredentials()
        autoCredentials.value = try JSONEncoder().encode(V6CloudSession(accessToken:"auto-token",refreshToken:"auto-refresh",expiresAt:Date().timeIntervalSince1970+3600,user:a))
        let autoConfiguration = URLSessionConfiguration.ephemeral;autoConfiguration.protocolClasses = [FakeProtocol.self]
        let autoAccount = V6CloudAccount(baseURL:URL(string:"https://private.invalid")!,configuration:autoConfiguration,credentials:autoCredentials)
        var remote = fixture
        var remoteProfile = a
        var attempts: [Data] = []
        FakeNetwork.handler = { request in
            if request.url!.path.hasSuffix("/capabilities") { return (200,Data("{\"avatarUpload\":false,\"photoBackup\":false}".utf8)) }
            if request.url!.path.hasSuffix("/me") {
                if request.httpMethod == "PATCH", let json = try? JSONSerialization.jsonObject(with:fakeBody(request)) as? [String:Any] {
                    remoteProfile.displayName = json["displayName"] as! String;remoteProfile.city = json["city"] as! String;remoteProfile.version += 1
                }
                return (200,try! JSONEncoder().encode(remoteProfile))
            }
            if request.url!.path.hasSuffix("/mutations") {
                // URLSession exposes an HTTP body stream to URLProtocol.
                let bytes = fakeBody(request)
                attempts.append(bytes)
                if attempts.count == 1 { return (503,Data("{\"detail\":\"temporary\"}".utf8)) }
                let json = try! JSONSerialization.jsonObject(with:bytes) as! [String:Any]
                let snapshot = try! JSONDecoder().decode(V6ExperienceSnapshot.self,from:JSONSerialization.data(withJSONObject:json["snapshot"]!))
                remote = .init(revision:remote.revision+1,snapshot:snapshot,photoBackupEnabled:false,serverTime:0)
            }
            return (200,try! JSONEncoder().encode(remote))
        }
        try await autoAccount.connect(autoStore)
        autoStore.renameGarden("自动保存的花园")
        let autoDeadline = Date().addingTimeInterval(6)
        while (autoStore.current.cloudPendingWrites?.isEmpty == false || remote.revision == 0 || autoAccount.syncing) && Date() < autoDeadline { try await Task.sleep(nanoseconds:10_000_000) }
        try check(attempts.count >= 2 && autoStore.current.cloudPendingWrites?.isEmpty == true,"failed mutation retries automatically")
        try check(attempts[0] == attempts[1],"automatic retries retain exact request idempotency bytes")
        try check(remote.snapshot.gardenName == "自动保存的花园" && autoAccount.syncNotice == nil,"automatic completion stays silent")
        try await autoAccount.updateProfile(name:"自动同步昵称",city:"上海")
        let profileDeadline = Date().addingTimeInterval(3)
        while autoStore.current.cloudPendingProfile != nil && Date() < profileDeadline { try await Task.sleep(nanoseconds:10_000_000) }
        try check(autoStore.current.cloudPendingProfile == nil && remoteProfile.displayName == "自动同步昵称","profile queue drains automatically")
        try await autoAccount.synchronizeNow()
        try check(autoAccount.status == "已同步" && autoAccount.syncNotice == nil,"manual sync reports real completion while automatic sync remains quiet")
        var merchantWallet = autoStore.current
        merchantWallet.harvestMaterials = Dictionary(uniqueKeysWithValues: V6HarvestCatalog.shared!.materials.map { ($0.id, 100) })
        merchantWallet.merchantJourney = .init(seed: 42, firstArrivedAt: .now)
        remote = .init(revision: remote.revision + 1, snapshot: merchantWallet, photoBackupEnabled: false, serverTime: Date().timeIntervalSince1970)
        try autoStore.acceptCloudGarden(remote)
        FakeNetwork.handler = { request in
            if request.url!.path.hasSuffix("/me") { return (200, try! JSONEncoder().encode(remoteProfile)) }
            if request.url!.path.hasSuffix("/mutations") {
                return (409, Data("{\"detail\":{\"code\":\"harvest_action_rejected\",\"message\":\"行商已经启程\"}}".utf8))
            }
            return (200, try! JSONEncoder().encode(remote))
        }
        let merchantKind = V6HarvestCatalog.shared!.item(autoStore.merchantVisit!.offers[0])!.kind
        try autoStore.exchangeWithMerchant(merchantKind, visitIndex: 0)
        do { try await autoAccount.synchronizeNow(); throw Fail(message: "expired merchant falsely reported success") }
        catch V6CloudError.message { checks += 1 }
        try check(!autoAccount.conflict && autoStore.current.cloudPendingWrites?.isEmpty == true,
                  "definitively rejected merchant request does not block future sync")
        try check(autoStore.harvestMaterials == merchantWallet.harvestMaterials && autoStore.current.inventory[merchantKind, default: 0] == 0,
                  "rejected merchant request restores the confirmed wallet")
        FakeNetwork.handler = { _ in (503,Data("{\"detail\":\"manual test unavailable\"}".utf8)) }
        do { try await autoAccount.synchronizeNow();throw Fail(message:"manual sync falsely reported success") }
        catch V6CloudError.message { checks += 1 }
        autoAccount.signOut()

        // Clear a fake account's actual local filesystem and queue; no real API.
        let resetURL = root.appendingPathComponent("reset-source/formal.json")
        let resetStore = V6ExperienceStore(defaults:defaults,saveURL:resetURL)
        let resetCredentials = MemoryCredentials()
        resetCredentials.value = try JSONEncoder().encode(V6CloudSession(accessToken:"reset-token",refreshToken:"reset-refresh",expiresAt:Date().timeIntervalSince1970+3600,user:a))
        let resetConfiguration = URLSessionConfiguration.ephemeral;resetConfiguration.protocolClasses = [FakeProtocol.self]
        let resetAccount = V6CloudAccount(baseURL:URL(string:"https://private.invalid")!,configuration:resetConfiguration,credentials:resetCredentials,automaticSync:false)
        var resetRequests: [[String:Any]] = []
        var failReset = true
        var wrongResetPassword = false
        FakeNetwork.handler = { request in
            if request.url!.path.hasSuffix("/capabilities") { return (200,Data("{\"avatarUpload\":false,\"photoBackup\":false}".utf8)) }
            if request.url!.path.hasSuffix("/me") { return (200,try! JSONEncoder().encode(a)) }
            if request.url!.path.hasSuffix("/data/reset") {
                resetRequests.append(try! JSONSerialization.jsonObject(with:fakeBody(request)) as! [String:Any])
                if wrongResetPassword { return (403,Data("{\"detail\":\"密码不正确\"}".utf8)) }
                if failReset { return (503,Data("{\"detail\":\"reset response lost\"}".utf8)) }
                return (200,try! JSONEncoder().encode(V6CloudGarden(revision:9,snapshot:.formal,photoBackupEnabled:false,serverTime:0)))
            }
            return (200,try! JSONEncoder().encode(fixture))
        }
        try await resetAccount.connect(resetStore)
        // Finish the initial read before injecting local fixtures.
        try await resetAccount.synchronizeNow()
        resetAccount.setActive(false)
        resetStore.renameGarden("清除前的离线记录")
        try resetStore.chooseLocalAvatar(Data([4,5,6]))
        let privateFolder = resetURL.deletingLastPathComponent().appendingPathComponent("Accounts/\(a.id.uuidString)")
        for folderName in ["Photos","PhotoDrafts","ConflictBackups"] {
            let folder = privateFolder.appendingPathComponent(folderName)
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            try Data([7]).write(to:folder.appendingPathComponent("private.jpg"))
        }
        do { try await resetAccount.clearAccountData(password:"PrivatePassword123");throw Fail(message:"lost reset response reported success") }
        catch V6CloudError.message { checks += 1 }
        let pendingReset = resetStore.current.cloudPendingDataResetID
        try check(pendingReset != nil && resetAccount.conflict,"uncertain clearing is persisted and blocks sync")
        do { _ = try resetStore.prepareCloudWrite(resetStore.current.cloudPendingWrites!.first!);throw Fail(message:"pending reset uploaded stale data") }
        catch V6CloudError.message { checks += 1 }
        try check(try resetStore.beginCloudDataReset() == pendingReset,"retry uses the same persisted reset request")
        wrongResetPassword = true
        do { try await resetAccount.clearAccountData(password:"wrong");throw Fail(message:"wrong reset password accepted") }
        catch V6CloudError.message { checks += 1 }
        try check(resetStore.current.cloudPendingDataResetID == pendingReset && resetAccount.conflict,"wrong password after uncertain reset never resumes stale sync")
        wrongResetPassword = false;failReset = false
        try await resetAccount.clearAccountData(password:"PrivatePassword123")
        try check(resetRequests.count == 3 && resetRequests[0]["requestId"] as? String == resetRequests[2]["requestId"] as? String,"network retry cannot erase newer progress twice")
        try check(resetStore.current.cloudRevision == 9 && resetStore.current.cloudPendingWrites?.isEmpty == true && resetStore.current.cloudPendingDataResetID == nil,"clearing atomically removes stale queue and pending reset")
        try check(resetStore.current.archives.isEmpty && resetStore.current.objects.isEmpty && resetStore.current.points == 0,"garden content resets without account deletion")
        try check(resetStore.current.displayName == a.displayName && resetStore.current.city == a.city && resetAccount.session?.user.id == a.id,"account and personal profile survive clear")
        try check(FileManager.default.fileExists(atPath:privateFolder.appendingPathComponent("local-avatar.jpg").path),"local avatar is retained as personal profile")
        try check(!FileManager.default.fileExists(atPath:privateFolder.appendingPathComponent("Photos").path) && !FileManager.default.fileExists(atPath:privateFolder.appendingPathComponent("PhotoDrafts").path) && !FileManager.default.fileExists(atPath:privateFolder.appendingPathComponent("ConflictBackups").path),"photos, drafts and conflict backups are removed")
        try check(!resetStore.shouldOfferLegacyCloudImport,"cleared account cannot reimport old data automatically")
        resetAccount.signOut()
        // All live companion surfaces share this persisted account/mode crown.
        // A custom or preset avatar must never become the doorway character.
        let crowns = V6ExperienceStore(defaults: defaults, saveURL: root.appendingPathComponent("crown-check.json"),
                                       competitionSaveURL: root.appendingPathComponent("CrownCompetition/state.json"))
        try crowns.attachCloudAccount(a)
        var crownSnapshot = fixture.snapshot
        crownSnapshot.crownID = "ginkgo"
        try crowns.acceptCloudGarden(.init(revision: fixture.revision, snapshot: crownSnapshot,
                                           photoBackupEnabled: false, serverTime: fixture.serverTime))
        try check(crowns.companionCrown == .ginkgo, "selected crown restored from account garden")
        crowns.chooseAvatar(.preset(.daisy))
        try check(crowns.companionCrown == .ginkgo, "preset avatar does not change companion crown")
        crowns.switchMode(to: .demo)
        crowns.wearCrown(.flower)
        try check(crowns.companionCrown == .flower, "demo crown updates immediately")
        crowns.switchMode(to: .formal)
        try check(crowns.companionCrown == .ginkgo, "demo crown does not leak into formal account")
        crowns.wearCrown(.sprout)
        let crownWrite = crowns.current.cloudPendingWrites!.last!
        let crownWire = try JSONSerialization.jsonObject(with: crowns.prepareCloudWrite(crownWrite)) as! [String:Any]
        try check((crownWire["snapshot"] as? [String:Any])?["crownID"] as? String == "sprout", "headwear follows existing durable sync queue")
        crowns.detachCloudAccount(); try crowns.attachCloudAccount(b)
        try check(crowns.companionCrown == .sprout, "new account has its own default crown")
        try crowns.attachCloudAccount(a)
        try check(crowns.companionCrown == .sprout && crowns.current.cloudPendingWrites?.isEmpty == false,
                  "account crown and pending choice survive switching back")
        crowns.detachCloudAccount()
        // An in-flight refresh for account A must never clear B or retry A's
        // request with B's credentials. All transport and credentials are fake.
        for refreshStatus in [200,401] {
            let credentials = MemoryCredentials()
            let initial = V6CloudSession(accessToken:"account-a",refreshToken:"refresh-a",expiresAt:0,user:a)
            credentials.value = try JSONEncoder().encode(initial)
            let configuration = URLSessionConfiguration.ephemeral;configuration.protocolClasses = [FakeProtocol.self]
            let account = V6CloudAccount(baseURL:URL(string:"https://private.invalid")!,configuration:configuration,credentials:credentials)
            var continuation: CheckedContinuation<(Int,Data),Never>?
            var profileRequests = 0
            let next = V6CloudSession(accessToken:"account-b",refreshToken:"refresh-b",expiresAt:Date().timeIntervalSince1970+3600,user:b)
            let loginBytes = try JSONEncoder().encode(next)
            FakeNetwork.handler = { request in
                if request.url!.path.hasSuffix("/refresh") {
                    return await withCheckedContinuation { continuation = $0 }
                }
                if request.url!.path.hasSuffix("/login") { return (200,loginBytes) }
                if request.url!.path.hasSuffix("/me") { profileRequests += 1 }
                return (200,Data("{}".utf8))
            }
            let obsolete = Task { @MainActor in let _: V6CloudProfile = try await account.request("/api/v1/me") }
            let deadline = Date().addingTimeInterval(3)
            while continuation == nil && Date() < deadline { try await Task.sleep(nanoseconds:10_000_000) }
            guard let completion = continuation else { throw Fail(message:"fake refresh not reached") }
            try await account.login(email:b.email,password:"PrivatePassword123")
            completion.resume(returning:(refreshStatus,try JSONEncoder().encode(initial)))
            do { try await obsolete.value;throw Fail(message:"stale account response accepted") }
            catch is CancellationError { checks += 1 }
            try check(account.session?.user.id == b.id,"stale refresh cannot clear current account")
            try check(profileRequests == 0,"stale request never sent under another account")
        }
        // A delayed formal-garden response must never replace a local competition garden.
        let localCredentials = MemoryCredentials()
        localCredentials.value = try JSONEncoder().encode(V6CloudSession(accessToken: "local-mode-test",
            refreshToken: "local-mode-refresh", expiresAt: Date().timeIntervalSince1970 + 3600, user: a))
        let localConfiguration = URLSessionConfiguration.ephemeral
        localConfiguration.protocolClasses = [FakeProtocol.self]
        let localAccount = V6CloudAccount(baseURL: URL(string: "https://private.invalid")!,
            configuration: localConfiguration, credentials: localCredentials, automaticSync: false)
        localAccount.setActive(false)
        let localStore = V6ExperienceStore(saveURL: root.appendingPathComponent("mode-isolation/formal.json"))
        var requests = 0, holdGarden = false
        var delayedGarden: CheckedContinuation<(Int, Data), Never>?
        let cloudGarden = V6CloudGarden(revision: 1, snapshot: .formal, photoBackupEnabled: true, serverTime: 0)
        FakeNetwork.handler = { request in
            requests += 1
            if request.url!.path.hasSuffix("/me") { return (200, try! JSONEncoder().encode(a)) }
            if request.url!.path.hasSuffix("/garden") {
                if holdGarden { return await withCheckedContinuation { delayedGarden = $0 } }
                return (200, try! JSONEncoder().encode(cloudGarden))
            }
            return (200, Data("{}".utf8))
        }
        try await localAccount.connect(localStore)
        holdGarden = true
        localAccount.setActive(true)
        let modeDeadline = Date().addingTimeInterval(3)
        while delayedGarden == nil && Date() < modeDeadline { try await Task.sleep(nanoseconds: 10_000_000) }
        guard let delayedResponse = delayedGarden else { throw Fail(message: "formal sync did not reach delayed garden request") }
        localStore.switchMode(to: .competition)
        var remoteSnapshot = V6ExperienceSnapshot.formal; remoteSnapshot.points = 999
        delayedResponse.resume(returning: (200, try JSONEncoder().encode(V6CloudGarden(revision: 9,
            snapshot: remoteSnapshot, photoBackupEnabled: true, serverTime: 0))))
        while localAccount.syncing && Date() < modeDeadline { try await Task.sleep(nanoseconds: 10_000_000) }
        try check(!localAccount.syncing && localStore.current.points == 0 && localStore.current.cloudRevision == nil,
                  "late formal sync cannot overwrite competition progress")
        let requestsBeforeCompetition = requests
        localAccount.setActive(true); localAccount.synchronize()
        try await localAccount.backupNewPhotos(); try await localAccount.restorePhotos()
        try check(requests == requestsBeforeCompetition, "competition cannot synchronize, upload photos or restore cloud photos")
        do { try await localAccount.synchronizeNow(); throw Fail(message: "manual competition sync was allowed") }
        catch V6CloudError.expired { checks += 1 }
        localAccount.suspendGardenSynchronization()
        try check(localAccount.session?.user.id == a.id && localCredentials.value != nil,
                  "local mode suspends sync without signing out of the formal account")
        holdGarden = false
        localStore.switchMode(to: .formal)
        try await localAccount.connect(localStore)
        try check(localStore.mode == .formal && localAccount.session?.user.id == a.id,
                  "formal account reconnects after leaving competition")
        localAccount.suspendGardenSynchronization()
        // Connecting the formal account also yields to an explicit local-mode choice.
        holdGarden = true; delayedGarden = nil
        var enteredCachedGarden = false
        let pendingConnect = Task { @MainActor in
            try await localAccount.connect(localStore) {
                enteredCachedGarden = localStore.hasCloudCache && localStore.isSignedInThisRun
                localAccount.setActive(true)
            }
        }
        let connectDeadline = Date().addingTimeInterval(3)
        while delayedGarden == nil && Date() < connectDeadline { try await Task.sleep(nanoseconds: 10_000_000) }
        guard let connectingResponse = delayedGarden else { throw Fail(message: "connection did not reach delayed garden request") }
        try check(enteredCachedGarden, "saved session opens its own cached garden before cloud loading completes")
        localAccount.suspendGardenSynchronization(); localStore.switchMode(to: .competition)
        connectingResponse.resume(returning: (200, try JSONEncoder().encode(cloudGarden)))
        do { try await pendingConnect.value; throw Fail(message: "obsolete formal connection was accepted") }
        catch is CancellationError { checks += 1 }
        try check(localStore.mode == .competition && localStore.current.cloudRevision == nil,
                  "a late formal connection cannot replace the chosen local mode")
        // Consecutive local edits produce one delayed network write, while
        // reconnecting drains already-persisted edits immediately.
        let batchCredentials = MemoryCredentials()
        batchCredentials.value = try JSONEncoder().encode(V6CloudSession(accessToken: "batch-token", refreshToken: "batch-refresh",
            expiresAt: Date().timeIntervalSince1970 + 3600, user: a))
        let batchConfiguration = URLSessionConfiguration.ephemeral; batchConfiguration.protocolClasses = [FakeProtocol.self]
        let batchAccount = V6CloudAccount(baseURL: URL(string: "https://private.invalid")!, configuration: batchConfiguration,
                                         credentials: batchCredentials, automaticSync: false)
        let batchStore = V6ExperienceStore(saveURL: root.appendingPathComponent("batch/formal.json"))
        var batchRemote = V6CloudGarden(revision: 0, snapshot: .formal, photoBackupEnabled: false, serverTime: 0)
        var batchRequests: [Data] = []
        FakeNetwork.handler = { request in
            if request.url!.path.hasSuffix("/me") { return (200, try! JSONEncoder().encode(a)) }
            if request.url!.path.hasSuffix("/capabilities") { return (200, Data("{\"avatarUpload\":false,\"photoBackup\":false}".utf8)) }
            if request.url!.path.hasSuffix("/mutations") {
                let bytes = fakeBody(request); batchRequests.append(bytes)
                let payload = try! JSONSerialization.jsonObject(with: bytes) as! [String: Any]
                let snapshot = try! JSONDecoder().decode(V6ExperienceSnapshot.self, from: JSONSerialization.data(withJSONObject: payload["snapshot"]!))
                batchRemote = .init(revision: batchRemote.revision + 1, snapshot: snapshot, photoBackupEnabled: false, serverTime: 0)
            }
            return (200, try! JSONEncoder().encode(batchRemote))
        }
        batchAccount.setActive(false)
        try await batchAccount.connect(batchStore)
        batchAccount.setActive(true)
        let initialDeadline = Date().addingTimeInterval(3)
        while batchAccount.syncing && Date() < initialDeadline { try await Task.sleep(nanoseconds: 10_000_000) }
        batchStore.renameGarden("一"); batchStore.renameGarden("二"); batchStore.renameGarden("连续修改后的花园")
        try check(batchStore.current.gardenName == "连续修改后的花园" && batchStore.current.cloudPendingWrites?.count == 1,
                  "continuous editing changes local state immediately and coalesces before upload")
        try await Task.sleep(nanoseconds: 200_000_000)
        try check(batchRequests.isEmpty, "editing does not cause an immediate request per change")
        let batchDeadline = Date().addingTimeInterval(4)
        while (batchStore.current.cloudPendingWrites?.isEmpty == false || batchAccount.syncing) && Date() < batchDeadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        try check(batchRequests.count == 1 && batchRemote.snapshot.gardenName == "连续修改后的花园", "idle edits upload once with the final value")
        batchAccount.setActive(false)
        batchStore.renameGarden("离线保留的修改")
        try check(batchRequests.count == 1 && batchStore.current.cloudPendingWrites?.count == 1,
                  "suspended connection retains changes in the outbox")
        batchAccount.setActive(true)
        let resumeDeadline = Date().addingTimeInterval(3)
        while (batchStore.current.cloudPendingWrites?.isEmpty == false || batchAccount.syncing) && Date() < resumeDeadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        try check(batchRequests.count == 2 && batchRemote.snapshot.gardenName == "离线保留的修改",
                  "reconnection automatically uploads offline edits without another user action")
        batchAccount.suspendGardenSynchronization()
        print("PASS: \(checks) cloud privacy and persistence checks; no simulator or device")
    }
}
