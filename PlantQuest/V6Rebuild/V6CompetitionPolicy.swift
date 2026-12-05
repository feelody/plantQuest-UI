import Foundation

enum V6CompetitionError: LocalizedError {
    case unavailable, invalidTime, noUpcomingEvent

    var errorDescription: String? {
        switch self {
        case .unavailable: "请先进入比赛演示。"
        case .invalidTime: "这次快进时间无效，请重新选择。"
        case .noUpcomingEvent: "暂时没有等待中的进度。可以种植、照料或收获后再试。"
        }
    }
}

struct V6CompetitionProgressEvent {
    let title: String
    let date: Date
}

enum V6CompetitionPolicy {
    static let maximumTimeOffset: TimeInterval = 100 * 366 * 86_400

    /// Predict only implemented timers. A progress node never invents a letter,
    /// a seasonal state, a photo, or a collected reward.
    static func nextEvent(in snapshot: V6ExperienceSnapshot, now: Date) -> V6CompetitionProgressEvent? {
        var events: [V6CompetitionProgressEvent] = []
        for var plant in snapshot.objects where plant.kind.isPlant {
            plant.advanceGrowth(to: now, pausesWithoutCare: true)
            let growth = plant.preciseGrowth ?? Double(plant.growth)
            if plant.careState(at: now) != .paused,
               let threshold = [15.0, 40, 80, 100].first(where: { $0 > growth }) {
                let delay = (threshold - growth) * V6ProgressionPolicy.growthDuration(for: plant.kind) / 100
                let stageDate = now.addingTimeInterval(max(1, delay + 0.01))
                let pauseDate = (plant.lastCareAt ?? plant.plantedAt ?? now)
                    .addingTimeInterval(V6ProgressionPolicy.pauseAfter + (plant.growthPausedDuration ?? 0))
                if stageDate <= pauseDate {
                    events.append(.init(title: "\(plant.kind.title)的下个成长阶段", date: stageDate))
                } else if pauseDate > now {
                    events.append(.init(title: "\(plant.kind.title)需要照料", date: pauseDate))
                }
            }
            if let date = plant.nextCareAt(at: now), date > now {
                events.append(.init(title: "\(plant.kind.title)可以再次照料", date: date))
            }
            if let material = V6HarvestCatalog.shared?.material(plant.kind.rawValue), plant.growth >= 100 {
                var state = snapshot
                V6HarvestPolicy.reconcile(&state, now: now)
                if let batch = state.objects.first(where: { $0.id == plant.id })?.harvestBatch, !batch.ready,
                   !V6HarvestPolicy.isRecovering(plant, in: state, now: now),
                   let season = V6HarvestPolicy.season(for: material, city: state.city, now: now) {
                    let date = now.addingTimeInterval(max(1, material.interval - batch.elapsed))
                    if date < season.end { events.append(.init(title: "\(material.title)可以收获", date: date)) }
                }
            }
        }
        for task in snapshot.taskInstances ?? [] where task.definition.template == .environmentAdjustment
            && task.rewardCollectedAt != nil && task.recoveredAt == nil {
            guard let plant = snapshot.objects.first(where: { $0.id == task.plantID }) else { continue }
            let facts: V6GardenEnvironmentFacts
            if let cells = snapshot.environmentCellFacts {
                let values = plant.occupiedCells.map { cells[$0] ?? .init() }
                facts = .init(wetSoil: values.contains { $0.wetSoil }, enoughLight: values.allSatisfy { $0.enoughLight })
            } else { facts = snapshot.environmentFacts?[plant.id] ?? .init() }
            guard facts.isSuitable(for: task.definition) else { continue }
            let date = (task.recoveryStartedAt ?? now).addingTimeInterval(task.definition.recoverySeconds ?? 86_400)
            if date > now { events.append(.init(title: "\(plant.kind.title)恢复完成", date: date)) }
        }
        if let journey = snapshot.merchantJourney, let visit = V6HarvestPolicy.visit(for: journey, now: now) {
            events.append(.init(title: visit.isPresent(at: now) ? "行商启程" : "行商到访",
                                date: visit.isPresent(at: now) ? visit.leavesAt : visit.nextArrivesAt))
        }
        return events.min { $0.date < $1.date }
    }
}

extension V6ExperienceSnapshot {
    static func competition(now: Date) -> Self {
        var state = Self.formal
        state.competitionSchemaVersion = 1
        state.competitionTimeOffset = 0
        state.competitionPhotosID = UUID()
        state.competitionGuideVersion = 2
        state.gardenName = "比赛演示花园"
        return state
    }
}
