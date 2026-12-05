import Foundation

struct HarvestCheckFailure: Error { let message: String }
@main struct HarvestChecks {
    @MainActor static func main() throws {
        var count = 0
        func check(_ value: Bool, _ message: String) throws {
            guard value else { throw HarvestCheckFailure(message: message) }; count += 1
        }
        func rejects(_ message: String, _ action: () throws -> Void) throws {
            do { try action() } catch { count += 1; return }
            throw HarvestCheckFailure(message: message)
        }
        func date(_ month: Int, _ day: Int, year: Int = 2026) -> Date {
            V6HarvestPolicy.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 9))!
        }
        let catalog = V6HarvestCatalog.shared!
        let root = URL(fileURLWithPath: "/private/tmp/plantquest-harvest-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let defaults = UserDefaults(suiteName: "PlantQuestHarvest.\(UUID())")!
        var now = date(10, 1)
        func makeStore(_ state: V6ExperienceSnapshot) throws -> V6ExperienceStore {
            let url = root.appendingPathComponent("\(UUID()).json")
            try JSONEncoder().encode(state).write(to: url)
            return V6ExperienceStore(defaults: defaults, saveURL: url,
                                     competitionSaveURL: root.appendingPathComponent("\(UUID()).json"), now: { now })
        }
        func mature(_ kind: V6GardenObjectKind) -> V6GardenObject {
            var object = V6GardenObject(kind: kind, anchor: .init(column: 5, row: 5), growth: 100)
            object.preciseGrowth = 100; object.growthUpdatedAt = date(9, 25); object.plantedAt = date(9, 1)
            return object
        }
        var seed = V6ExperienceSnapshot.formal
        seed.city = "杭州"; seed.didCompleteFirstGardenGuide = true
        seed.objects = [mature(.ginkgo)]; seed.dugCells = seed.objects[0].occupiedCells
        let store = try makeStore(seed), plant = seed.objects[0]
        try check(store.canHarvest(plant.id), "mature seed accumulates a seasonal batch offline")
        try store.harvest(plant.id)
        try check(store.harvestMaterials["ginkgo"] == 3, "harvest adds material, not furniture or plant seeds")
        try check(store.merchantIsPresent && store.merchantVisit?.index == 0, "first harvest starts the teaching visit")
        try check(store.current.merchantJourney?.firstArrivedAt == now, "arrival uses garden clock")
        let data = try JSONEncoder().encode(store.current)
        try rejects("a batch cannot be collected twice") { try store.harvest(plant.id) }
        try check(try JSONEncoder().encode(store.current).count == data.count && store.harvestMaterials["ginkgo"] == 3, "failed harvest leaves inventory unchanged")
        now = now.addingTimeInterval(48 * 3600)
        try check(!store.canHarvest(plant.id) && !store.merchantIsPresent, "species interval and exact visit expiry")
        now = now.addingTimeInterval(24 * 3600)
        try store.harvest(plant.id)
        try check(store.harvestMaterials["ginkgo"] == 6, "second batch arrives after 72 hours")
        now = date(11, 1)
        try check(!store.canHarvest(plant.id), "ginkgo stops outside harvest season")
        try rejects("out of season harvest rejected") { try store.harvest(plant.id) }
        try check(store.harvestMaterials["ginkgo"] == 6, "collected materials survive season end")
        now = date(10, 1)
        let careStore = try makeStore(seed)
        _ = try careStore.care(for: plant.id, fertilize: false)
        try check(careStore.canHarvest(plant.id), "care does not erase offline harvest time")
        var bagSeed = seed
        bagSeed.objects[0].harvestBatch = .init(season: "ginkgo:2026:0", elapsed: 24 * 3600, checkedAt: now, ready: false)
        let bagStore = try makeStore(bagSeed)
        now = now.addingTimeInterval(12 * 3600)
        try bagStore.retrieve(plant.id)
        let savedElapsed = bagStore.current.retrievedPlants![0].harvestBatch!.elapsed
        try check(savedElapsed == 36 * 3600, "retrieval preserves accrued batch time")
        now = now.addingTimeInterval(7 * 86400)
        try bagStore.place(.ginkgo, at: plant.anchor)
        try check(!bagStore.canHarvest(plant.id), "time in bag does not produce materials")
        now = now.addingTimeInterval(36 * 3600)
        try check(bagStore.canHarvest(plant.id), "batch resumes after returning to garden")
        var nextYear = store.current
        V6HarvestPolicy.reconcile(&nextYear, now: date(9, 1, year: 2027))
        try check(nextYear.objects[0].harvestBatch?.elapsed == 9 * 3600, "only the first nine hours of the new season count")

        for material in catalog.materials {
            var state = seed; state.objects = [mature(.init(rawValue: material.id)!)]; state.city = "上海"
            V6HarvestPolicy.reconcile(&state, now: date(10, 1))
            try check(state.objects[0].harvestBatch?.ready == true, "\(material.id) has its own season and batch")
            V6HarvestPolicy.reconcile(&state, now: date(1, 1, year: 2027))
            try check(state.objects[0].harvestBatch == nil, "\(material.id) clears uncollected out of season")
        }
        var damaged = seed
        let definition = V6ContentCatalog.shared.tasks.first { $0.template == .environmentAdjustment }!
        var task = V6TaskInstance(definition: definition, plantID: plant.id, issuedAt: date(10, 2))
        task.recoveredAt = date(10, 4)
        var overlapping = V6TaskInstance(definition: definition, plantID: plant.id, issuedAt: date(10, 3))
        overlapping.recoveredAt = date(10, 5)
        damaged.taskInstances = [task, overlapping]
        try check(V6HarvestPolicy.productiveSeconds(for: plant.id, from: date(10, 1), to: date(10, 7), in: damaged) == 3 * 86400,
                  "overlapping damage pauses are counted once")

        now = date(10, 1)
        let journey = V6MerchantJourney(seed: 42, firstArrivedAt: now)
        let first = V6HarvestPolicy.visit(for: journey, now: now)!
        try check(first.offers.count == 3 && Set(first.offers).count == 3, "three unique offers")
        try check(first.offers == ["ginkgoRocker", "cherryScreen", "ginkgoLantern"], "cross-platform PRNG fixture")
        var seen = Set<String>(), visit = first
        for _ in 0..<60 {
            try check((3 * 86400...5 * 86400).contains(visit.nextArrivesAt.timeIntervalSince(visit.arrivesAt)), "arrival spacing")
            try check(visit.leavesAt.timeIntervalSince(visit.arrivesAt) == 48 * 3600, "48 hour stay")
            seen.formUnion(visit.offers)
            let next = V6HarvestPolicy.visit(for: journey, now: visit.nextArrivesAt)!
            try check(Set(next.offers).subtracting(visit.offers).count >= 2, "at least two fresh offers")
            visit = next
        }
        try check(seen.count == 6, "all six pieces appear across visits")
        try check(V6HarvestPolicy.visit(for: journey, now: visit.arrivesAt) == visit, "offline visits are deterministic")
        var wallet = seed
        wallet.merchantJourney = journey
        wallet.harvestMaterials = Dictionary(uniqueKeysWithValues: catalog.materials.map { ($0.id, 100) })
        let exchangeStore = try makeStore(wallet), item = catalog.item(first.offers[0])!
        try exchangeStore.exchangeWithMerchant(item.kind, visitIndex: 0)
        try exchangeStore.exchangeWithMerchant(item.kind, visitIndex: 0)
        try check(exchangeStore.current.inventory[item.kind] == 2, "same visit permits repeat exchanges")
        for (id, amount) in item.recipe { try check(exchangeStore.harvestMaterials[id] == 100 - 2 * amount, "recipe debit") }
        try check(exchangeStore.current.points == 0, "merchant never spends points")
        let before = exchangeStore.harvestMaterials
        try rejects("stale offer rejected") { try exchangeStore.exchangeWithMerchant(item.kind, visitIndex: 1) }
        try check(exchangeStore.harvestMaterials == before, "failed exchange never charges")
        var empty = wallet; empty.harvestMaterials = [:]
        let emptyStore = try makeStore(empty)
        try rejects("insufficient materials") { try emptyStore.exchangeWithMerchant(item.kind, visitIndex: 0) }
        now = first.leavesAt
        try rejects("expired visit cannot exchange") { try exchangeStore.exchangeWithMerchant(item.kind, visitIndex: 0) }
        for item in catalog.furniture {
            try check(item.kind.shopCost == nil, "special furniture is merchant exclusive")
            for right in [false, true] {
                let object = V6GardenObject(kind: item.kind, anchor: .init(column: 5, row: 5), facesRight: right)
                let rect = right ? item.rightRect : item.leftRect
                let geometry = V6GardenArtworkGeometry.forObject(object)
                try check(abs(geometry.size.width - rect[2] * 48 / 72.8) < 0.001 && abs(geometry.size.height - rect[3] * 48 / 72.8) < 0.001,
                          "Figma subject geometry is preserved for \(object.artworkAsset)")
                let expectedY = (rect[1] + rect[3] / 2 - Double(object.footprint.columns + object.footprint.rows) * 9.1) * 48 / 72.8
                try check(abs(geometry.offset.height - expectedY) < 0.001, "ground alignment follows the design grid")
                let asset = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("PlantQuest/Assets.xcassets/\(object.artworkAsset).imageset/\(object.artworkAsset).png")
                try check((try? Data(contentsOf: asset).count) ?? 0 > 0, "Figma artwork is installed locally")
            }
        }
        let decoded = try JSONDecoder().decode(V6ExperienceSnapshot.self, from: JSONEncoder().encode(exchangeStore.current))
        try check(decoded.harvestMaterials == exchangeStore.harvestMaterials && decoded.merchantJourney == journey, "wallet and journey persist")
        var oldJSON = try JSONSerialization.jsonObject(with: JSONEncoder().encode(seed)) as! [String: Any]
        for key in ["harvestMaterials", "merchantJourney", "merchantRedemption"] { oldJSON.removeValue(forKey: key) }
        try check(try JSONDecoder().decode(V6ExperienceSnapshot.self, from: JSONSerialization.data(withJSONObject: oldJSON)).harvestMaterials == nil, "old save is readable")

        now = date(10, 1)
        let cloudStore = try makeStore(.formal)
        let profile = V6CloudProfile(id: UUID(), email: "merchant@example.com", displayName: "测试", city: "杭州", presetAvatar: "companion", version: 0)
        try cloudStore.attachCloudAccount(profile)
        try cloudStore.acceptCloudGarden(.init(revision: 0, snapshot: wallet, photoBackupEnabled: false, serverTime: now.timeIntervalSince1970))
        cloudStore.cloudIsOnline = { true }
        try cloudStore.exchangeWithMerchant(item.kind, visitIndex: 0)
        try check(cloudStore.harvestMaterials[item.recipe.keys.first!] == 100 - item.recipe[item.recipe.keys.first!]! && cloudStore.current.inventory[item.kind, default: 0] == 1,
                  "local exchange and outbox commit together before confirmation")
        try check(cloudStore.pendingMerchantRedemption?.kind == item.id, "uncertain exchange is persisted for reopening the panel")
        try rejects("second economic mutation waits for synchronization") { try cloudStore.exchangeWithMerchant(item.kind, visitIndex: 0) }
        let pending = cloudStore.current.cloudPendingWrites!.first!
        let wire = try cloudStore.prepareCloudWrite(pending)
        try check(try cloudStore.prepareCloudWrite(pending) == wire, "retry reuses identical request")
        let confirmed = try JSONDecoder().decode(V6ExperienceSnapshot.self, from: pending.snapshot)
        try cloudStore.acknowledgeCloudWrite(pending.id, garden: .init(revision: 1, snapshot: confirmed, photoBackupEnabled: false, serverTime: now.timeIntervalSince1970))
        try check(cloudStore.current.inventory[item.kind] == 1 && cloudStore.pendingMerchantRedemption == nil,
                  "server confirmation publishes furniture exactly once")
        cloudStore.cloudIsOnline = { false }
        try rejects("offline merchant exchange cannot debit provisional balances") { try cloudStore.exchangeWithMerchant(item.kind, visitIndex: 0) }

        let screen = catalog.item("cherryScreen")!.kind
        var layout = V6ExperienceSnapshot.formal
        let screenObject = V6GardenObject(kind: screen, anchor: .init(column: 6, row: 7))
        let blocker = V6GardenObject(kind: .stool, anchor: .init(column: 6, row: 9))
        layout.objects = [screenObject, blocker]
        let layoutStore = try makeStore(layout)
        try rejects("screen rotation respects new occupied cells") { try layoutStore.rotate(screenObject.id) }
        try check(!layoutStore.current.objects[0].facesRight, "failed rotation is atomic")
        try layoutStore.retrieve(blocker.id); try layoutStore.rotate(screenObject.id)
        let rotated = layoutStore.current.objects[0]
        try check(rotated.footprint.columns == 2 && rotated.footprint.rows == 4 && rotated.occupiedCells.count == 8, "screen becomes 2 by 4")
        try check(rotated.artworkAsset == "GardenFurnitureCherryScreenRight" && !rotated.mirrorsArtwork, "use exact right artwork")
        let size = CGSize(width: 393, height: 852)
        let point = V6GardenProjection.point(for: rotated, in: size)
        try check(V6GardenProjection.anchor(at: point, kind: screen, facesRight: true, in: size) == rotated.anchor, "projection uses rotated footprint")
        print("PASS: \(count) harvest and merchant checks; actual store, clock, persistence and collisions")
    }
}
