import Combine
import Foundation

struct PlantObservationSeries: Identifiable, Equatable {
    let id: String
    let observations: [PlantObservationRecord]

    var latest: PlantObservationRecord {
        observations.max { $0.createdAt < $1.createdAt } ?? observations[0]
    }
}

@MainActor
final class AppState: ObservableObject {
    private let persistence: any ProgressPersistence
    @Published private var activeSessions: [String: QuestSession]
    @Published private var preservedSessions: [String: [QuestSession]]

    @Published private(set) var acceptedQuestIDs: Set<String>
    @Published private(set) var completedQuestIDs: Set<String>
    @Published private(set) var collectedEvidenceCount: Int
    @Published private(set) var evidencePhotoPaths: [String: String]
    @Published private(set) var discoveredPlantIDs: Set<String>
    @Published private(set) var discoveredPlantCount: Int
    @Published private(set) var seasonalRevisitCount: Int
    @Published private(set) var completedSessions: [String: QuestSession]
    @Published private(set) var plantObservations: [PlantObservationRecord]

    convenience init(defaults: UserDefaults = .standard) {
        self.init(
            persistence: UserDefaultsProgressPersistence(defaults: defaults)
        )
    }

    init(persistence: any ProgressPersistence) {
        self.persistence = persistence
        let snapshot = (try? persistence.load()) ?? ProgressSnapshot()
        let storedCompletedQuestIDs = snapshot.completedQuestIDs
        var storedAcceptedQuestIDs = snapshot.acceptedQuestIDs
        storedAcceptedQuestIDs.formUnion(storedCompletedQuestIDs)
        acceptedQuestIDs = storedAcceptedQuestIDs
        completedQuestIDs = storedCompletedQuestIDs
        collectedEvidenceCount = snapshot.collectedEvidenceCount
        evidencePhotoPaths = snapshot.evidencePhotoPaths
        let migratedPlantIDs = Set(
            storedCompletedQuestIDs.flatMap { questID in
                SampleContent.quest(id: questID)?.plantIDs ?? []
            }
        )
        var storedDiscoveredPlantIDs = snapshot.discoveredPlantIDs
        storedDiscoveredPlantIDs.formUnion(migratedPlantIDs)
        discoveredPlantIDs = storedDiscoveredPlantIDs
        discoveredPlantCount = max(
            snapshot.discoveredPlantCount,
            storedDiscoveredPlantIDs.count
        )
        seasonalRevisitCount = snapshot.seasonalRevisitCount
        completedSessions = snapshot.completedSessions
        plantObservations = snapshot.plantObservations.sorted {
            $0.createdAt > $1.createdAt
        }
        activeSessions = snapshot.activeSessions.filter {
            $0.value.stage != .completed
                && !storedCompletedQuestIDs.contains($0.key)
        }
        preservedSessions = snapshot.preservedSessions.mapValues {
            $0.filter { $0.stage != .completed }
        }
        persist()
    }

    static func live(defaults: UserDefaults = .standard) -> AppState {
        if
            let primary = try? SwiftDataProgressPersistence.live(
                migrating: defaults
            )
        {
            return AppState(
                persistence: ResilientProgressPersistence(
                    primary: primary,
                    fallback: UserDefaultsProgressPersistence(
                        defaults: defaults
                    )
                )
            )
        }
        return AppState(defaults: defaults)
    }

    var completedQuestCount: Int {
        completedQuestIDs.count
    }

    var plantObservationSeries: [PlantObservationSeries] {
        makeObservationSeries(from: plantObservations)
    }

    func hasCompleted(_ questID: String) -> Bool {
        completedQuestIDs.contains(questID)
    }

    func hasAccepted(_ questID: String) -> Bool {
        acceptedQuestIDs.contains(questID)
    }

    func hasDiscoveredPlant(_ plantID: String) -> Bool {
        discoveredPlantIDs.contains(plantID)
    }

    func savePlantObservation(_ observation: PlantObservationRecord) {
        let isNewObservation = !plantObservations.contains { $0.id == observation.id }
        let previousVisit = observation.revisitOfID.flatMap { parentID in
            plantObservations.first { $0.id == parentID }
        }
        plantObservations.removeAll { $0.id == observation.id }
        plantObservations.append(observation)
        plantObservations.sort { $0.createdAt > $1.createdAt }
        if isNewObservation,
           let previousVisit,
           previousVisit.season != observation.season {
            seasonalRevisitCount += 1
        }
        if let plantID = observation.hypothesisPlantID {
            discoveredPlantIDs.insert(plantID)
            discoveredPlantCount = max(discoveredPlantCount, discoveredPlantIDs.count)
        }
        persist()
    }

    func deletePlantObservation(id: String) {
        if
            let photoPath = plantObservations.first(where: { $0.id == id })?.photoPath
        {
            try? FileManager.default.removeItem(atPath: photoPath)
        }
        plantObservations.removeAll { $0.id == id }
        persist()
    }

