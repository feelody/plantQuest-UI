import Foundation
import Security
import Combine
import Network
#if canImport(UIKit)
import UIKit
#endif

struct V6CloudProfile: Codable, Equatable {
    let id: UUID
    let email: String
    var displayName: String
    var city: String
    var presetAvatar: String
    var avatarId: UUID?
    var version: Int
    var childConsent: V6CloudChildConsent? = nil
}
struct V6CloudChildConsent: Codable, Equatable {
    let approvedAt: Double
    let policyVersion: String
    let method: String
    let identityVerified: Bool
}
struct V6CloudSession: Codable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Double
    var user: V6CloudProfile
}
struct V6CloudGarden: Codable {
    let revision: Int
    let snapshot: V6ExperienceSnapshot
    let photoBackupEnabled: Bool
    let serverTime: Double
    var photoBackupExcludedIDs: [UUID]? = nil
}
struct V6CloudChallenge: Decodable { let challengeId: UUID; let message: String }
struct V6CloudMessage: Decodable { let message: String }
enum V6PrivacyKind: String, Identifiable {
    case general, children
    var id: String { rawValue }
    var title: String { self == .children ? "儿童隐私保护指引" : "隐私政策" }
}
struct V6CloudPrivacyDocument: Decodable {
    struct Section: Decodable { let heading: String;let paragraphs: [String] }
    let title: String
    let version: String
    let revisionDate: String
    let introduction: String
    let sections: [Section]
}
struct V6CloudMedia: Codable, Identifiable { let id: UUID; var kind: String?; var photoId: UUID?; let size: Int }
struct V6CloudCapabilities: Decodable { let avatarUpload: Bool; let photoBackup: Bool;var registrationMode: String? = nil }
struct V6CloudPendingProfile: Codable, Equatable {
    var id = UUID()
    var displayName: String
    var city: String
    var preset: String?
}
struct V6CloudPendingWrite: Codable, Identifiable {
    var id = UUID()
    let snapshot: Data
    let reason: String
    let inventoryDelta: [String: Int]
    let objectsChanged: Bool
    var preparedBody: Data?
    var baseSnapshot: Data? = nil
    var coalescingKey: String? = nil
}

enum V6CloudError: LocalizedError {
    case message(String), rejectedMutation(String), expired, conflict, emailUnverified
    var errorDescription: String? {
        switch self {
        case .message(let text): text
        case .rejectedMutation(let text): text
        case .expired: "登录已失效，请重新登录。已保存的本地记录会保留。"
        case .conflict: "云端已有其他设备的更新。本机待同步记录已保留，请到账号与隐私处理同步冲突。"
        case .emailUnverified: "邮箱还未验证，确认邮箱后就能进入花园。"
        }
    }
}

/// Credentials never enter UserDefaults, a garden snapshot or a log.
protocol V6CloudCredentialStorage {
    func read() -> Data?
    func save(_ data: Data?) throws
}
struct V6CloudKeychain: V6CloudCredentialStorage {
    private let service = "com.thXie.PlantQuest.account.v1"
    func read() -> Data? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service, kSecAttrAccount as String: "session",
            kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var item: CFTypeRef?
        return SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess ? item as? Data : nil
    }
    func save(_ data: Data?) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service, kSecAttrAccount as String: "session"]
        guard let data else {
            let status = SecItemDelete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw V6CloudError.message("登录凭证暂时无法清除") }
            return
        }
        let attributes: [String: Any] = [kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw V6CloudError.message("无法安全保存登录凭证，请重试") }
    }
}

