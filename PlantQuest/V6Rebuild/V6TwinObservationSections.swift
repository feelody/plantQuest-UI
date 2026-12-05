import Foundation
import SwiftUI

/// Presentation of existing topics/windows; opening a topic remains a user action.
nonisolated struct V6TwinObservationSummary {
    struct Recommendation {
        let topic: V6TaskDefinition
        let window: V6ObservationWindow
    }

    let topics: [V6TaskDefinition]
    let recommendation: Recommendation?

    init(topics: [V6TaskDefinition], windows: [V6ObservationWindow], now: Date) {
        var seen = Set<String>()
        self.topics = topics.filter { seen.insert($0.observationGuide.question).inserted }
        recommendation = windows.filter { $0.expiresAt > now && $0.startsAt < $0.expiresAt }
            .sorted { $0.startsAt == $1.startsAt ? $0.id < $1.id : $0.startsAt < $1.startsAt }
            .compactMap { window in
                topics.first { $0.id == window.taskID }.map { Recommendation(topic: $0, window: window) }
            }.first
    }

    static func title(for topic: V6TaskDefinition) -> String {
        switch topic.target {
        case "leafColor": "叶色变化"
        case "newLeaf": "新叶与旧叶"
        case "fruit": "果实与种子"
        case "flower": "花芽与开花"
        case "seedhead": "花头与种子"
        default: topic.observationGuide.question
        }
    }

    static func hint(for topic: V6TaskDefinition) -> String {
        switch topic.target {
        case "leafColor": "对照上次照片，留意叶片的颜色有没有变化。"
        case "newLeaf": "看看新长的叶片，和旧叶比一比颜色与大小。"
        case "fruit": "看看枝条上的果实或种子，没有看到也可以记录。"
        case "flower": "看看花芽或花朵现在的样子，记录展开程度。"
        case "seedhead": "留意花头、绒球或种子的样子。"
        default: topic.observationGuide.captureHint
        }
    }

    static func symbol(for topic: V6TaskDefinition) -> String {
        switch topic.target {
        case "flower": "camera.macro"
        case "fruit", "seedhead": "sparkle.magnifyingglass"
        default: "leaf"
        }
    }

    static func dateText(_ date: Date, now: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_Hans_CN")
        formatter.calendar = V6ObservationRhythm.calendar
        formatter.timeZone = V6ObservationRhythm.calendar.timeZone
        formatter.dateFormat = formatter.calendar.component(.year, from: date) == formatter.calendar.component(.year, from: now) ? "M月d日" : "yyyy年M月d日"
        return formatter.string(from: date)
    }

    static func intervalText(_ window: V6ObservationWindow, now: Date) -> String {
        let start = max(window.startsAt, V6ObservationRhythm.calendar.startOfDay(for: now))
        let end = window.expiresAt.addingTimeInterval(-1)
        if V6ObservationRhythm.calendar.isDate(start, inSameDayAs: end) { return dateText(start, now: now) }
        return dateText(start, now: now) + " – " + dateText(end, now: now)
    }
}

