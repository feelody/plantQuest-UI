import AppKit
import SwiftUI

@main struct TwinObservationChecks {
    @MainActor static func main() throws {
        var count = 0
        func check(_ value: Bool, _ message: String) {
            precondition(value, message); count += 1
        }
        func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text + "T12:00:00+08:00")! }
        let now = date("2026-11-06")
        let catalog = V6ContentCatalog.shared
        let maple = catalog.task("maple-leaf-color")!
        let root = URL(fileURLWithPath: "/private/tmp/plantquest-twin-observation-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        var archive = V6PlantArchive(species: "maple", nickname: "鸡爪槭", isExample: false, isBoundToRealPlant: true,
            photos: [.init(origin: .camera, imagePath: "Photos/maple.jpg", capturedAt: now)])
        archive.photos[0].observedStageID = "green"; archive.observationCity = "上海市"
        var state = V6ExperienceSnapshot.formal; state.archives = [archive]
        let save = root.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: save)
        let store = V6ExperienceStore(saveURL: save, now: { now })
        let letter = try store.requestObservation(archiveID: archive.id, definitionID: maple.id)
        let points = store.current.points
        let timeline = store.current.continuousTwinStates?[archive.id]
        let summary = V6TwinObservationSummary(topics: store.observationTopics(for: archive.id), windows: timeline?.windows ?? [], now: now)
        check(summary.topics.map(\.id) == [maple.id], "a plant's only topic remains visible when it already has a letter")
        check(try store.requestObservation(archiveID: archive.id, definitionID: summary.topics[0].id) == letter, "tapping the visible current topic opens its existing invitation")
        check(store.current.points == points, "opening a topic never grants rewards")
        check(summary.recommendation?.topic.id == maple.id, "next suggested dates identify the actual matching observation topic")
        check(summary.recommendation?.window.startsAt ?? .distantPast > now, "same-day record suggests a later observation date")
        if let next = summary.recommendation {
            let label = V6TwinObservationSummary.intervalText(next.window, now: now)
            check(label.contains("月") && !label.contains("Nov"), "suggested dates use Chinese even with an English system locale")
            check(label.hasPrefix("11月7日"), "next observation starts after the current record")
        }
        let ginkgo = catalog.tasks.filter { $0.template == .observation && $0.speciesIDs.contains("ginkgo") }
        check(V6TwinObservationSummary(topics: ginkgo, windows: [], now: now).topics.count == 2, "all distinct topics remain selectable")
        check(V6TwinObservationSummary(topics: [maple, maple], windows: [], now: now).topics.count == 1, "duplicate questions are not repeated")
        let expired = V6ObservationWindow(taskID: maple.id, cycleID: "expired", stageID: "autumn", startsAt: date("2026-11-01"), expiresAt: date("2026-11-05"), basis: "fixture")
        check(V6TwinObservationSummary(topics: [maple], windows: [expired], now: now).recommendation == nil, "expired recommendation never appears")
        var foreign = expired; foreign.expiresAt = date("2026-12-15")
        check(V6TwinObservationSummary(topics: [], windows: [foreign], now: now).recommendation == nil, "dates never display without a supported observation topic")
        let unknown = V6TwinObservationSummary(topics: [], windows: [], now: now)
        check(unknown.topics.isEmpty && unknown.recommendation == nil, "missing topics have an explicit empty state rather than a bare title")
        let single = V6ObservationWindow(taskID: maple.id, cycleID: "single", stageID: "autumn", startsAt: date("2026-11-07"), expiresAt: V6ObservationRhythm.calendar.startOfDay(for: date("2026-11-08")), basis: "fixture")
        check(V6TwinObservationSummary.intervalText(single, now: now) == "11月7日", "single-day recommendations do not repeat the same date")
        let crossYear = V6ObservationWindow(taskID: maple.id, cycleID: "cross", stageID: "autumn", startsAt: date("2026-12-30"), expiresAt: date("2027-01-03"), basis: "fixture")
        check(V6TwinObservationSummary.intervalText(crossYear, now: now).contains("2027年"), "next-year recommendation includes the year")

        let weather = V6ObservationWeather(city: "上海市", fetchedAt: now,
            days: [.init(date: now, meanTemperature: 16, minimumTemperature: 14, maximumTemperature: 19, precipitation: 0, daylightSeconds: nil, weatherCode: 1)], provider: "Open-Meteo")
        func sections(_ content: V6TwinObservationSummary) -> some View {
            V6TwinObservationSections(archive: archive, plant: catalog.plant("maple"), summary: content,
                timeline: timeline, openTopicIDs: [maple.id], completedTopicIDs: [], weather: weather, now: now,
                onSelectTopic: { _ in }, onMemoryTree: {})
                .foregroundStyle(V6ProfileStyle.ink).environment(\.locale, Locale(identifier: "zh_Hans_CN"))
        }
        for (width, large) in [(393.0, false), (320.0, true)] {
            let content = sections(summary).dynamicTypeSize(large ? .accessibility3 : .large)
                .frame(width: width - 48).padding(24).background(V6ProfileStyle.mint)
                .fixedSize(horizontal: false, vertical: true)
            let renderer = ImageRenderer(content: content)
            guard let image = renderer.cgImage else { preconditionFailure("Native section render failed") }
            check(image.width == Int(width) && image.height > 300, "native sections render at the exact available width including large text")
            let bitmap = NSBitmapImageRep(cgImage: image)
            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "/private/tmp/plantquest-twin-observation-\(Int(width)).png"))
        }
        check(ImageRenderer(content: sections(unknown).frame(width: 320).fixedSize(horizontal: false, vertical: true)).cgImage != nil, "empty-topic sections still render a complete layout")
        print("PASS: \(count) topic routing, recommendation, localized dates and native layout checks; no simulator")
    }
}
