import Foundation

/// Product tuning lives here; points, experience and observation evidence are
/// separate. Compressed ages below describe game pacing, not a real plant's age.
enum V6ProgressionPolicy {
    static let birdShopUnlockLevel = 3
    static let birdShopUnlockEvent = "unlock:bird-shop"
    static let dailyCarePointLimit = 20
    static let careCooldowns: [TimeInterval] = [10 * 60, 30 * 60, 90 * 60, 4.5 * 3600, 13.5 * 3600]

    /// Local calendar cycles start at 23:59, as specified by the PRD.
    /// Calendar arithmetic keeps the boundary stable across DST transitions.
    static func careCycleStart(at date: Date, calendar: Calendar = .current) -> Date {
        let day = calendar.startOfDay(for: date)
        let reset = calendar.date(bySettingHour: 23, minute: 59, second: 0, of: day)!
        if date >= reset { return reset }
        let previous = calendar.date(byAdding: .day, value: -1, to: day)!
        return calendar.date(bySettingHour: 23, minute: 59, second: 0, of: previous)!
    }

    static func careCount(_ count: Int?, lastCareAt: Date?, at now: Date) -> Int {
        guard let lastCareAt, careCycleStart(at: lastCareAt) == careCycleStart(at: now) else { return 0 }
        // Legacy saves may contain a timestamp without a count.
        return max(1, count ?? 1)
    }

    static func nextCareAt(count: Int?, lastCareAt: Date?, now: Date) -> Date? {
        let activeCount = careCount(count, lastCareAt: lastCareAt, at: now)
        guard activeCount > 0, let lastCareAt else { return nil }
        let delay = careCooldowns[min(activeCount - 1, careCooldowns.count - 1)]
        let nextDay = Calendar.current.date(byAdding: .day, value: 1, to: careCycleStart(at: now))!
        return min(lastCareAt.addingTimeInterval(delay), nextDay)
    }

    static func careWaitDescription(until date: Date, now: Date = .now) -> String {
        let minutes = max(1, Int(ceil(date.timeIntervalSince(now) / 60)))
        if minutes < 60 { return "约 \(minutes) 分钟后可再次照料" }
        let hours = minutes / 60, remainder = minutes % 60
        return "约 \(hours) 小时\(remainder == 0 ? "" : " \(remainder) 分钟")后可再次照料"
    }
    static let pauseAfter: TimeInterval = 48 * 60 * 60
    static let wateringGrowth = 4
    static let fertilizerGrowth = 6

    static func growthDuration(for kind: V6GardenObjectKind) -> TimeInterval {
        let isTree = kind.definition?.category == .tree
        let compressedTargetAge = isTree ? 20.0 : 4.0
        let duration = 16 * log1p(compressedTargetAge) * 60 * 60
        return min(96 * 60 * 60, max(24 * 60 * 60, duration))
    }

    static func minimumExperience(for level: Int) -> Int {
        let thresholds = [0, 20, 60, 120, 200, 300, 420, 560, 720, 900]
        return thresholds[min(10, max(1, level)) - 1]
    }

    static func level(for experience: Int) -> Int {
        (1...10).last { minimumExperience(for: $0) <= max(0, experience) } ?? 1
    }

    static func unlockDescription(for level: Int) -> String? {
        switch level {
        case 3: "小鸟商店、圆凳、长椅、花箱和叶灯已开放"
        case 6: "观察桌、工具架已开放"
        case 7: "小鸟饮水台、小石井已开放"
        case 8: "开花藤架已开放"
        case 9: "小喷泉已开放"
        case 10: "花园秋千已开放"
        default: nil
        }
    }

    static func requiredLevel(for kind: V6GardenObjectKind) -> Int {
        switch kind {
        case .stool, .bench, .flowerbox, .lamp, .sign, .birdStation: birdShopUnlockLevel
        case .observationDesk, .toolRack: 6
        case .birdBath, .well: 7
        case .trellis: 8
        case .fountain: 9
        case .swing: 10
        default: 1
        }
    }
}

enum V6PlantCareState: Equatable {
    case growing, paused, cooldown, mature
    var title: String {
        switch self {
        case .growing: "生长中"
        case .paused: "暂停中"
        case .cooldown: "照料中"
        case .mature: "已长成"
        }
    }
}

struct V6CareResult: Identifiable {
    let id = UUID()
    let plantID: UUID
    let previousGrowth: Int
    let growth: Int
    let nextCareAt: Date?
    let fertilized: Bool
}
