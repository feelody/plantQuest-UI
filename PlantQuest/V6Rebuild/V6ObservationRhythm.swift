import Foundation

/// Pure policy shared by rendering, invitation generation and native tests.
nonisolated enum V6ObservationRhythm {
    struct Evidence: Sendable {
        let id: UUID
        let date: Date
        let stageID: String?
    }
    struct Signal: Sendable, Equatable {
        let cycleID: String
        let basis: String
        let suggestedStageID: String
        let expiresAt: Date
    }
    struct SeasonalStage: Sendable {
        let cycleID: String
        let stageID: String
        let startsAt: Date
        let expiresAt: Date
    }

    /// Message cooldown never freezes the underlying seasonal estimate.
    static func seasonalStages(for task: V6TaskDefinition, city: String?, now: Date) -> [SeasonalStage] {
        windows(for: task, city: city, latest: nil, now: now).filter {
            $0.cycleID.hasPrefix("window:") && $0.startsAt <= now && now < $0.expiresAt
        }.map { .init(cycleID: $0.cycleID, stageID: $0.stageID, startsAt: $0.startsAt, expiresAt: $0.expiresAt) }
    }

    static func windows(for task: V6TaskDefinition, city: String?, latest: Evidence?, now: Date,
                        weather: V6ObservationWeather? = nil) -> [V6ObservationWindow] {
        guard let schedule = task.schedule else { return [] }
        var result: [V6ObservationWindow] = []
        let year = calendar.component(.year, from: now)
        let horizon = calendar.date(byAdding: .day, value: 400, to: now)!
        if let city = normalizedCity(city) {
            for window in schedule.windows where window.city == city {
                for seasonYear in (year - 1)...(year + 1) {
                    let crossesYear = window.startMonthDay > window.endMonthDay
                    guard let start = date(monthDay: window.startMonthDay, year: seasonYear),
                          let lastDay = date(monthDay: window.endMonthDay, year: seasonYear + (crossesYear ? 1 : 0)),
                          let expiry = calendar.date(byAdding: .day, value: 1, to: lastDay),
                          expiry > now, start < horizon else { continue }
                    var item = V6ObservationWindow(taskID: task.id, cycleID: "window:\(window.id):\(seasonYear)",
                        stageID: window.suggestedStageID, startsAt: start, expiresAt: expiry,
                        basis: "\(city)的季节观察窗口 · 随植物来信继续观察", weatherVersion: nil)
                    if let rule = window.thermalRule, let weather, weather.city == city,
                       let adjusted = rule.interval(seasonYear: seasonYear, weather: weather, asOf: now) {
                        item.startsAt = adjusted.lowerBound
                        item.expiresAt = adjusted.upperBound
                        item.basis = "\(city) · 经验证的积温规则（\(rule.version)）"
                        item.weatherVersion = weather.fetchedAt
                    }
                    if item.expiresAt > now, item.startsAt < horizon { result.append(item) }
                }
            }
        }
        if let latest, latest.date <= now, let followUp = schedule.evidenceFollowUp {
            let startOfRecord = calendar.startOfDay(for: latest.date)
            if let stage = latest.stageID, followUp.observedStageIDs.contains(stage),
               let start = calendar.date(byAdding: .day, value: max(schedule.quietDays, followUp.afterDays), to: startOfRecord),
               let expiry = calendar.date(byAdding: .day, value: followUp.expiresAfterDays, to: startOfRecord) {
                var item = V6ObservationWindow(taskID: task.id, cycleID: "evidence:\(latest.id)", stageID: stage,
                    startsAt: start, expiresAt: expiry, basis: "对照上次现场记录 · 看看现在有没有变化", weatherVersion: nil)
                if let rule = followUp.thermalRule, let weather, weather.city == normalizedCity(city),
                   let adjusted = rule.interval(seasonYear: calendar.component(.year, from: latest.date), weather: weather,
                                                asOf: now, startOverride: latest.date),
                   let quiet = calendar.date(byAdding: .day, value: schedule.quietDays, to: startOfRecord) {
                    item.startsAt = max(quiet, adjusted.lowerBound)
                    item.expiresAt = adjusted.upperBound
                    item.basis = "从上次现场状态出发 · 经验证的天气跟进窗口（\(rule.version)）"
                    item.weatherVersion = weather.fetchedAt
                }
                if item.expiresAt > now && item.startsAt < item.expiresAt { result.append(item) }
            }
            // Beyond a short-lived stage's reliable interval, continue neutral
            // observation rather than extrapolating an old bud indefinitely.
            let interval = max(30, followUp.expiresAfterDays)
            let elapsed = calendar.dateComponents([.day], from: startOfRecord, to: calendar.startOfDay(for: now)).day ?? 0
            let cycle = max(1, elapsed / interval)
            for period in cycle...(cycle + 1) {
                if let start = calendar.date(byAdding: .day, value: period * interval, to: startOfRecord),
                   let expiry = calendar.date(byAdding: .day, value: (period + 1) * interval, to: startOfRecord), expiry > now {
                    result.append(.init(taskID: task.id, cycleID: "checkin:\(latest.id):\(period)", stageID: "",
                        startsAt: start, expiresAt: expiry, basis: "距离上次相关观察已有一段时间 · 看看它现在的样子", weatherVersion: nil))
                }
            }
        }
        return result.filter { window in
            guard let latest else { return true }
            return !(window.cycleID.hasPrefix("window:") && latest.stageID == window.stageID && latest.date >= window.startsAt)
        }.map { window in
            var window = window
            window.sourceEvidenceID = latest?.id
            let today = calendar.startOfDay(for: now)
            let afterObservation = latest.flatMap { calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: $0.date)) } ?? today
            window.startsAt = max(window.startsAt, today, afterObservation)
            return window
        }.filter { $0.startsAt < $0.expiresAt }.sorted { $0.startsAt == $1.startsAt ? $0.id < $1.id : $0.startsAt < $1.startsAt }
    }

    static func date(monthDay: Int, year: Int) -> Date? {
        let month = monthDay / 100, day = monthDay % 100
        guard let value = calendar.date(from: DateComponents(year: year, month: month, day: day)),
              calendar.component(.month, from: value) == month, calendar.component(.day, from: value) == day else { return nil }
        return value
    }
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }
    static func normalizedCity(_ value: String?) -> String? {
        guard let value else { return nil }
        switch value.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "杭州", "杭州市": return "杭州市"
        case "上海", "上海市": return "上海市"
        default: return nil
        }
    }
    static func dayKey(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    static func signals(for task: V6TaskDefinition, city: String?, latest: Evidence, now: Date,
                        weather: V6ObservationWeather? = nil) -> [Signal] {
        guard let schedule = task.schedule, latest.date <= now,
              let quietUntil = calendar.date(byAdding: .day, value: schedule.windows.isEmpty ? max(1, schedule.quietDays) : 1,
                                             to: calendar.startOfDay(for: latest.date)), quietUntil <= now else { return [] }
        return windows(for: task, city: city, latest: latest, now: now, weather: weather).filter { window in
            guard window.startsAt <= now, now < window.expiresAt else { return false }
            return !(window.cycleID.hasPrefix("window:") && latest.stageID == window.stageID && latest.date >= window.startsAt)
        }.map { .init(cycleID: $0.cycleID, basis: $0.basis, suggestedStageID: $0.stageID, expiresAt: $0.expiresAt) }
    }

}

