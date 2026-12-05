import Foundation

private struct Failure: Error { let message: String }

// Exercise the real HTTP/cache actor with a local response; no network is used.
private final class WeatherProtocol: URLProtocol, @unchecked Sendable {
    static var payload = Data()
    static var calls = 0
    static var historicalPayload: Data?
    static var fails = false
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.calls += 1
        if Self.fails {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
        } else {
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: request.url?.host == "archive-api.open-meteo.com" ? Self.historicalPayload ?? Self.payload : Self.payload)
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() { }
}

@main struct VerifyContinuousPhenology {
    @MainActor static func main() async throws {
        var checks = 0
        func check(_ condition: Bool, _ message: String) throws {
            guard condition else { throw Failure(message: message) }
            checks += 1
        }
        func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text + "T12:00:00+08:00")! }
        let catalog = V6ContentCatalog.shared
        let ginkgo = catalog.task("ginkgo-leaf-color")!
        let sunflower = catalog.task("sunflower-flowerhead")!
        let old = V6ObservationRhythm.Evidence(id: UUID(), date: date("2026-10-01"), stageID: "green")
        let windows = V6ObservationRhythm.windows(for: ginkgo, city: "杭州", latest: old, now: date("2026-11-20"))
        try check(windows.count == 2 && windows[1].cycleID.hasSuffix("2027"), "rolling forecast retains next annual cycle")
        try check(V6ObservationRhythm.date(monthDay: 230, year: 2026) == nil, "invalid authored dates rejected")
        let bud = V6ObservationRhythm.Evidence(id: UUID(), date: date("2026-05-01"), stageID: "bud")
        let longLater = V6ObservationRhythm.signals(for: sunflower, city: nil, latest: bud, now: date("2027-05-01"))
        try check(longLater.count == 1 && longLater[0].cycleID.hasPrefix("checkin:") && longLater[0].suggestedStageID.isEmpty, "long silence creates neutral recurring check-in, not imaginary flower")

        var weatherJSON: [String: Any] = ["timezone": "Asia/Shanghai", "daily_units": ["temperature_2m_mean":"°C", "temperature_2m_min":"°C", "temperature_2m_max":"°C", "precipitation_sum":"mm", "daylight_duration":"s"],
            "daily": ["time":["2026-11-20","2026-11-21"], "temperature_2m_mean":[12.0,13.0], "temperature_2m_min":[8.0,9.0], "temperature_2m_max":[16.0,17.0], "precipitation_sum":[10.0,0.0], "daylight_duration":[38000.0,37900.0], "weather_code":[95,1]]]
        let payload = try JSONSerialization.data(withJSONObject: weatherJSON)
        let now = date("2026-11-20")
        let storm = try V6ObservationWeather.decode(payload, city: "杭州市", fetchedAt: now)
        try check(!storm.permitsInvitation(at: now), "fresh thunderstorm postpones invitation")
        try check(storm.permitsInvitation(at: now.addingTimeInterval(7 * 3600)), "stale forecast cannot indefinitely block invitation")
        try check(!storm.isFresh(at: now.addingTimeInterval(-1)), "future fetched weather not usable")
        weatherJSON["daily_units"] = ["temperature_2m_mean":"°F"]
        do {
            _ = try V6ObservationWeather.decode(JSONSerialization.data(withJSONObject: weatherJSON), city: "杭州市", fetchedAt: now)
            throw Failure(message: "unit mismatch accepted")
        } catch is Failure { throw Failure(message: "unit mismatch accepted") }
        catch { checks += 1 }
        let temperatures = (1...4).map { day in
            V6ObservationWeather.Day(date: V6ObservationRhythm.date(monthDay: 1100 + day, year: 2026)!, meanTemperature: 15, minimumTemperature: 10, maximumTemperature: 20, precipitation: 0, daylightSeconds: 38000, weatherCode: 1)
        }
        let heatWeather = V6ObservationWeather(city: "杭州市", fetchedAt: date("2026-11-04"), days: temperatures, provider: "TEST ONLY")
        let heat = V6ThermalPhenologyRule(version: "TEST ONLY", calibrated: true, sourceURLs: ["https://example.org/test"], startMonthDay: 1101, baseTemperature: 5, lowerDegreeDays: 20, upperDegreeDays: 30)
        let heatWindow = heat.interval(seasonYear: 2026, weather: heatWeather, asOf: date("2026-11-04"))
        try check(heatWindow?.lowerBound == V6ObservationRhythm.date(monthDay: 1102, year: 2026), "thermal lower threshold date")
        try check(heatWindow?.upperBound == V6ObservationRhythm.date(monthDay: 1104, year: 2026), "thermal upper date exclusive")
        let cooling = V6ThermalPhenologyRule(version: "TEST ONLY", calibrated: true, sourceURLs: ["https://example.org/test"], startMonthDay: 1101, baseTemperature: 25, lowerDegreeDays: 20, upperDegreeDays: 30, direction: "cooling", maximumDaylightHours: 12)
        try check(cooling.interval(seasonYear: 2026, weather: heatWeather, asOf: heatWeather.fetchedAt) == heatWindow, "cooling-degree process consumes weather without a warming assumption")
        let shortDayRequired = V6ThermalPhenologyRule(version: "TEST ONLY", calibrated: true, sourceURLs: ["https://example.org/test"], startMonthDay: 1101, baseTemperature: 25, lowerDegreeDays: 20, upperDegreeDays: 30, direction: "cooling", maximumDaylightHours: 8)
        try check(shortDayRequired.interval(seasonYear: 2026, weather: heatWeather, asOf: heatWeather.fetchedAt) == nil, "photoperiod constraint can hold a thermal threshold")
        let gap = V6ObservationWeather(city: "杭州市", fetchedAt: heatWeather.fetchedAt, days: Array(temperatures.dropFirst()), provider: "TEST ONLY")
        try check(heat.interval(seasonYear: 2026, weather: gap, asOf: heatWeather.fetchedAt) == nil, "missing accumulation start cannot silently approximate")
        let uncalibrated = V6ThermalPhenologyRule(version: "test", calibrated: false, sourceURLs: [], startMonthDay: 1101, baseTemperature: 5, lowerDegreeDays: 20, upperDegreeDays: 30)
        try check(uncalibrated.interval(seasonYear: 2026, weather: heatWeather, asOf: heatWeather.fetchedAt) == nil, "unvalidated thermal rule cannot alter biology")

        let root = URL(fileURLWithPath: "/private/tmp/plantquest-continuous-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        func archive(stage: String = "green") -> V6PlantArchive {
            var photo = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/\(UUID()).jpg", capturedAt: old.date)
            photo.observedStageID = stage
            var value = V6PlantArchive(species: "ginkgo", nickname: "教学楼旁", isExample: false, isBoundToRealPlant: true, photos: [photo])
            value.observationCity = "杭州市"
            return value
        }
        let first = archive(), second = archive()
        var state = V6ExperienceSnapshot.formal
        state.archives = [first, second]
        V6TaskProgress.reconcile(&state, mode: .formal, catalog: catalog, now: now, weather: ["杭州市":storm])
        try check(state.highlightedLetterID == nil, "storm leaves observation queued")
        try check(state.continuousTwinStates?[first.id]?.observed["leaf"]?.stageID == "green", "historical green retained")
        try check(state.continuousTwinStates?[first.id]?.predicted["leaf"]?.stageID == "yellow", "new prediction coexists with old observation")
        let issuedCount = state.taskInstances!.count
        let tomorrow = date("2026-11-21")
        let good = V6ObservationWeather(city: "杭州市", fetchedAt: tomorrow, days: storm.days, provider: storm.provider)
        V6TaskProgress.reconcile(&state, mode: .formal, catalog: catalog, now: tomorrow, weather: ["杭州市":good])
        try check(state.highlightedLetterID != nil && state.taskInstances!.count == issuedCount, "same task highlighted on suitable day without duplication")
        var coldStart = V6ExperienceSnapshot.formal
        coldStart.archives = [first]
        V6TaskProgress.reconcile(&coldStart, mode: .formal, catalog: catalog, now: now)
        try check(coldStart.highlightedLetterID != nil, "cold start calendar can queue highlight")
        V6TaskProgress.reconcile(&coldStart, mode: .formal, catalog: catalog, now: now, weather: ["杭州市":storm])
        try check(coldStart.highlightedLetterID == nil && coldStart.taskInstances![0].highlightedAt == nil, "late weather withdraws unread highlight without losing task")
        var fresh = first
        var freshPhoto = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/fresh-leaf.jpg", capturedAt: now)
        freshPhoto.observedStageID = "green"
        fresh.photos = [freshPhoto]
        var todayState = V6ExperienceSnapshot.formal
        todayState.archives = [fresh]
        V6TaskProgress.reconcile(&todayState, mode: .formal, catalog: catalog, now: now)
        try check(todayState.continuousTwinStates?[fresh.id]?.predicted.isEmpty == true, "photo day keeps confirmed state even inside a seasonal window")
        try check(todayState.highlightedLetterID == nil, "no seasonal letter is delivered on the photo day")
        var competition = V6ExperienceSnapshot.competition(now: now)
        competition.archives = [fresh]
        let competitionURL = root.appendingPathComponent("letter-competition.json")
        try JSONEncoder().encode(competition).write(to: competitionURL)
        let competitionStore = V6ExperienceStore(saveURL: root.appendingPathComponent("unused-formal.json"),
                                                competitionSaveURL: competitionURL, now: { now })
        competitionStore.switchMode(to: .competition)
        try check(competitionStore.unreadArrivalLetterIDs.isEmpty, "competition retains the photo-day wait")
        try competitionStore.advanceCompetitionTime(by: tomorrow.timeIntervalSince(now))
        guard let newLetter = competitionStore.letters.first(where: { competitionStore.unreadArrivalLetterIDs.contains($0.id) }) else {
            throw Failure(message: "competition fast-forward must expose the delivered letter to the arrival prompt")
        }
        try check(competitionStore.current.highlightedLetterID == newLetter.id, "arrival opens the actual scheduled plant letter")
        try competitionStore.readLetter(newLetter.id)
        try check(competitionStore.unreadArrivalLetterIDs.isEmpty, "reading the competition letter clears its arrival")
        let nextDayStart = V6ObservationRhythm.calendar.date(byAdding: .day, value: 1, to: V6ObservationRhythm.calendar.startOfDay(for: now))!
        try check(todayState.continuousTwinStates?[fresh.id]?.windows.allSatisfy { $0.startsAt >= nextDayStart } == true, "next suitable date never precedes the observation day")
        V6TaskProgress.reconcile(&todayState, mode: .formal, catalog: catalog, now: tomorrow)
        try check(todayState.highlightedLetterID != nil, "the next day offers a plant letter")
        let todayURL = root.appendingPathComponent("fresh-state.json")
        try JSONEncoder().encode(todayState).write(to: todayURL)
        let freshStore = V6ExperienceStore(saveURL: todayURL, now: { tomorrow })
        try check(freshStore.twinStageAccess(archiveID: fresh.id).currentStageID == "yellow", "seasonal change becomes visible with the delivered next-day letter")
        let freshLetter = freshStore.letters.first { $0.archiveID == fresh.id && $0.definition?.observationGuide.modelStageIDs.contains("yellow") == true }!
        try freshStore.readLetter(freshLetter.id)
        try check(freshStore.twinStageAccess(archiveID: fresh.id).stageIDs.contains("yellow"), "delivered seasonal letter exposes its changed stage")
        try check(freshStore.canRecordVirtualStage("yellow", archiveID: fresh.id, letterID: freshLetter.id), "the letter allows saving its target without unlocking the changed artwork")
        try freshStore.saveTwinObservation(archiveID: fresh.id, finding: "观察到叶子变黄了", letterID: freshLetter.id,
                                           organ: freshLetter.definition!.observationGuide.organs[0], stageID: "yellow")
        try check(freshStore.twinStageAccess(archiveID: fresh.id).currentStageID == "yellow", "saving the virtual revisit updates the current twin")

        var rollbackPhoto = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/still-green.jpg", capturedAt: tomorrow)
        rollbackPhoto.observedStageID = "green"
        try freshStore.saveRevisit(rollbackPhoto, archiveID: fresh.id, note: "现场叶子仍然是绿色", change: "没有变化", intent: .free, organ: "叶片", observedStageID: "green")
        try check(freshStore.twinStageAccess(archiveID: fresh.id).currentStageID == "green", "field revisit with no change rolls the seasonal twin back")
        let rolledBack = V6ExperienceStore(saveURL: todayURL, now: { tomorrow.addingTimeInterval(86400) })
        try check(rolledBack.twinStageAccess(archiveID: fresh.id).currentStageID == "green", "field rollback survives reopening the next day without immediately reverting to the same prediction")

        let recognized = V6ConfirmedPlant(species: .init(speciesId: "ginkgo_biloba", chineseName: "银杏", scientificName: "Ginkgo biloba", traitsToCheck: []), score: 0.99, modelVersion: "fixture", evidence: [])
        var oldPhotoInitial = V6InitialPlantState.draft(result: recognized, photos: first.photos, plant: catalog.plant("ginkgo"), seasonalIDs: [])
        oldPhotoInitial.leaf.choose("green"); oldPhotoInitial.confirmedAt = now
        var oldPhotoArchive = first
        oldPhotoArchive.initialStateHistory = [oldPhotoInitial]
        var confirmedToday = V6ExperienceSnapshot.formal
        confirmedToday.archives = [oldPhotoArchive]
        V6TaskProgress.reconcile(&confirmedToday, mode: .formal, catalog: catalog, now: now)
        try check(confirmedToday.highlightedLetterID == nil && confirmedToday.continuousTwinStates?[first.id]?.predicted.isEmpty == true,
                  "confirming an older photo today also waits until tomorrow")
        var unrelated = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/bark.jpg", capturedAt: now)
        unrelated.observationOrgan = "树皮"
        state.archives[0].photos.append(unrelated)
        V6TaskProgress.reconcile(&state, mode: .formal, catalog: catalog, now: tomorrow)
        try check(state.taskInstances!.first { $0.archiveID == first.id && $0.cycleID?.hasPrefix("window:") == true }!.notBefore! <= V6ObservationRhythm.calendar.startOfDay(for: tomorrow), "unrelated bark photo does not postpone the leaf invitation beyond the next eligible day")
        let firstTask = state.taskInstances!.first { $0.archiveID == first.id && $0.cycleID?.hasPrefix("window:") == true }!
        var yellow = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/yellow.jpg", capturedAt: tomorrow)
        yellow.observationOrgan = "叶片"; yellow.observedStageID = "yellow"
        state.archives[0].photos.append(yellow)
        V6TaskProgress.reconcile(&state, mode: .formal, catalog: catalog, now: tomorrow)
        try check(state.taskInstances!.first { $0.id == firstTask.id }?.expiredAt != nil, "actual target confirmation retires outdated prompt")
        try check(state.continuousTwinStates?[first.id]?.observed["leaf"]?.stageID == "yellow" && state.continuousTwinStates?[second.id]?.observed["leaf"]?.stageID == "green", "same species archives remain independent")
        let encoded = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(V6ExperienceSnapshot.self, from: encoded)
        try check(decoded.continuousTwinStates == state.continuousTwinStates, "separate evidence and forecast survive persistence")
        V6TaskProgress.reconcile(&state, mode: .formal, catalog: catalog, now: date("2027-11-20"))
        try check(state.continuousTwinStates?[first.id]?.predicted["leaf"] != nil, "prior-year observation does not stop new year")
        var migration = V6ExperienceSnapshot.formal
        var noCity = archive(); noCity.observationCity = nil
        migration.city = "上海市"; migration.archives = [noCity]
        V6TaskProgress.reconcile(&migration, mode: .formal, catalog: catalog, now: now)
        migration.city = "杭州市"
        V6TaskProgress.reconcile(&migration, mode: .formal, catalog: catalog, now: tomorrow)
        try check(migration.archives[0].observationCity == "上海市" && migration.archives[0].observationCityInferred == true, "legacy location freezes once and is labelled inferred")

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [WeatherProtocol.self]
        let session = URLSession(configuration: configuration)
        let cache = root.appendingPathComponent("weather")
        let service = V6ObservationWeatherService(directory: cache, session: session, includesHistory: false)
        WeatherProtocol.payload = payload
        let fetched = await service.weather(city: "杭州", now: now)
        let cached = await service.weather(city: "杭州市", now: now.addingTimeInterval(60))
        try check(fetched == cached && WeatherProtocol.calls == 1, "city aliases share fresh on-disk cache")
        WeatherProtocol.fails = true
        let stale = await service.weather(city: "杭州", now: now.addingTimeInterval(7 * 3600))
        _ = await service.weather(city: "杭州", now: now.addingTimeInterval(7 * 3600 + 60))
        try check(stale == fetched && WeatherProtocol.calls == 2, "network failure retains previous data and backs off")
        let unsupported = await service.weather(city: "北京", now: now)
        try check(unsupported == nil && WeatherProtocol.calls == 2, "unsupported location never invokes default city")
        WeatherProtocol.fails = false
        let persisted = V6ObservationWeatherService(directory: cache, session: session, includesHistory: false)
        let disk = await persisted.weather(city: "杭州", now: now.addingTimeInterval(60))
        try check(disk == fetched && WeatherProtocol.calls == 2, "new service restores city cache without network")

        var reminderSnapshot = V6ExperienceSnapshot.formal
        reminderSnapshot.city = "杭州市"
        reminderSnapshot.archives = [first, second]
        let storeURL = root.appendingPathComponent("reminders.json")
        try JSONEncoder().encode(reminderSnapshot).write(to: storeURL)
        var clock = date("2026-11-10")
        let store = V6ExperienceStore(saveURL: storeURL, now: { clock })
        let reminders = store.observationReminders
        try check(reminders.count == 1 && V6ObservationRhythm.dayKey(reminders[0].date) == "2026-11-15", "future window schedules one phone reminder per day")
        try store.updateObservationSettings(archiveID: first.id, city: nil, paused: true)
        try store.updateObservationSettings(archiveID: second.id, city: nil, paused: true)
        try check(store.observationReminders.isEmpty, "pause or location removal cancels planned reminders")
        clock = date("2027-11-10")
        try store.refreshObservationInvitations()
        try check(store.current.archives.allSatisfy { $0.observationCity == nil }, "explicit city removal does not re-inherit garden city")
        let historyRequest = V6ObservationWeather.historyRequest(city: "杭州", now: now, cached: nil)!
        try check(historyRequest.host == "archive-api.open-meteo.com" && historyRequest.query!.contains("2025-01-01"), "history backfill starts in previous calendar year")
        var historyJSON = try JSONSerialization.jsonObject(with: payload) as! [String: Any]
        var historyDaily = historyJSON["daily"] as! [String: Any]
        historyDaily["time"] = ["2025-01-01", "2025-01-02"]
        historyJSON["daily"] = historyDaily
        WeatherProtocol.historicalPayload = try JSONSerialization.data(withJSONObject: historyJSON)
        let historyService = V6ObservationWeatherService(directory: root.appendingPathComponent("history-cache"), session: session)
        let combined = await historyService.weather(city: "杭州", now: now)
        try check(combined?.days.count == 4 && combined?.days.first?.dataKind == "reanalysis", "history and forecast merge with explicit source types")
        try check(combined?.days.last?.dataKind == "forecast-or-archived-model", "recent archived model weather is not labelled station observation")
        let calibration = V6PhenologyCalibration(version: "plantquest-phenology-v1", releaseVersion: "TEST ONLY", rules: [
            .init(id: "test-rule", taskID: ginkgo.id, speciesID: "ginkgo_biloba", city: "杭州市", windowID: "autumn-leaves", thermal: heat,
                  validation: .init(baselineIntervalScore: 10, modelIntervalScore: 8, heldOutYears: [2025], heldOutSites: ["TEST SITE"], sampleCount: 50, report: "test-report.json"))
        ])
        try calibration.validate()
        let calibratedTask = calibration.applying(to: ginkgo, speciesID: "ginkgo_biloba", city: "杭州")
        try check(calibratedTask.schedule?.windows.first?.thermalRule?.version == "TEST ONLY", "delivered calibration applies to exact species, topic and city")
        try check(calibration.applying(to: ginkgo, speciesID: "acer_palmatum", city: "杭州").schedule?.windows.first?.thermalRule == nil, "calibration cannot leak across species")
        try check(calibration.applying(to: ginkgo, speciesID: "ginkgo_biloba", city: "上海").schedule?.windows.first?.thermalRule == nil, "calibration cannot leak across city")
        let relativeRule = V6PhenologyCalibration.Rule(id: "test-relative", taskID: sunflower.id, speciesID: "helianthus_annuus", city: "杭州市", windowID: "evidence", thermal: heat,
            validation: .init(baselineIntervalScore: 10, modelIntervalScore: 8, heldOutYears: [2025], heldOutSites: ["TEST SITE"], sampleCount: 50, report: "test-report.json"), observedStageID: "bud")
        let relative = V6PhenologyCalibration(version: "plantquest-phenology-v1", releaseVersion: "TEST ONLY", rules: [relativeRule])
        try relative.validate()
        let relativeTask = relative.applying(to: sunflower, speciesID: "helianthus_annuus", city: "杭州", observedStageID: "bud")
        try check(relativeTask.schedule?.evidenceFollowUp?.thermalRule != nil, "weather parameters attach to evidence-driven topics without calendar windows")
        try check(relative.applying(to: sunflower, speciesID: "helianthus_annuus", city: "杭州", observedStageID: "flower").schedule?.evidenceFollowUp?.thermalRule == nil, "bud timing cannot leak into an already open flower")
        try check(heat.interval(seasonYear: 2026, weather: heatWeather, asOf: heatWeather.fetchedAt, startOverride: V6ObservationRhythm.date(monthDay: 1102, year: 2026))?.lowerBound == V6ObservationRhythm.date(monthDay: 1103, year: 2026), "relative heat starts at observation date rather than an assumed germination date")

        if let fixture = ProcessInfo.processInfo.environment["PLANTQUEST_HISTORY_FIXTURE"] {
            let live = try V6ObservationWeather.decode(Data(contentsOf: URL(fileURLWithPath: fixture)), city: "杭州市", fetchedAt: Date(), dataKind: "reanalysis")
            try check(live.days.count > 365 && live.days.first?.dataKind == "reanalysis", "live multi-year history passes production decoder")
        }
        if let fixture = ProcessInfo.processInfo.environment["PLANTQUEST_WEATHER_FIXTURE"] {
            let live = try V6ObservationWeather.decode(Data(contentsOf: URL(fileURLWithPath: fixture)), city: "杭州市", fetchedAt: Date())
            try check(live.days.count >= 7 && live.day(at: Date()) != nil, "live provider response decodes with actual production parser")
        }
        print("PASS: \(checks) continuous phenology/weather checks; native sources, stub HTTP, no simulator")
    }
}