@MainActor
final class V6CloudAccount: ObservableObject {
    @Published private(set) var session: V6CloudSession?
    @Published private(set) var status = "尚未登录"
    @Published private(set) var online = false
    @Published private(set) var syncing = false
    @Published private(set) var conflict = false
    @Published private(set) var photoBackupEnabled = false
    @Published private(set) var supportsAvatarUpload = false
    @Published private(set) var isTestRegistration = false
    @Published private(set) var syncNotice: String?
    @Published private(set) var clearingData = false
    @Published var error: String?
    let policyVersion = "2026-10-30"
    let childPolicyVersion = "2026-10-31"
    private let baseURL: URL
    private let transport: URLSession
    private let keychain: any V6CloudCredentialStorage
    private var refreshTask: Task<V6CloudSession, Error>?
    private var synchronization: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private var periodicTask: Task<Void, Never>?
    private var noticeTask: Task<Void, Never>?
    private var debounceTask: Task<Void, Never>?
    private var dirtySince: Date?
    private var retryAttempt = 0
    private var resyncRequested = false
    private var active = true
    private var connecting = false
    private let automaticSync: Bool
    private var networkMonitor: NWPathMonitor?
    private var generation = UUID()
    private var excludedCloudPhotos: Set<UUID> = []
    private weak var store: V6ExperienceStore?

    init(baseURL: URL = URL(string: "https://8.133.214.65/plantquest/")!, configuration: URLSessionConfiguration? = nil,
         credentials: (any V6CloudCredentialStorage)? = nil, automaticSync: Bool = true) {
        self.baseURL = baseURL
        self.automaticSync = automaticSync
        keychain = credentials ?? V6CloudKeychain()
        let configuration = configuration ?? URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 60
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        transport = URLSession(configuration: configuration)
        session = keychain.read().flatMap { try? JSONDecoder().decode(V6CloudSession.self, from: $0) }
    }
    nonisolated static func endpointURL(_ path: String, baseURL: URL) -> URL? {
        guard var base = URLComponents(url:baseURL,resolvingAgainstBaseURL:false),
              let route = URLComponents(string:path),route.scheme == nil,route.host == nil,route.fragment == nil,
              !route.path.split(separator:"/").contains("..") else { return nil }
        base.path = base.path.trimmingCharacters(in:CharacterSet(charactersIn:"/"))
            .split(separator:"/").map(String.init).joined(separator:"/")
        base.path = "/" + ([base.path,route.path.trimmingCharacters(in:CharacterSet(charactersIn:"/"))].filter { !$0.isEmpty }.joined(separator:"/"))
        base.percentEncodedQuery = route.percentEncodedQuery
        return base.url
    }
    var privacyURL: URL { Self.endpointURL("/privacy",baseURL:baseURL)! }
    var childrenPrivacyURL: URL { Self.endpointURL("/privacy/children",baseURL:baseURL)! }
    func privacyDocument(_ kind: V6PrivacyKind) async throws -> V6CloudPrivacyDocument {
        try await request("/api/v1/privacy?kind=\(kind.rawValue)",authenticated:false)
    }
    func loadCapabilities() async {
        guard let value: V6CloudCapabilities = try? await request("/api/v1/capabilities",authenticated:false) else { return }
        supportsAvatarUpload = value.avatarUpload;isTestRegistration = value.registrationMode == "test"
    }
    private func showSyncNotice(_ text: String, briefly: Bool = false) {
        noticeTask?.cancel(); syncNotice = text
        if briefly {
            noticeTask = Task { @MainActor [weak self] in
                do { try await Task.sleep(for:.seconds(3)); try Task.checkCancellation(); self?.syncNotice = nil }
                catch { }
            }
        }
    }
    func setActive(_ value: Bool) {
        active = value
        if value { startAutomaticSync(); synchronize() }
        else {
            retryTask?.cancel(); retryTask = nil; periodicTask?.cancel(); periodicTask = nil
            debounceTask?.cancel(); debounceTask = nil; dirtySince = nil
        }
    }

