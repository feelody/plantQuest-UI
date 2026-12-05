import Foundation

nonisolated struct V6HarvestCatalog: Decodable, Sendable {
    struct Material: Decodable, Identifiable, Sendable {
        let id: String
        let title: String
        let amount: Int
        let intervalHours: Int
        let windows: [String: [[Int]]]
        let sourceURLs: [String]
        var interval: TimeInterval { Double(intervalHours) * 3600 }
    }
    struct Furniture: Decodable, Identifiable, Sendable {
        let id: String
        let title: String
        let asset: String
        let columns: Int
        let rows: Int
        let recipe: [String: Int]
        let leftRect: [Double]
        let rightRect: [Double]
        var kind: V6GardenObjectKind { V6GardenObjectKind(rawValue: id)! }
    }
    let version: Int
    let referenceCellWidth: Double
    let visitHours: Int
    let minArrivalDays: Int
    let maxArrivalDays: Int
    let materials: [Material]
    let furniture: [Furniture]

    static let shared: Self? = {
        guard let url = Bundle.main.url(forResource: "v6-harvest", withExtension: "json"),
              let data = try? Data(contentsOf: url), let value = try? JSONDecoder().decode(Self.self, from: data),
              value.version == 1, value.materials.count == 5, value.furniture.count == 6 else { return nil }
        return value
    }()
    func material(_ id: String) -> Material? { materials.first { $0.id == id } }
    func item(_ id: String) -> Furniture? { furniture.first { $0.id == id } }
}

nonisolated struct V6HarvestBatch: Codable, Equatable, Sendable {
    var season: String
    var elapsed: TimeInterval
    var checkedAt: Date
    var ready: Bool
}

nonisolated struct V6MerchantJourney: Codable, Equatable, Sendable {
    let seed: UInt32
    let firstArrivedAt: Date
}

nonisolated struct V6MerchantRedemption: Codable, Equatable, Sendable {
    let id: UUID
    let visitIndex: Int
    let kind: String
}

nonisolated struct V6MerchantVisit: Equatable, Identifiable, Sendable {
    let index: Int
    let arrivesAt: Date
    let leavesAt: Date
    let nextArrivesAt: Date
    let offers: [String]
    var id: Int { index }
    func isPresent(at now: Date) -> Bool { arrivesAt <= now && now < leavesAt }
}

enum V6HarvestError: LocalizedError {
    case unavailable, notReady, absent, changedVisit, insufficientMaterials, paused
    var errorDescription: String? {
        switch self {
        case .unavailable: "收获兑换内容暂不可用，请稍后再试。"
        case .notReady: "种实还没到收获时间。"
        case .absent: "行商已经启程，等下次来访再兑换吧。"
        case .changedVisit: "行商的货物已更新，请重新选择。"
        case .insufficientMaterials: "种实还不够，可以继续照料和收获。"
        case .paused: "植物正在恢复，下一批种实暂缓生长。"
        }
    }
}

