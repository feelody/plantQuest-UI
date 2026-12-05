import Foundation

nonisolated struct V6PhenologyCalibration: Codable, Sendable {
    struct Validation: Codable, Sendable {
        let baselineIntervalScore: Double
        let modelIntervalScore: Double
        let heldOutYears: [Int]
        let heldOutSites: [String]
        let sampleCount: Int
        let report: String
    }
    struct Rule: Codable, Sendable {
        let id: String
        let taskID: String
        let speciesID: String
        let city: String
        let windowID: String
        let thermal: V6ThermalPhenologyRule
        let validation: Validation
        var observedStageID: String? = nil
    }
    let version: String
    let releaseVersion: String
    let rules: [Rule]
    static let empty = Self(version: "plantquest-phenology-v1", releaseVersion: "not-installed", rules: [])
    static let bundled: Self = {
        guard let url = Bundle.main.url(forResource: "plant-phenology-rules", withExtension: "json"),
              let data = try? Data(contentsOf: url), let value = try? JSONDecoder().decode(Self.self, from: data),
              (try? value.validate()) != nil else { return .empty }
        return value
    }()

    func validate() throws {
        guard version == "plantquest-phenology-v1", !releaseVersion.isEmpty,
              Set(rules.map(\.id)).count == rules.count else { throw V6PlantStateError.invalidContract }
        var keys: Set<String> = []
        for rule in rules {
            let result = rule.validation
            guard !rule.id.isEmpty, !rule.taskID.isEmpty, !rule.speciesID.isEmpty,
                  V6ObservationRhythm.normalizedCity(rule.city) == rule.city,
                  keys.insert([rule.taskID, rule.speciesID, rule.city, rule.windowID, rule.observedStageID ?? ""].joined(separator: ":")).inserted,
                  rule.windowID != "evidence" || rule.observedStageID?.isEmpty == false,
                  rule.thermal.calibrated, !rule.thermal.version.isEmpty,
                  !rule.thermal.sourceURLs.isEmpty,
                  rule.thermal.sourceURLs.allSatisfy({ URL(string: $0)?.scheme == "https" }),
                  V6ObservationRhythm.date(monthDay: rule.thermal.startMonthDay, year: 2024) != nil,
                  rule.thermal.baseTemperature.isFinite,
                  rule.thermal.lowerDegreeDays.isFinite, rule.thermal.upperDegreeDays.isFinite,
                  rule.thermal.lowerDegreeDays > 0, rule.thermal.upperDegreeDays >= rule.thermal.lowerDegreeDays,
                  ["warming", "cooling"].contains(rule.thermal.direction ?? "warming"),
                  rule.thermal.maximumDaylightHours.map({ $0.isFinite && (0...24).contains($0) }) ?? true,
                  result.baselineIntervalScore.isFinite, result.modelIntervalScore.isFinite,
                  result.baselineIntervalScore > 0, result.modelIntervalScore >= 0,
                  result.modelIntervalScore <= result.baselineIntervalScore * 0.9,
                  !result.heldOutYears.isEmpty, !result.heldOutSites.isEmpty,
                  result.sampleCount >= 50, !result.report.isEmpty else { throw V6PlantStateError.invalidContract }
        }
    }

    func applying(to task: V6TaskDefinition, speciesID: String?, city: String?, observedStageID: String? = nil) -> V6TaskDefinition {
        guard let speciesID, let city = V6ObservationRhythm.normalizedCity(city),
              let schedule = task.schedule, (try? validate()) != nil else { return task }
        var result = task
        let windows = schedule.windows.map { window in
            var window = window
            if let rule = rules.first(where: {
                $0.taskID == task.id && $0.speciesID == speciesID && $0.city == city && $0.windowID == window.id
            }), window.city == city { window.thermalRule = rule.thermal }
            return window
        }
        var followUp = schedule.evidenceFollowUp
        if let rule = rules.first(where: {
            $0.taskID == task.id && $0.speciesID == speciesID && $0.city == city && $0.windowID == "evidence" && $0.observedStageID == observedStageID
        }) { followUp?.thermalRule = rule.thermal }
        result.schedule = .init(windows: windows, evidenceFollowUp: followUp, quietDays: schedule.quietDays)
        return result
    }
}