    func observationTimeline(containing observation: PlantObservationRecord) -> [PlantObservationRecord] {
        plantObservationSeries
            .first { series in
                series.observations.contains { $0.id == observation.id }
            }?
            .observations
            .sorted { $0.createdAt < $1.createdAt }
            ?? [observation]
    }

    func completedSession(for questID: String) -> QuestSession? {
        completedSessions[questID]
    }

    private func makeObservationSeries(
        from observations: [PlantObservationRecord]
    ) -> [PlantObservationSeries] {
        let observationsByID = Dictionary(uniqueKeysWithValues: observations.map { ($0.id, $0) })
        var grouped: [String: [PlantObservationRecord]] = [:]

        for observation in observations {
            let key = observationSeriesKey(
                for: observation,
                observationsByID: observationsByID
            )
            grouped[key, default: []].append(observation)
        }

        return grouped.map { key, records in
            PlantObservationSeries(
                id: key,
                observations: records.sorted { $0.createdAt < $1.createdAt }
            )
        }
        .sorted { $0.latest.createdAt > $1.latest.createdAt }
    }

    private func observationSeriesKey(
        for observation: PlantObservationRecord,
        observationsByID: [String: PlantObservationRecord]
    ) -> String {
        if let seriesID = observation.seriesID, !seriesID.isEmpty {
            return seriesID
        }

        var current = observation
        var visited = Set([observation.id])
        while let parentID = current.revisitOfID {
            guard !visited.contains(parentID) else { return observation.id }
            visited.insert(parentID)
            guard let parent = observationsByID[parentID] else { return parentID }
            if let seriesID = parent.seriesID, !seriesID.isEmpty {
                return seriesID
            }
            current = parent
        }
        return current.id
    }

    func activeSession(for questID: String) -> QuestSession? {
        activeSessions[questID]
    }

    func preservedSessions(for questID: String) -> [QuestSession] {
        preservedSessions[questID, default: []]
            .sorted {
                ($0.startedAt ?? .distantPast) > ($1.startedAt ?? .distantPast)
            }
    }

    func preserveActiveSession(for questID: String) {
        guard let activeSession = activeSessions[questID] else { return }
        var sessions = preservedSessions[questID, default: []]
        if !sessions.contains(activeSession) {
            sessions.append(activeSession)
            preservedSessions[questID] = sessions
            persist()
        }
    }

    func saveActiveSession(_ session: QuestSession) {
        guard session.stage != .completed else {
            clearActiveSession(for: session.questID)
            return
        }
        activeSessions[session.questID] = session
        persist()
    }

    func clearActiveSession(for questID: String) {
        activeSessions.removeValue(forKey: questID)
        persist()
    }

    func deletePreservedSession(
        _ session: QuestSession,
        for questID: String
    ) {
        guard var sessions = preservedSessions[questID] else { return }
        sessions.removeAll { $0 == session }
        if sessions.isEmpty {
            preservedSessions.removeValue(forKey: questID)
        } else {
            preservedSessions[questID] = sessions
        }
        persist()
    }

    func accept(_ questID: String) {
        guard acceptedQuestIDs.insert(questID).inserted else { return }
        persist()
    }

    func recordCompletion(
        of questID: String,
        evidenceCount: Int,
        photoPaths: [String: String] = [:],
        session: QuestSession? = nil
    ) {
        acceptedQuestIDs.insert(questID)
        let isNewCompletion = completedQuestIDs.insert(questID).inserted
        var experienceAward = 0
        if isNewCompletion {
            collectedEvidenceCount += evidenceCount
            experienceAward += evidenceCount * 20 + 120
            if let quest = SampleContent.quest(id: questID) {
                let newlyDiscoveredPlantCount = Set(quest.plantIDs)
                    .subtracting(discoveredPlantIDs)
                    .count
                discoveredPlantIDs.formUnion(quest.plantIDs)
                discoveredPlantCount = max(discoveredPlantCount, discoveredPlantIDs.count)
                experienceAward += newlyDiscoveredPlantCount * 30
                if quest.template == .seasonalRevisit {
                    seasonalRevisitCount += 1
                    experienceAward += 60
                }
            }
        }
        evidencePhotoPaths.merge(photoPaths) { _, new in new }
        if var archivedSession = session {
            if archivedSession.awardedExperience == nil {
                archivedSession.awardedExperience = isNewCompletion
                    ? experienceAward
                    : completedSessions[questID]?.awardedExperience
            }
            completedSessions[questID] = archivedSession
        }
        activeSessions.removeValue(forKey: questID)
        persist()
    }

    private func persist() {
        try? persistence.save(
            ProgressSnapshot(
                acceptedQuestIDs: acceptedQuestIDs,
                completedQuestIDs: completedQuestIDs,
                collectedEvidenceCount: collectedEvidenceCount,
                evidencePhotoPaths: evidencePhotoPaths,
                discoveredPlantIDs: discoveredPlantIDs,
                discoveredPlantCount: discoveredPlantCount,
                seasonalRevisitCount: seasonalRevisitCount,
                completedSessions: completedSessions,
                activeSessions: activeSessions,
                preservedSessions: preservedSessions,
                plantObservations: plantObservations
            )
        )
    }
}