enum V6HarvestPolicy {
    static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        return value
    }

    static func season(for material: V6HarvestCatalog.Material, city: String, now: Date) -> (id: String, start: Date, end: Date)? {
        let year = calendar.component(.year, from: now)
        for y in (year - 1)...year {
            for (index, window) in (material.windows[city] ?? material.windows["default"] ?? []).enumerated() where window.count == 2 {
                func date(_ md: Int, _ year: Int) -> Date? {
                    calendar.date(from: DateComponents(year: year, month: md / 100, day: md % 100))
                }
                guard let start = date(window[0], y), let last = date(window[1], y + (window[1] < window[0] ? 1 : 0)),
                      let end = calendar.date(byAdding: .day, value: 1, to: last), start <= now && now < end else { continue }
                return ("\(material.id):\(y):\(index)", start, end)
            }
        }
        return nil
    }

    static func isRecovering(_ object: V6GardenObject, in state: V6ExperienceSnapshot, now: Date) -> Bool {
        (state.taskInstances ?? []).contains {
            $0.plantID == object.id && $0.definition.template == .environmentAdjustment
                && $0.issuedAt <= now && ($0.recoveredAt == nil || $0.recoveredAt! > now)
        }
    }

    /// Union overlapping damage intervals so two tasks cannot pause time twice.
    static func productiveSeconds(for id: UUID, from start: Date, to end: Date, in state: V6ExperienceSnapshot) -> TimeInterval {
        guard end > start else { return 0 }
        let pauses = (state.taskInstances ?? []).filter { $0.plantID == id && $0.definition.template == .environmentAdjustment }
            .map { (max(start, $0.issuedAt), min(end, $0.recoveredAt ?? end)) }
            .filter { $0.1 > $0.0 }.sorted { $0.0 < $1.0 }
        var cursor = start, paused: TimeInterval = 0
        for (a, b) in pauses {
            let lower = max(cursor, a)
            if b > lower { paused += b.timeIntervalSince(lower); cursor = b }
        }
        return max(0, end.timeIntervalSince(start) - paused)
    }

    static func reconcile(_ state: inout V6ExperienceSnapshot, now: Date, catalog: V6HarvestCatalog? = .shared) {
        guard let catalog else { return }
        for index in state.objects.indices {
            let object = state.objects[index]
            guard let material = catalog.material(object.kind.rawValue) else { continue }
            guard object.growth >= 100, let season = season(for: material, city: state.city, now: now) else {
                state.objects[index].harvestBatch = nil
                continue
            }
            var batch = object.harvestBatch
            if batch?.season != season.id {
                let maturity = object.growthUpdatedAt ?? now
                batch = .init(season: season.id, elapsed: 0,
                              checkedAt: max(season.start, maturity, object.lastHarvestAt ?? season.start), ready: false)
            }
            guard var value = batch else { continue }
            if !value.ready, now >= value.checkedAt {
                value.elapsed = min(material.interval, value.elapsed + productiveSeconds(for: object.id, from: value.checkedAt, to: now, in: state))
                value.checkedAt = now
                value.ready = value.elapsed >= material.interval
            }
            state.objects[index].harvestBatch = value
        }
    }

    /// Stable 32-bit PRNG is shared with the server. A saved journey never rerolls.
    static func visit(for journey: V6MerchantJourney, now: Date, catalog: V6HarvestCatalog? = .shared) -> V6MerchantVisit? {
        guard let catalog, now >= journey.firstArrivedAt, now.timeIntervalSince(journey.firstArrivedAt) < 200 * 366 * 86400 else { return nil }
        var rng = journey.seed
        func random(_ count: Int) -> Int {
            rng = 1_664_525 &* rng &+ 1_013_904_223
            return Int(rng) % count
        }
        var arrival = journey.firstArrivedAt, index = 0, previous: [String] = []
        while true {
            var shuffled = catalog.furniture.map(\.id)
            for i in stride(from: shuffled.count - 1, through: 1, by: -1) { shuffled.swapAt(i, random(i + 1)) }
            let fresh = shuffled.filter { !previous.contains($0) }
            var offers = Array(fresh.prefix(2))
            offers += shuffled.filter { !offers.contains($0) }.prefix(3 - offers.count)
            let next = arrival.addingTimeInterval(Double(catalog.minArrivalDays + random(catalog.maxArrivalDays - catalog.minArrivalDays + 1)) * 86400)
            if now < next {
                return .init(index: index, arrivesAt: arrival,
                             leavesAt: arrival.addingTimeInterval(Double(catalog.visitHours) * 3600), nextArrivesAt: next, offers: offers)
            }
            previous = offers; arrival = next; index += 1
        }
    }
}

extension V6ExperienceStore {
    var harvestMaterials: [String: Int] { current.harvestMaterials ?? [:] }
    var merchantVisit: V6MerchantVisit? {
        current.merchantJourney.flatMap { V6HarvestPolicy.visit(for: $0, now: gardenNow) }
    }
    var merchantIsPresent: Bool { merchantVisit?.isPresent(at: gardenNow) == true }
    var pendingMerchantRedemption: V6MerchantRedemption? {
        guard mode == .formal, let write = current.cloudPendingWrites?.first(where: { $0.reason == "行商兑换" }) else { return nil }
        return (try? JSONDecoder().decode(V6ExperienceSnapshot.self, from: write.snapshot))?.merchantRedemption
    }
    func harvestableObject(_ id: UUID) -> V6GardenObject? {
        guard let object = current.objects.first(where: { $0.id == id }),
              V6HarvestCatalog.shared?.material(object.kind.rawValue) != nil else { return nil }
        var state = current
        state.objects = [object]
        V6HarvestPolicy.reconcile(&state, now: gardenNow)
        return state.objects.first { $0.id == id }
    }
    func canHarvest(_ id: UUID) -> Bool { harvestableObject(id)?.harvestBatch?.ready == true }
    func harvestHint(_ id: UUID) -> String? {
        guard let object = harvestableObject(id), let material = V6HarvestCatalog.shared?.material(object.kind.rawValue) else { return nil }
        if object.growth < 100 { return "长成后可收获\(material.title)" }
        guard let batch = object.harvestBatch else { return "等待\(material.title)的收获季" }
        if batch.ready { return "\(material.title) ×\(material.amount) 可以收获了" }
        if V6HarvestPolicy.isRecovering(object, in: current, now: gardenNow) { return "植物恢复后继续结实" }
        return "下一批\(material.title)约 \(Int(ceil(max(0, material.interval - batch.elapsed) / 3600))) 小时后成熟"
    }
    func canExchangeWithMerchant(_ item: V6HarvestCatalog.Furniture) -> Bool {
        merchantIsPresent && merchantVisit?.offers.contains(item.id) == true
            && item.recipe.allSatisfy { harvestMaterials[$0.key, default: 0] >= $0.value }
    }
}
