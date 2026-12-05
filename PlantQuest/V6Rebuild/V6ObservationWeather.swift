import Foundation

nonisolated struct V6ObservationWeather: Codable, Equatable, Sendable {
    struct Day: Codable, Equatable, Sendable {
        let date: Date
        let meanTemperature: Double?
        let minimumTemperature: Double?
        let maximumTemperature: Double?
        let precipitation: Double?
        let daylightSeconds: Double?
        let weatherCode: Int?
        var dataKind: String? = nil
    }
    let city: String
    let fetchedAt: Date
    let days: [Day]
    let provider: String

    func isFresh(at now: Date) -> Bool {
        now >= fetchedAt && now.timeIntervalSince(fetchedAt) < 6 * 3600
    }

    func day(at date: Date) -> Day? {
        days.first { V6ObservationRhythm.calendar.isDate($0.date, inSameDayAs: date) }
    }

    /// Weather affects the invitation's timing independently of biological state.
    func permitsInvitation(at now: Date) -> Bool {
        guard isFresh(at: now), let code = day(at: now)?.weatherCode else { return true }
        return ![95, 96, 99].contains(code)
    }

    static func request(city: String) -> URL? {
        let coordinates: (Double, Double)
        switch V6ObservationRhythm.normalizedCity(city) {
        case "杭州市": coordinates = (30.2741, 120.1551)
        case "上海市": coordinates = (31.2304, 121.4737)
        default: return nil
        }
        var url = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        url.queryItems = [
            .init(name: "latitude", value: String(coordinates.0)),
            .init(name: "longitude", value: String(coordinates.1)),
            .init(name: "timezone", value: "Asia/Shanghai"),
            .init(name: "temperature_unit", value: "celsius"),
            .init(name: "precipitation_unit", value: "mm"),
            .init(name: "past_days", value: "30"),
            .init(name: "forecast_days", value: "7"),
            .init(name: "daily", value: "temperature_2m_mean,temperature_2m_min,temperature_2m_max,precipitation_sum,daylight_duration,weather_code")
        ]
        return url.url
    }

    static func historyRequest(city: String, now: Date, cached: Self?) -> URL? {
        guard let forecast = request(city: city), var url = URLComponents(url: forecast, resolvingAgainstBaseURL: false) else { return nil }
        let calendar = V6ObservationRhythm.calendar
        let year = calendar.component(.year, from: now)
        guard var start = calendar.date(from: DateComponents(year: year - 1, month: 1, day: 1)),
              let end = calendar.date(byAdding: .day, value: -31, to: calendar.startOfDay(for: now)) else { return nil }
        let existing = Set((cached?.days ?? []).map(\.date))
        while start <= end, existing.contains(start) { start = calendar.date(byAdding: .day, value: 1, to: start)! }
        guard start <= end else { return nil }
        url.host = "archive-api.open-meteo.com"
        url.path = "/v1/archive"
        url.queryItems = (url.queryItems ?? []).filter { !["past_days", "forecast_days"].contains($0.name) }
        url.queryItems?.append(.init(name: "start_date", value: V6ObservationRhythm.dayKey(start)))
        url.queryItems?.append(.init(name: "end_date", value: V6ObservationRhythm.dayKey(end)))
        return url.url
    }

    static func decode(_ data: Data, city: String, fetchedAt: Date,
                       dataKind: String = "forecast-or-archived-model") throws -> Self {
        struct Response: Decodable {
            struct Daily: Decodable {
                let time: [String]
                let temperature_2m_mean: [Double?]
                let temperature_2m_min: [Double?]
                let temperature_2m_max: [Double?]
                let precipitation_sum: [Double?]
                let daylight_duration: [Double?]
                let weather_code: [Int?]
            }
            let timezone: String
            let daily_units: [String: String]
            let daily: Daily
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        let daily = response.daily
        let count = daily.time.count
        guard response.timezone == "Asia/Shanghai", count > 0,
              response.daily_units["temperature_2m_mean"] == "°C",
              response.daily_units["temperature_2m_min"] == "°C",
              response.daily_units["temperature_2m_max"] == "°C",
              response.daily_units["precipitation_sum"] == "mm",
              response.daily_units["daylight_duration"] == "s",
              [daily.temperature_2m_mean.count, daily.temperature_2m_min.count,
               daily.temperature_2m_max.count, daily.precipitation_sum.count,
               daily.daylight_duration.count, daily.weather_code.count].allSatisfy({ $0 == count }) else {
            throw URLError(.cannotParseResponse)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = V6ObservationRhythm.calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        let days = try daily.time.indices.map { i -> Day in
            guard let date = formatter.date(from: daily.time[i]), formatter.string(from: date) == daily.time[i] else {
                throw URLError(.cannotParseResponse)
            }
            let numbers = [daily.temperature_2m_mean[i], daily.temperature_2m_min[i], daily.temperature_2m_max[i],
                           daily.precipitation_sum[i], daily.daylight_duration[i]].compactMap { $0 }
            guard numbers.allSatisfy(\.isFinite),
                  daily.precipitation_sum[i].map({ $0 >= 0 }) ?? true,
                  daily.daylight_duration[i].map({ (0...86400).contains($0) }) ?? true else {
                throw URLError(.cannotParseResponse)
            }
            if let low = daily.temperature_2m_min[i], let high = daily.temperature_2m_max[i], low > high {
                throw URLError(.cannotParseResponse)
            }
            return .init(date: date, meanTemperature: daily.temperature_2m_mean[i],
                         minimumTemperature: daily.temperature_2m_min[i], maximumTemperature: daily.temperature_2m_max[i],
                         precipitation: daily.precipitation_sum[i], daylightSeconds: daily.daylight_duration[i],
                         weatherCode: daily.weather_code[i], dataKind: dataKind)
        }
        guard Set(days.map(\.date)).count == count else { throw URLError(.cannotParseResponse) }
        // Forecast API past_days is archived model weather, not station observations.
        return .init(city: city, fetchedAt: fetchedAt, days: days.sorted { $0.date < $1.date },
                     provider: "Open-Meteo · 网格天气与预报")
    }
}

/// Cache is city-level and local; forecast payloads never enter account sync.
actor V6ObservationWeatherService {
    static let shared = V6ObservationWeatherService()
    private let directory: URL
    private let session: URLSession
    private let includesHistory: Bool
    private var pending: [String: Task<V6ObservationWeather, Error>] = [:]
    private var retryAfter: [String: Date] = [:]

    init(directory: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("PlantQuestObservationWeather", isDirectory: true), session: URLSession = .shared, includesHistory: Bool = true) {
        self.directory = directory
        self.session = session
        self.includesHistory = includesHistory
    }

    func weather(city: String, now: Date = .now) async -> V6ObservationWeather? {
        guard let city = V6ObservationRhythm.normalizedCity(city), let url = V6ObservationWeather.request(city: city) else { return nil }
        let file = directory.appendingPathComponent(city == "杭州市" ? "hangzhou.json" : "shanghai.json")
        let cached = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(V6ObservationWeather.self, from: $0) }
        if let cached, cached.city == city, cached.isFresh(at: now) { return cached }
        if let retry = retryAfter[city], retry > now { return cached }
        if let task = pending[city] { return (try? await task.value) ?? cached }
        let session = session
        let historyURL = includesHistory ? V6ObservationWeather.historyRequest(city: city, now: now, cached: cached) : nil
        let task = Task<V6ObservationWeather, Error> {
            func fetch(_ url: URL, kind: String) async throws -> V6ObservationWeather {
                var request = URLRequest(url: url)
                request.timeoutInterval = 20
                let (data, response) = try await session.data(for: request)
                guard let response = response as? HTTPURLResponse, response.statusCode == 200,
                      data.count < 1_000_000 else { throw URLError(.badServerResponse) }
                return try V6ObservationWeather.decode(data, city: city, fetchedAt: now, dataKind: kind)
            }
            let forecast = try await fetch(url, kind: "forecast-or-archived-model")
            let history: V6ObservationWeather?
            if let historyURL { history = try? await fetch(historyURL, kind: "reanalysis") }
            else { history = nil }
            var days = Dictionary((cached?.days ?? []).map { ($0.date, $0) }, uniquingKeysWith: { _, new in new })
            for day in history?.days ?? [] { days[day.date] = day }
            for day in forecast.days { days[day.date] = day }
            let firstYear = V6ObservationRhythm.calendar.component(.year, from: now) - 1
            let oldest = V6ObservationRhythm.calendar.date(from: DateComponents(year: firstYear, month: 1, day: 1))!
            let newest = forecast.days.last!.date
            return .init(city: city, fetchedAt: now, days: days.values.filter { $0.date >= oldest && $0.date <= newest }.sorted { $0.date < $1.date }, provider: forecast.provider)
        }
        pending[city] = task
        defer { pending[city] = nil }
        do {
            let value = try await task.value
            // A cache write failure must not discard a valid network response.
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if let data = try? JSONEncoder().encode(value) { try? data.write(to: file, options: .atomic) }
            retryAfter[city] = nil
            return value
        } catch {
            retryAfter[city] = now.addingTimeInterval(30 * 60)
            return cached
        }
    }
}
