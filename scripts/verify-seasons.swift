import Foundation

struct VerificationFailure: Error { let message: String }

@main struct SeasonChecks {
    @MainActor static func main() throws {
        var checks = 0
        func check(_ condition: Bool, _ message: String) throws {
            guard condition else { throw VerificationFailure(message: message) }
            checks += 1
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
        }

        // Independent fixtures from HKO's published calendar tables. In particular,
        // 2025 Li Chun and 2027 Li Xia / Li Qiu differ from 2026's dates.
        let fixtures = [(2024, [4, 5, 7, 7]), (2025, [3, 5, 7, 7]),
                        (2026, [4, 5, 7, 7]), (2027, [4, 6, 8, 7])]
        let months = [2, 5, 8, 11]
        let seasons = V6GardenSeason.allCases
        for (year, days) in fixtures {
            for index in seasons.indices {
                let boundary = date(year, months[index], days[index])
                let before = seasons[(index + 3) % seasons.count]
                try check(V6GardenSeason.at(boundary.addingTimeInterval(-1)) == before,
                          "\(year) \(seasons[index]) before boundary")
                try check(V6GardenSeason.at(boundary) == seasons[index],
                          "\(year) \(seasons[index]) starts at Beijing midnight")
                try check(V6GardenSeason.at(boundary.addingTimeInterval(86399)) == seasons[index],
                          "\(year) \(seasons[index]) entire first day")
            }
        }
        for (month, day, expected) in [(1, 1, V6GardenSeason.winter), (2, 29, .spring),
                                     (3, 20, .spring), (6, 21, .summer),
                                     (9, 23, .autumn), (12, 21, .winter), (12, 31, .winter)] {
            try check(V6GardenSeason.at(date(2024, month, day)) == expected,
                      "leap year / equinox / solstice / year rollover")
        }
        let iso = ISO8601DateFormatter()
        try check(V6GardenSeason.at(iso.date(from: "2026-02-03T15:59:59Z")!) == .winter,
                  "UTC date before Beijing's Li Chun day")
        try check(V6GardenSeason.at(iso.date(from: "2026-02-03T16:00:00Z")!) == .spring,
                  "Beijing changes season while UTC is still February 3")
        try check(V6GardenSeason.at(date(1901, 1, 1)) == .winter
                  && V6GardenSeason.at(date(2100, 12, 31)) == .winter, "supported table endpoints")
        try check(V6GardenSeason.at(date(1900, 12, 31)) == nil
                  && V6GardenSeason.at(date(2101, 1, 1)) == nil, "no fabricated season outside table range")
        try check(V6GardenSeason.at(Date(timeIntervalSinceReferenceDate: .nan)) == nil
                  && V6GardenSeason.at(Date(timeIntervalSinceReferenceDate: .infinity)) == nil,
                  "invalid dates are rejected before Calendar conversion")

        let root = URL(fileURLWithPath: "/private/tmp/plantquest-season-check-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "PlantQuestSeasons.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var wallTime = date(2026, 11, 6, hour: 12)
        func makeStore() -> V6ExperienceStore {
            V6ExperienceStore(defaults: defaults, saveURL: root.appendingPathComponent("formal.json"),
                              competitionSaveURL: root.appendingPathComponent("Competition/state.json"),
                              now: { wallTime })
        }
        let store = makeStore()
        store.switchMode(to: .competition)
        try check(V6GardenSeason.at(store.gardenNow) == .autumn, "competition begins in real season")
        try store.advanceCompetitionTime(by: 2 * 86400)
        try check(V6GardenSeason.at(store.gardenNow) == .winter, "competition skip crosses Li Dong")
        let reopened = makeStore()
        reopened.switchMode(to: .competition)
        try check(V6GardenSeason.at(reopened.gardenNow) == .winter, "competition season survives relaunch")
        for mode in [V6ExperienceMode.formal, .demo, .demoTwo] {
            store.switchMode(to: mode)
            try check(V6GardenSeason.at(store.gardenNow) == .autumn, "\(mode) season isolated from competition")
        }
        store.switchMode(to: .competition)
        try store.resetCompetitionProgress()
        try check(V6GardenSeason.at(store.gardenNow) == .autumn, "reset restores real seasonal date")
        store.switchMode(to: .formal)
        wallTime = date(2026, 11, 7)
        try check(V6GardenSeason.at(store.gardenNow) == .winter, "wall clock updates without garden mutation")
        try check(V6GardenSeason.at(store.gardenDate(at: wallTime)) == .winter,
                  "TimelineView date uses the same garden clock policy")
        print("Season checks passed: \(checks) (offline dates, Beijing boundaries, competition clock)")
    }
}