    /// Editing is local-first. Wait for an idle window, but do not postpone a
    /// continuous editing session for more than ten seconds.
    func scheduleSynchronization() {
        guard session != nil, let store, store.mode == .formal, active, !conflict, !clearingData,
              store.current.cloudPendingWrites?.isEmpty == false || store.current.cloudPendingProfile != nil else { return }
        guard online else { showSyncNotice("离线 · 更改已保存在本机，联网后自动同步"); return }
        dirtySince = dirtySince ?? Date()
        let delay = min(2, max(0, 10 - Date().timeIntervalSince(dirtySince!)))
        debounceTask?.cancel()
        let expected = generation
        debounceTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(delay)); try Task.checkCancellation() }
            catch { return }
            guard let self, expected == self.generation else { return }
            self.debounceTask = nil; self.dirtySince = nil
            self.synchronize()
        }
    }

    func suspendGardenSynchronization() {
        setActive(false)
        synchronization?.cancel(); synchronization = nil
        syncing = false; resyncRequested = false
        noticeTask?.cancel(); noticeTask = nil; syncNotice = nil
    }

    private func startAutomaticSync() {
        guard automaticSync, active, store != nil else { return }
        if networkMonitor == nil {
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { [weak self] path in
                let reachable = path.status == .satisfied
                Task { @MainActor [weak self] in
                    guard let self, self.active, self.store != nil else { return }
                    if reachable { self.synchronize() }
                    else {
                        self.online = false
                        self.showSyncNotice("离线 · 已保存在本机，联网后自动同步")
                    }
                }
            }
            networkMonitor = monitor; monitor.start(queue:DispatchQueue(label:"plantquest.cloud.connectivity"))
        }
        if periodicTask == nil {
            periodicTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for:.seconds(30)); try Task.checkCancellation() }
                    catch { return }
                    self?.synchronize()
                }
            }
        }
    }
    private func scheduleRetry() {
        guard automaticSync, active, session != nil, store != nil, !conflict, retryTask == nil else { return }
        let delays: [Double] = [2,5,10,30,60]
        let delay = delays[min(retryAttempt,delays.count-1)];retryAttempt += 1
        let expected = generation
        retryTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for:.seconds(delay)); try Task.checkCancellation() }
            catch { return }
            guard let self, expected == self.generation else { return }
            self.retryTask = nil; self.synchronize()
        }
    }
    private func body(_ value: [String: Any]) throws -> Data { try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) }
    private func setSession(_ value: V6CloudSession?) throws {
        try keychain.save(try value.map { try JSONEncoder().encode($0) })
        session = value
    }
    private func raw(_ path: String, method: String, data: Data?, token: String? = nil, contentType: String = "application/json") async throws -> Data {
        guard let url = Self.endpointURL(path,baseURL:baseURL) else { throw V6CloudError.message("服务地址无效") }
        var request = URLRequest(url: url)
        request.httpMethod = method; request.httpBody = data
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        do {
            let (result, response) = try await transport.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw V6CloudError.message("服务响应无效") }
            if http.statusCode == 401 { throw V6CloudError.expired }
            if http.statusCode == 409 {
                if let json = try? JSONSerialization.jsonObject(with: result) as? [String: Any],
                   let detail = json["detail"] as? [String: Any], detail["code"] as? String == "harvest_action_rejected",
                   let message = detail["message"] as? String {
                    throw V6CloudError.rejectedMutation(message)
                }
                throw V6CloudError.conflict
            }
            guard (200..<300).contains(http.statusCode) else {
                let json = try? JSONSerialization.jsonObject(with: result) as? [String: Any]
                if http.statusCode == 403, json?["detail"] as? String == "请先验证邮箱" { throw V6CloudError.emailUnverified }
                throw V6CloudError.message(json?["detail"] as? String ?? "操作未完成（\(http.statusCode)），请稍后重试")
            }
            online = true
            return result
        } catch let error as URLError {
            online = false
            throw error
        }
    }
    func request<T: Decodable>(_ path: String, method: String = "GET", data: Data? = nil, authenticated: Bool = true) async throws -> T {
        let expected = generation
        var token: String?
        if authenticated {
            guard let session else { throw V6CloudError.expired }
            if session.expiresAt < Date().timeIntervalSince1970 + 30 { try await refresh() }
            guard expected == generation else { throw CancellationError() }
            token = self.session?.accessToken
        }
        let result: Data
        do { result = try await raw(path,method:method,data:data,token:token) }
        catch V6CloudError.expired where authenticated {
            try await refresh()
            guard expected == generation else { throw CancellationError() }
            result = try await raw(path,method:method,data:data,token:session?.accessToken)
        }
        guard expected == generation else { throw CancellationError() }
        return try JSONDecoder().decode(T.self, from: result)
    }
    private func refresh() async throws {
        if let refreshTask { _ = try await refreshTask.value; return }
        guard let current = session else { throw V6CloudError.expired }
        let expected = generation
        let task = Task { @MainActor in
            let data = try await raw("/api/v1/auth/refresh", method: "POST", data: body(["refreshToken": current.refreshToken]))
            let result = try JSONDecoder().decode(V6CloudSession.self, from: data)
            guard expected == generation else { throw CancellationError() }
            try setSession(result); return result
        }
        refreshTask = task
        defer { refreshTask = nil }
        do { _ = try await task.value }
        catch V6CloudError.expired {
            guard expected == generation else { throw CancellationError() }
            generation = UUID(); store?.detachCloudAccount(); store = nil
            do { try setSession(nil) } catch { session = nil }
            throw V6CloudError.expired
        }
    }
    func login(email: String, password: String) async throws {
        let result: V6CloudSession = try await request("/api/v1/auth/login", method: "POST", data: body(["email":email,"password":password]), authenticated:false)
        generation = UUID()
        try setSession(result)
    }
    func register(email: String, password: String, ageBand: String, guardianConfirmed: Bool) async throws -> V6CloudChallenge {
        var values: [String: Any] = ["email":email,"password":password,"ageBand":ageBand,"acceptedPolicy":policyVersion]
        if ageBand == "under14" {
            guard guardianConfirmed else { throw V6CloudError.message("请先请家长阅读并确认儿童隐私保护指引。") }
            values["childConsent"] = ["agrees":true,"isGuardian":true,"policyVersion":childPolicyVersion]
        }
        return try await request("/api/v1/auth/register", method:"POST", data:body(values), authenticated:false)
    }
    func requestCode(email: String, purpose: String) async throws -> V6CloudChallenge {
        try await request("/api/v1/auth/request-code?purpose=\(purpose)", method:"POST", data:body(["email":email]), authenticated:false)
    }
    func verify(_ challenge: UUID, code: String, password: String) async throws {
        let result: V6CloudSession = try await request("/api/v1/auth/verify-email", method:"POST", data:body(["challengeId":challenge.uuidString,"code":code,"password":password]), authenticated:false)
        generation = UUID()
        try setSession(result)
    }
    func reset(_ challenge: UUID, code: String, password: String) async throws {
        let _: V6CloudMessage = try await request("/api/v1/auth/reset-password", method:"POST", data:body(["challengeId":challenge.uuidString,"code":code,"password":password]), authenticated:false)
    }
    func updateProfile(name: String, city: String, preset: String? = nil) async throws {
        guard session != nil, let store, store.mode == .formal else { throw V6CloudError.expired }
        try store.queueCloudProfile(name:name,city:city,preset:preset)
        showSyncNotice("资料已保存在本机，等待同步");scheduleSynchronization()
    }
    private func pushProfile(_ pending: V6CloudPendingProfile) async throws {
        guard let current = session else { throw V6CloudError.expired }
        let profile: V6CloudProfile = try await request("/api/v1/me",method:"PATCH",data:body(["version":current.user.version,"displayName":pending.displayName,"city":pending.city,"presetAvatar":pending.preset ?? current.user.presetAvatar,"clearAvatar":pending.preset != nil]))
        guard var updated = session, updated.user.id == current.user.id,
              store?.mode == .formal else { throw CancellationError() }
        updated.user = profile; try setSession(updated)
        try store?.acknowledgeCloudProfile(pending.id,profile:profile)
    }
    func connect(_ store: V6ExperienceStore, onLocalReady: () -> Void = {}) async throws {
        guard let user = session?.user else { throw V6CloudError.expired }
        connecting = true
        defer { connecting = false }
        generation = UUID(); self.store = store; error = nil; conflict = false
        let expected = generation
        excludedCloudPhotos = []
        try store.attachCloudAccount(user)
        store.switchMode(to: .formal)
        store.cloudIsOnline = { [weak self] in self?.online == true }
        store.onCloudWrite = { [weak self] in self?.scheduleSynchronization() }
        store.onCloudProfileChange = { [weak self] name, city in
            Task { @MainActor in
                do {
                    guard self?.session?.user.id == user.id else { return }
                    try await self?.updateProfile(name:name,city:city)
                }
                catch { self?.error = "资料暂未同步：\(error.localizedDescription)" }
            }
        }
        store.onCloudAvatar = { [weak self] selection in
            guard let self, let profile = session?.user else { return }
            Task { @MainActor in
                do {
                    guard self.session?.user.id == profile.id else { return }
                    let name = self.store?.current.displayName ?? profile.displayName
                    let city = self.store?.current.city ?? profile.city
                    switch selection {
                    case .companion: try await self.updateProfile(name:name,city:city,preset:"companion")
                    case .preset(let avatar): try await self.updateProfile(name:name,city:city,preset:String(avatar.rawValue))
                    case .photo(let image):
                        if let data = image.jpegData(compressionQuality:0.85) { try await self.setAvatar(data:data) }
                    }
                } catch { self.error = "头像暂未同步：\(error.localizedDescription)" }
            }
        }
        onLocalReady()
        do {
            let profile: V6CloudProfile = try await request("/api/v1/me")
            guard expected == generation, store.mode == .formal else { throw CancellationError() }
            var updated = session!; updated.user = profile; try setSession(updated)
            store.applyCloudProfile(profile)
            await loadCapabilities()
            guard expected == generation, store.mode == .formal else { throw CancellationError() }
            if store.current.cloudPendingDataResetID != nil {
                conflict = true;status = "数据清除待确认"
                error = "上次清除结果尚未确认，请在账号与隐私中重试清除。自动同步已暂停。"
                return
            }
            if let avatarID = profile.avatarId {
                // A missing avatar must not prevent access to the account's garden.
                if let avatar = try? await downloadMedia(avatarID) {
                    guard expected == generation, store.mode == .formal else { throw CancellationError() }
                    store.cacheCloudAvatar(avatar)
                }
            }
            guard expected == generation, store.mode == .formal else { throw CancellationError() }
            if store.current.cloudPendingWrites?.isEmpty != false {
                let garden: V6CloudGarden = try await request("/api/v1/garden")
                guard expected == generation, store.mode == .formal else { throw CancellationError() }
                try store.acceptCloudGarden(garden)
                photoBackupEnabled = garden.photoBackupEnabled
                excludedCloudPhotos = Set(garden.photoBackupExcludedIDs ?? [])
            }
            connecting = false
            status = "已连接云端"; startAutomaticSync(); synchronize()
        } catch let error as URLError {
            guard expected == generation, store.mode == .formal else { throw CancellationError() }
            online = false; status = "离线 · 更改已保存在本机"
            showSyncNotice("离线 · 已保存在本机，联网后自动同步")
            startAutomaticSync(); scheduleRetry()
            if !store.hasCloudCache { throw error }
        }
    }
    func synchronize() {
        guard !connecting, session != nil, store?.mode == .formal, active, !conflict, !clearingData,
              store?.current.cloudPendingDataResetID == nil else { return }
        debounceTask?.cancel(); debounceTask = nil; dirtySince = nil
        if synchronization != nil { resyncRequested = true;return }
        retryTask?.cancel(); retryTask = nil
        let expected = generation
        // This cycle flushes the edits that existed when it began. New edits
        // retain their own idle window, including while a read is in flight.
        let writeIDs = Set(store?.current.cloudPendingWrites?.map(\.id) ?? [])
        let profileID = store?.current.cloudPendingProfile?.id
        syncing = true
        synchronization = Task { @MainActor [weak self] in
            guard let self else { return }
            var succeeded = false
            syncing = true
            status = "正在同步"
            defer {
                if expected == generation {
                    syncing = false; synchronization = nil
                    let again = resyncRequested;resyncRequested = false
                    if succeeded && again { synchronize() }
                }
            }
            do {
                let profile: V6CloudProfile = try await request("/api/v1/me")
                guard expected == generation, store?.mode == .formal, var current = session else { return }
                current.user = profile;try setSession(current);store?.applyCloudProfile(profile)
                while expected == generation, store?.mode == .formal, let pending = store?.current.cloudPendingProfile,
                      pending.id == profileID { try await pushProfile(pending) }
                while expected == generation, store?.mode == .formal, let store, let write = store.current.cloudPendingWrites?.first,
                      writeIDs.contains(write.id) {
                    let data = try store.prepareCloudWrite(write)
                    do {
                        let garden: V6CloudGarden = try await request("/api/v1/garden/mutations", method:"POST", data:data)
                        guard expected == generation, store.mode == .formal else { return }
                        try store.acknowledgeCloudWrite(write.id, garden:garden)
                        photoBackupEnabled = garden.photoBackupEnabled
                        excludedCloudPhotos = Set(garden.photoBackupExcludedIDs ?? [])
                    } catch V6CloudError.rejectedMutation(let message) {
                        guard write.reason == "行商兑换" || write.reason == "收获果实" else { throw V6CloudError.message(message) }
                        // Only an explicit server rejection permits removing an
                        // economic request; transport failures retain exact bytes.
                        let garden: V6CloudGarden = try await request("/api/v1/garden")
                        guard expected == generation, store.mode == .formal else { return }
                        try store.acknowledgeCloudWrite(write.id, garden:garden, rejected: true)
                        throw V6CloudError.rejectedMutation(message)
                    }
                }
                if expected == generation, let store, store.mode == .formal, store.current.cloudPendingWrites?.isEmpty != false {
                    let garden: V6CloudGarden = try await request("/api/v1/garden")
                    guard expected == generation, store.mode == .formal, store.current.cloudPendingWrites?.isEmpty != false else { return }
                    if garden.revision > (store.current.cloudRevision ?? 0) { try store.acceptCloudGarden(garden) }
                    photoBackupEnabled = garden.photoBackupEnabled
                    excludedCloudPhotos = Set(garden.photoBackupExcludedIDs ?? [])
                }
                status = "已同步"; error = nil;retryAttempt = 0
                succeeded = true
                noticeTask?.cancel(); syncNotice = nil
            } catch V6CloudError.rejectedMutation(let message) {
                guard expected == generation, store?.mode == .formal else { return }
                error = message; status = "本次操作未完成"; syncNotice = nil
                if store?.current.cloudPendingWrites?.isEmpty == false { scheduleRetry() }
            } catch V6CloudError.conflict {
                guard expected == generation, store?.mode == .formal else { return }
                conflict = true; status = "同步冲突 · 本机记录已保留"; error = V6CloudError.conflict.localizedDescription
                showSyncNotice("同步遇到冲突 · 本机记录已保留")
            } catch is CancellationError {
                return
            } catch {
                guard expected == generation, store?.mode == .formal else { return }
                self.error = error.localizedDescription; status = online ? "同步待重试" : "离线 · 更改已保存在本机"
                showSyncNotice(online ? "暂未同步 · 已保存在本机，稍后自动重试" : "离线 · 已保存在本机，联网后自动同步")
                scheduleRetry()
            }
        }
    }
    func synchronizeNow() async throws {
        guard session != nil, let store, store.mode == .formal, active, !clearingData else { throw V6CloudError.expired }
        guard !conflict, store.current.cloudPendingDataResetID == nil else { throw V6CloudError.conflict }
        let expected = generation
        synchronize()
        while let task = synchronization {
            await task.value
            try Task.checkCancellation()
            guard expected == generation else { throw CancellationError() }
        }
        if conflict { throw V6CloudError.conflict }
        if let error { throw V6CloudError.message(error) }
        guard store.current.cloudPendingWrites?.isEmpty != false, store.current.cloudPendingProfile == nil else {
            throw V6CloudError.message("还有更改等待同步，请稍后重试。")
        }
    }

    func clearAccountData(password:String) async throws {
        guard let store, let owner = session?.user.id, !clearingData else { throw V6CloudError.expired }
        let wasPending = store.current.cloudPendingDataResetID != nil
        let previousConflict = conflict
        let requestID = try store.beginCloudDataReset()
        clearingData = true
        generation = UUID();let expected = generation
        debounceTask?.cancel(); debounceTask = nil; dirtySince = nil
        synchronization?.cancel();synchronization = nil;syncing = false;resyncRequested = false
        retryTask?.cancel();retryTask = nil
        defer { clearingData = false }
        do {
            let garden:V6CloudGarden = try await request("/api/v1/me/data/reset",method:"POST",
                data:body(["requestId":requestID.uuidString,"password":password,"confirmed":true]))
            guard expected == generation, session?.user.id == owner else { throw CancellationError() }
            try store.finishCloudDataReset(garden)
            photoBackupEnabled = false;excludedCloudPhotos = [];conflict = false;error = nil
            status = "花园数据已清除";syncNotice = nil
            startAutomaticSync()
        } catch {
            guard expected == generation, session?.user.id == owner else { throw CancellationError() }
            if case V6CloudError.message(let message) = error, message == "密码不正确", !wasPending {
                try store.cancelCloudDataReset()
                conflict = previousConflict
            } else {
                conflict = true
                self.error = "清除结果尚未确认，自动同步已暂停。请重新输入密码并重试清除。"
            }
            throw error
        }
    }
    func refreshFromCloud() async throws {
        guard let store else { return }
        guard !clearingData,store.current.cloudPendingDataResetID == nil else {
            throw V6CloudError.message("请先重试并确认上次清除结果。")
        }
        let garden: V6CloudGarden = try await request("/api/v1/garden")
        try store.backupAndAcceptCloudGarden(garden)
        conflict = false; error = nil; status = "已恢复云端版本，本机修改保留为备份"
    }
    func importLegacy() async throws {
        guard let store else { return }
        let data = try store.legacyCloudImportBody()
        let garden: V6CloudGarden = try await request("/api/v1/garden/mutations",method:"POST",data:data)
        try store.finishLegacyCloudImport(garden)
        status = "旧数据已归属当前账号"
    }
    func setPhotoBackup(_ enabled: Bool) async throws {
        struct Setting: Decodable { let enabled: Bool }
        let _: Setting = try await request("/api/v1/photo-backup",method:"PATCH",data:body(["enabled":enabled]))
        photoBackupEnabled = enabled
        if enabled { try store?.markExistingPhotosAsLocalOnly() }
    }
    func upload(_ data: Data, kind: String, photoID: UUID? = nil, restoreDeleted: Bool = false) async throws -> V6CloudMedia {
        let expected = generation
        if session?.expiresAt ?? 0 < Date().timeIntervalSince1970 + 30 { try await refresh() }
        guard expected == generation else { throw CancellationError() }
        let boundary = "PlantQuest-\(UUID())"
        var content = Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"image.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8)
        content.append(data); content.append(Data("\r\n--\(boundary)--\r\n".utf8))
        let suffix = (photoID.map { "&photoId=\($0.uuidString)" } ?? "") + (restoreDeleted ? "&restoreDeleted=true" : "")
        let response = try await raw("/api/v1/media?kind=\(kind)\(suffix)",method:"POST",data:content,token:session?.accessToken,contentType:"multipart/form-data; boundary=\(boundary)")
        guard expected == generation else { throw CancellationError() }
        return try JSONDecoder().decode(V6CloudMedia.self,from:response)
    }
    func setAvatar(data: Data) async throws {
        let owner = session?.user.id
        _ = try await upload(data,kind:"avatar")
        guard session?.user.id == owner else { throw CancellationError() }
        let user: V6CloudProfile = try await request("/api/v1/me")
        guard var updated = session else { throw V6CloudError.expired }
        updated.user = user; try setSession(updated)
    }
    func media() async throws -> [V6CloudMedia] { try await request("/api/v1/media") }
    func deleteMedia(_ id: UUID, photoID: UUID? = nil) async throws {
        let _: V6CloudMessage = try await request("/api/v1/media/\(id.uuidString)",method:"DELETE")
        if let photoID { excludedCloudPhotos.insert(photoID) }
    }
    func downloadMedia(_ id: UUID) async throws -> Data {
        let expected = generation
        if session?.expiresAt ?? 0 < Date().timeIntervalSince1970 + 30 { try await refresh() }
        guard expected == generation else { throw CancellationError() }
        let result = try await raw("/api/v1/media/\(id.uuidString)",method:"GET",data:nil,token:session?.accessToken)
        guard expected == generation else { throw CancellationError() }; return result
    }
    func backupNewPhotos(includeHistory: Bool = false) async throws {
        guard photoBackupEnabled, let store, store.mode == .formal, let owner = session?.user.id else { return }
        let existing = try await media()
        guard store.mode == .formal, session?.user.id == owner else { return }
        let stored = Set(existing.compactMap(\.photoId))
        let excluded = Set(store.current.cloudLocalOnlyPhotoIDs ?? []).union(excludedCloudPhotos)
        for photo in store.current.archives.flatMap(\.photos) where photo.origin != .example && !stored.contains(photo.id) && (includeHistory || !excluded.contains(photo.id)) {
            guard session?.user.id == owner, store.mode == .formal, photoBackupEnabled else { return }
            if let url = store.photoURL(photo), let data = try? Data(contentsOf:url) {
                _ = try await upload(data,kind:"observation",photoID:photo.id,restoreDeleted:includeHistory)
            }
        }
    }
    func restorePhotos() async throws {
        guard let store, store.mode == .formal, let owner = session?.user.id else { return }
        for media in try await media() where media.kind == "observation" {
            guard store.mode == .formal, let photoID = media.photoId, store.needsCloudPhoto(photoID) else { continue }
            let data = try await downloadMedia(media.id)
            guard session?.user.id == owner, store.mode == .formal else { return }
            try store.restoreCloudPhoto(photoID,data:data)
        }
    }
    func signOut() {
        let refreshToken = session?.refreshToken
        generation = UUID(); synchronization?.cancel(); synchronization = nil
        debounceTask?.cancel(); debounceTask = nil; dirtySince = nil
        syncing = false;resyncRequested = false
        refreshTask?.cancel(); refreshTask = nil; store?.detachCloudAccount(); store = nil
        retryTask?.cancel();retryTask = nil;periodicTask?.cancel();periodicTask = nil
        noticeTask?.cancel();noticeTask = nil;syncNotice = nil;retryAttempt = 0
        networkMonitor?.cancel();networkMonitor = nil;supportsAvatarUpload = false
        do { try setSession(nil) } catch { session = nil; self.error = error.localizedDescription }
        online = false; status = "已退出登录"; conflict = false; photoBackupEnabled = false; excludedCloudPhotos = []
        if let refreshToken {
            Task { _ = try? await raw("/api/v1/auth/logout",method:"POST",data:body(["refreshToken":refreshToken])) }
        }
    }
    func deleteAccount(password: String, withdrawingChildConsent: Bool = false) async throws {
        let endpoint = withdrawingChildConsent ? "/api/v1/me/child-consent/withdraw" : "/api/v1/me/delete"
        let _: V6CloudMessage = try await request(endpoint,method:"POST",data:body(["password":password]))
        do { try store?.eraseCloudAccountCache() }
        catch { self.error = "云端账号已注销，本机缓存清理失败：\(error.localizedDescription)" }
        signOut()
    }
}