nonisolated struct V6TwinStageAccess {
    let stageIDs: Set<String>
    let currentStageID: String?
    let basis: String
    static let unavailable = Self(stageIDs:[],currentStageID:nil,basis:"完成一次植物探索，开启它的数字分身。")
}

nonisolated struct V6TwinStateEstimate: Codable, Equatable, Sendable {
    let stageID: String
    let basis: String
    let isPrediction: Bool
    let evidenceID: UUID
}

/// The last real observation and the current estimate occupy separate slots.
nonisolated struct V6ContinuousTwinState: Codable, Equatable {
    var observed: [String: V6TwinStateEstimate]
    var predicted: [String: V6TwinStateEstimate]
    var windows: [V6ObservationWindow]
    let computedDay: String
    let city: String?
}

nonisolated struct V6ObservationWindow: Codable, Equatable, Identifiable, Sendable {
    var id: String { taskID + ":" + cycleID }
    let taskID: String
    let cycleID: String
    let stageID: String
    var startsAt: Date
    var expiresAt: Date
    var basis: String
    var weatherVersion: Date?
    var sourceEvidenceID: UUID? = nil
}

/// Only calibrated, versioned parameters may change biological dates.
/// No production thermal thresholds ship until a regional backtest passes.
nonisolated struct V6ThermalPhenologyRule: Codable, Equatable, Sendable {
    let version: String
    let calibrated: Bool
    let sourceURLs: [String]
    let startMonthDay: Int
    let baseTemperature: Double
    let lowerDegreeDays: Double
    let upperDegreeDays: Double
    var direction: String? = nil
    var maximumDaylightHours: Double? = nil

    func interval(seasonYear: Int, weather: V6ObservationWeather, asOf: Date, startOverride: Date? = nil) -> Range<Date>? {
        guard calibrated, !version.isEmpty, !sourceURLs.isEmpty,
              baseTemperature.isFinite, lowerDegreeDays.isFinite, upperDegreeDays.isFinite,
              lowerDegreeDays > 0, upperDegreeDays >= lowerDegreeDays,
              ["warming", "cooling"].contains(direction ?? "warming"),
              maximumDaylightHours.map({ $0.isFinite && (0...24).contains($0) }) ?? true,
              weather.isFresh(at: asOf),
              let start = startOverride.map({ V6ObservationRhythm.calendar.startOfDay(for: $0) }) ?? V6ObservationRhythm.date(monthDay: startMonthDay, year: seasonYear) else { return nil }
        let days = weather.days.filter { $0.date >= start }.sorted { $0.date < $1.date }
        var expected = start
        var sum = 0.0
        var lower: Date?
        for day in days {
            guard day.date == expected, let temperature = day.meanTemperature, temperature.isFinite else { return nil }
            sum += direction == "cooling" ? max(0, baseTemperature - temperature) : max(0, temperature - baseTemperature)
            let daylightPermits: Bool
            if let maximumDaylightHours {
                guard let seconds = day.daylightSeconds else { return nil }
                daylightPermits = seconds / 3600 <= maximumDaylightHours
            } else { daylightPermits = true }
            if lower == nil, sum >= lowerDegreeDays, daylightPermits { lower = day.date }
            guard let next = V6ObservationRhythm.calendar.date(byAdding: .day, value: 1, to: day.date) else { return nil }
            if sum >= upperDegreeDays, daylightPermits, let lower { return lower..<next }
            expected = next
        }
        return nil
    }
}

nonisolated struct V6ObservationReminder: Hashable, Sendable {
    let id: String
    let date: Date
    let title: String
    let body: String
}