struct V6TwinObservationSections: View {
    let archive: V6PlantArchive
    let plant: V6PlantDefinition?
    let summary: V6TwinObservationSummary
    let timeline: V6ContinuousTwinState?
    let openTopicIDs: Set<String>
    let completedTopicIDs: Set<String>
    let weather: V6ObservationWeather?
    let now: Date
    let onSelectTopic: (String) -> Void
    let onMemoryTree: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            recommendationCard
            topicsCard
            if let timeline, !timeline.observed.isEmpty { lastObservationCard(timeline) }
            if let weather { weatherCard(weather) }
            memoryCard
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var recommendationCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("下次适合观察什么", symbol: "calendar")
            if let next = summary.recommendation {
                Text(V6TwinObservationSummary.title(for: next.topic))
                    .font(.title3.bold()).fixedSize(horizontal: false, vertical: true)
                Label(V6TwinObservationSummary.intervalText(next.window, now: now), systemImage: "clock")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(V6ProfileStyle.teal)
                    .fixedSize(horizontal: false, vertical: true)
                Text(V6TwinObservationSummary.hint(for: next.topic))
                    .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                Text("这是建议时间；现场没有变化，也值得记下来。")
                    .font(.caption).foregroundStyle(V6ProfileStyle.muted)
            } else {
                Text(summary.topics.first.map(V6TwinObservationSummary.title) ?? "看看它今天的样子")
                    .font(.title3.bold())
                Text((timeline?.city ?? archive.observationCity) == nil ? "暂未确定下次观察时间。设置植物所在城市后，可获得当地的季节建议。" : "暂时没有新的推荐日期，可以先选下方主题，或自由回访看看它。")
                    .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
            }
        }.observationCard()
    }

    private var topicsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("选一个观察主题", symbol: "viewfinder")
            Text("点一个主题，开始观察或继续上次的记录。")
                .font(.caption).foregroundStyle(V6ProfileStyle.muted).padding(.top, 4).padding(.bottom, 8)
            if summary.topics.isEmpty {
                Text("暂时没有专属主题，可以用下方的自由回访记录新发现。")
                    .font(.subheadline).foregroundStyle(V6ProfileStyle.muted).padding(.vertical, 10)
            }
            ForEach(Array(summary.topics.enumerated()), id: \.element.id) { index, topic in
                if index > 0 { Divider().overlay(V6ProfileStyle.line) }
                Button { onSelectTopic(topic.id) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: V6TwinObservationSummary.symbol(for: topic))
                            .font(.system(size: 20, weight: .medium)).foregroundStyle(V6ProfileStyle.teal)
                            .frame(width: 42, height: 42).background(V6ProfileStyle.mint, in: RoundedRectangle(cornerRadius: 13))
                        VStack(alignment: .leading, spacing: 5) {
                            Text(V6TwinObservationSummary.title(for: topic)).font(.subheadline.bold())
                            Text(openTopicIDs.contains(topic.id) ? "已有观察邀请，点此继续" : completedTopicIDs.contains(topic.id) ? "查看这个主题的观察记录" : "自己选一个部位，记下你的发现")
                                .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        HStack(spacing: 4) {
                            Text(openTopicIDs.contains(topic.id) ? "继续" : completedTopicIDs.contains(topic.id) ? "查看" : "选择")
                            Image(systemName: "chevron.right")
                        }.font(.caption.bold()).foregroundStyle(V6ProfileStyle.teal)
                    }.frame(maxWidth: .infinity, minHeight: 66, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("twin-topic-" + topic.id)
            }
        }.observationCard()
    }

    private func lastObservationCard(_ timeline: V6ContinuousTwinState) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("上次观察记录", symbol: "clock.arrow.circlepath")
            ForEach(timeline.observed.keys.sorted(), id: \.self) { dimension in
                if let observation = timeline.observed[dimension],
                   let stage = plant?.twinStages?.first(where: { $0.id == observation.stageID }),
                   let photo = archive.photos.first(where: { $0.id == observation.evidenceID }) {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(dimension == "growth" ? "生长阶段" : dimension == "leaf" ? "叶片状态" : "花果状态")
                                .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                            Text(stage.label).font(.subheadline.weight(.semibold))
                        }
                        Spacer(minLength: 4)
                        Text(V6TwinObservationSummary.dateText(photo.confirmedState?.confirmedAt ?? photo.capturedAt, now: now))
                            .font(.caption).foregroundStyle(V6ProfileStyle.muted).multilineTextAlignment(.trailing)
                    }
                }
            }
        }.observationCard()
    }

    private func weatherCard(_ weather: V6ObservationWeather) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 10) {
                Text(weather.isFresh(at: now) ? "天气已更新，遇到雷雨会顺延观察提醒。" : "参考上次的天气记录，出发前再留意一下实时天气。")
                Text(weather.provider).font(.caption2)
            }.font(.caption).foregroundStyle(V6ProfileStyle.muted)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                sectionTitle("天气参考", symbol: "cloud.sun")
                if let day = weather.day(at: now), let low = day.minimumTemperature, let high = day.maximumTemperature {
                    Text("\(weather.city) · \(Int(low.rounded()))° – \(Int(high.rounded()))°")
                        .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                }
            }
        }.tint(V6ProfileStyle.teal).observationCard()
    }

    private var memoryCard: some View {
        Button(action: onMemoryTree) {
            HStack(spacing: 14) {
                Image(systemName: "book.closed").font(.title2).foregroundStyle(V6ProfileStyle.teal)
                VStack(alignment: .leading, spacing: 6) {
                    Text("它的手帐").font(.headline)
                    Text("\(archive.observationPhotos.count) 次见面 · 翻看照片与发现")
                        .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(V6ProfileStyle.teal)
            }.frame(maxWidth: .infinity, minHeight: 50, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain).observationCard()
    }

    private func sectionTitle(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol).font(.headline).foregroundStyle(V6ProfileStyle.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private extension View {
    func observationCard() -> some View {
        padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 20))
    }
}
