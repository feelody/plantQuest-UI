import Foundation

private struct OutboxFailure: Error { let message: String }
@main struct OutboxChecks {
    @MainActor static func main() throws {
        var checks = 0
        func check(_ value: Bool, _ message: String) throws {
            guard value else { throw OutboxFailure(message: message) }; checks += 1
        }
        let root = URL(fileURLWithPath: "/private/tmp/plantquest-outbox-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("formal.json")
        let now = Date(timeIntervalSince1970: 1792627200)
        let profile = V6CloudProfile(id: UUID(), email: "outbox@example.com", displayName: "测试", city: "上海市", presetAvatar: "companion", version: 0)
        func makeStore() throws -> V6ExperienceStore {
            let value = V6ExperienceStore(saveURL: source, now: { now })
            try value.attachCloudAccount(profile); value.cloudIsOnline = { false }; return value
        }
        let store = try makeStore()
        var seed = V6ExperienceSnapshot.formal
        seed.points = 500; seed.level = 5; seed.experience = 200
        seed.didCompleteFirstGardenGuide = true; seed.didCompleteGinkgoExample = true
        seed.inventory = [.ginkgo: 2, .bench: 1]
        seed.earnedBadgeIDs = ["album-01", "album-03"]
        seed.archives = [.init(species: "ginkgo", nickname: "银杏", isExample: false, isBoundToRealPlant: true, photos: [])]
        let archiveID = seed.archives[0].id
        var earlierForecast = seed
        earlierForecast.continuousTwinStates = [archiveID: .init(observed: [:], predicted: [:], windows: [], computedDay: "2026-10-21", city: "上海市")]
        var refreshedForecast = earlierForecast
        refreshedForecast.gardenName = "预报更新时的布置"
        refreshedForecast.continuousTwinStates = [archiveID: .init(observed: [:], predicted: [:], windows: [], computedDay: "2026-10-22", city: "上海市")]
        let encoder = JSONEncoder()
        try check(try V6CloudSync.coalescingKey(before: encoder.encode(earlierForecast), after: encoder.encode(refreshedForecast), inventoryDelta: [:]) == "layout",
                  "derived forecast refreshes do not split an otherwise coalescible layout edit")
        refreshedForecast.inventory[.ginkgo] = 3
        try check(try V6CloudSync.coalescingKey(before: encoder.encode(earlierForecast), after: encoder.encode(refreshedForecast), inventoryDelta: ["ginkgo": 1]) == nil,
                  "forecast refreshes never allow a purchase to merge into a layout edit")
        try store.acceptCloudGarden(.init(revision: 0, snapshot: seed, photoBackupEnabled: false, serverTime: now.timeIntervalSince1970))
        func proposal(_ write: V6CloudPendingWrite) throws -> V6ExperienceSnapshot {
            let data = try store.prepareCloudWrite(write)
            let wire = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            let object = wire["snapshot"] as! [String: Any]
            try check(object["cloudConfirmedSnapshot"] == nil && object["cloudPendingWrites"] == nil, "local caches never enter wire snapshots")
            return try JSONDecoder().decode(V6ExperienceSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
        }
        // Normalize existing content once before exercising a continuous editing session.
        store.renameGarden("开始")
        if let write = store.current.cloudPendingWrites?.first {
            try store.acknowledgeCloudWrite(write.id, garden: .init(revision: 1, snapshot: proposal(write), photoBackupEnabled: false, serverTime: now.timeIntervalSince1970))
        }
        for row in 7...9 { for column in 7...9 { try store.dig(.init(column: column, row: row)) } }
        try check(store.current.cloudPendingWrites?.count == 1, "nine offline digs share one unsent request")
        try check(store.current.dugCells.count == 9 && store.current.points == 482, "offline digging is visible and charges the local balance immediately")
        let plantID = UUID()
        try store.placeFromBag(.ginkgo, at: .init(column: 7, row: 7), id: plantID)
        try store.placeFromBag(.bench, at: .init(column: 2, row: 0))
        let benchID = store.current.objects.first { $0.kind == .bench }!.id
        try store.move(benchID, to: .init(column: 10, row: 11))
        try store.move(benchID, to: .init(column: 11, row: 11))
        store.renameGarden("第一次命名"); store.renameGarden("最后的名字")
        try check(store.current.cloudPendingWrites?.count == 4, "planting remains ordered while consecutive moves and metadata coalesce")
        try check(store.current.inventory[.ginkgo] == 1 && store.current.inventory[.bench] == 0, "offline placement consumes its real local inventory")
        let reopened = try makeStore()
        try check(reopened.current.cloudPendingWrites?.count == 4 && reopened.current.gardenName == "最后的名字", "offline edits and compacted outbox survive relaunch")
        try check(reopened.current.inventory == store.current.inventory, "optimistic inventory survives relaunch")
        let first = store.current.cloudPendingWrites!.first!
        var confirmedDig = try proposal(first)
        try check(confirmedDig.objects.isEmpty, "preparing the first write never applies later placements early")
        let bytes = try store.prepareCloudWrite(first)
        try store.dig(.init(column: 5, row: 3))
        try check(try store.prepareCloudWrite(first) == bytes, "later edits cannot alter an in-flight idempotency body")
        let pointsBeforeReply = store.current.points
        confirmedDig.points -= 1
        try store.acknowledgeCloudWrite(first.id, garden: .init(revision: 2, snapshot: confirmedDig, photoBackupEnabled: false, serverTime: now.timeIntervalSince1970))
        try check(store.current.points == pointsBeforeReply - 1, "server correction preserves the deltas of subsequent offline edits")
        try check(store.current.objects.count == 2 && store.current.gardenName == "最后的名字", "acknowledgement never flashes away newer edits")
        try check(store.current.cloudPendingWrites?.count == 4, "acknowledgement removes only its own request")
        let planting = store.current.cloudPendingWrites!.first!
        var confirmedPlant = try proposal(planting)
        try check(confirmedPlant.objects.count == 1 && confirmedPlant.objects[0].id == plantID, "later furniture remains outside the planting request")
        let serverPlantDate = now.addingTimeInterval(100)
        confirmedPlant.objects[0].plantedAt = serverPlantDate
        confirmedPlant.objects[0].growthUpdatedAt = serverPlantDate
        try store.acknowledgeCloudWrite(planting.id, garden: .init(revision: 3, snapshot: confirmedPlant, photoBackupEnabled: false, serverTime: now.timeIntervalSince1970))
        try check(store.current.objects.first { $0.id == plantID }?.plantedAt == serverPlantDate, "unmodified timestamps retain the server canonical value")
        var revision = 3
        while let write = store.current.cloudPendingWrites?.first {
            let prepared = try proposal(write)
            try check(prepared.objects.first { $0.id == plantID }?.plantedAt == serverPlantDate, "later requests cannot replay a stale planting timestamp")
            revision += 1
            try store.acknowledgeCloudWrite(write.id, garden: .init(revision: revision, snapshot: prepared, photoBackupEnabled: false, serverTime: now.timeIntervalSince1970))
        }
        try check(store.current.gardenName == "最后的名字" && store.current.objects.count == 2, "draining the queue preserves the final layout and name")
        try check(store.current.objects.first { $0.id == benchID }?.anchor == .init(column: 11, row: 11), "only the last requested furniture position is uploaded")
        try check(store.current.inventory[.ginkgo] == 1 && store.current.inventory[.bench] == 0, "acknowledgement does not double-apply inventory deltas")
        try check(store.current.dugCells.count == 10 && store.current.points == 479, "compaction preserves the total digging charge plus authoritative correction")
        // A prepared request is immutable even when later edits have the same coalescing key.
        try store.dig(.init(column: 6, row: 3))
        let inFlight = store.current.cloudPendingWrites!.first!
        let original = try store.prepareCloudWrite(inFlight)
        try store.dig(.init(column: 7, row: 3)); try store.dig(.init(column: 8, row: 3))
        try check(store.current.cloudPendingWrites?.count == 2, "only the unsent tail coalesces behind an in-flight request")
        try check(store.current.cloudPendingWrites!.first!.id == inFlight.id && (try store.prepareCloudWrite(inFlight)) == original, "in-flight identity and bytes survive compaction")
        let durable = try makeStore()
        try check(try durable.prepareCloudWrite(durable.current.cloudPendingWrites!.first!) == original, "the exact retry body survives process restart")
        var legacyBefore = V6ExperienceSnapshot.formal
        legacyBefore.layoutVersion = 2; legacyBefore.points = 87
        legacyBefore.objects = [.init(kind: .ginkgo, anchor: .init(column: 13, row: 10), growth: 62)]
        legacyBefore.dugCells = legacyBefore.objects[0].occupiedCells
        var legacyAfter = legacyBefore; legacyAfter.gardenName = "离线改名"
        let legacyWrite = V6CloudPendingWrite(snapshot: try encoder.encode(legacyAfter), reason: "修改花园名称",
            inventoryDelta: [:], objectsChanged: false, baseSnapshot: try encoder.encode(legacyBefore), coalescingKey: "layout")
        var migratedServer = legacyBefore; V6GardenLayout.migrate(&migratedServer)
        let replayed = try V6CloudSync.applying(legacyWrite, to: migratedServer)
        try check(replayed.layoutVersion == 3 && replayed.gardenName == "离线改名" && replayed.points == 87,
                  "legacy offline edit rebases onto the new grid without charging for relocation")
        try check(replayed.objects == migratedServer.objects && replayed.dugCells == migratedServer.dugCells,
                  "old outbox does not undo migration or duplicate the plant")
        print("PASS: \(checks) offline outbox, compaction, replay and canonical-state checks; no simulator/network")
    }
}
