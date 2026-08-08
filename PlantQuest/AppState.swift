import Combine
import Foundation

struct PlantObservationSeries: Identifiable, Equatable {
    let subject: PlantSubject
    let observations: [PlantObservationRecord]

    var id: String { subject.id }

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
    @Published private(set) var plantSubjects: [PlantSubject]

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
        let normalizedPlantObservations = snapshot.plantObservations
            .map { observation in
                guard
                    !observation.identityConfirmed,
                    let plantID = observation.hypothesisPlantID,
                    storedDiscoveredPlantIDs.contains(plantID)
                else {
                    return observation
                }
                return observation.confirmingIdentity()
            }
            .sorted { $0.createdAt > $1.createdAt }
        plantObservations = normalizedPlantObservations
        plantSubjects = Self.migratedPlantSubjects(
            stored: snapshot.plantSubjects,
            observations: normalizedPlantObservations
        )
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
        upsertPlantSubject(for: observation)
        if isNewObservation,
           let previousVisit,
           previousVisit.season != observation.season {
            seasonalRevisitCount += 1
        }
        if observation.identityConfirmed, let plantID = observation.hypothesisPlantID {
            discoveredPlantIDs.insert(plantID)
            discoveredPlantCount = max(discoveredPlantCount, discoveredPlantIDs.count)
        }
        persist()
    }

    func deletePlantObservation(id: String) {
        let subjectID = plantObservationSeries.first { series in
            series.observations.contains { $0.id == id }
        }?.id
        if
            let photoPath = plantObservations.first(where: { $0.id == id })?.photoPath
        {
            try? FileManager.default.removeItem(atPath: photoPath)
        }
        plantObservations.removeAll { $0.id == id }
        if let subjectID {
            let remaining = plantObservations.filter { observation in
                observation.subjectID == subjectID || observation.seriesID == subjectID
            }
            if remaining.isEmpty {
                plantSubjects.removeAll { $0.id == subjectID }
            } else if let latest = remaining.max(by: { $0.createdAt < $1.createdAt }),
                      let index = plantSubjects.firstIndex(where: { $0.id == subjectID }) {
                plantSubjects[index].updatedAt = latest.createdAt
                plantSubjects[index].locationName = latest.locationName
            }
        }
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
            let subject = plantSubjects.first { $0.id == key }
                ?? Self.makePlantSubject(id: key, records: records)
            return PlantObservationSeries(
                subject: subject,
                observations: records.sorted { $0.createdAt < $1.createdAt }
            )
        }
        .sorted { $0.latest.createdAt > $1.latest.createdAt }
    }

    private func observationSeriesKey(
        for observation: PlantObservationRecord,
        observationsByID: [String: PlantObservationRecord]
    ) -> String {
        if let subjectID = observation.subjectID, !subjectID.isEmpty {
            return subjectID
        }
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

    private func upsertPlantSubject(for observation: PlantObservationRecord) {
        let observationsByID = Dictionary(
            uniqueKeysWithValues: plantObservations.map { ($0.id, $0) }
        )
        let subjectID = observationSeriesKey(
            for: observation,
            observationsByID: observationsByID
        )
        if let index = plantSubjects.firstIndex(where: { $0.id == subjectID }) {
            if let plantID = observation.hypothesisPlantID {
                plantSubjects[index].plantID = plantID
            }
            if !observation.locationName.isEmpty {
                plantSubjects[index].locationName = observation.locationName
            }
            if plantSubjects[index].referencePhotoPath == nil {
                plantSubjects[index].referencePhotoPath = observation.photoPath
            }
            plantSubjects[index].updatedAt = observation.createdAt
        } else {
            plantSubjects.append(
                Self.makePlantSubject(id: subjectID, records: [observation])
            )
        }
    }

    private static func migratedPlantSubjects(
        stored: [PlantSubject],
        observations: [PlantObservationRecord]
    ) -> [PlantSubject] {
        var result = Dictionary(uniqueKeysWithValues: stored.map { ($0.id, $0) })
        let observationsByID = Dictionary(uniqueKeysWithValues: observations.map { ($0.id, $0) })
        var grouped: [String: [PlantObservationRecord]] = [:]
        for observation in observations {
            let key: String
            if let subjectID = observation.subjectID, !subjectID.isEmpty {
                key = subjectID
            } else if let seriesID = observation.seriesID, !seriesID.isEmpty {
                key = seriesID
            } else if let parentID = observation.revisitOfID,
                      let parent = observationsByID[parentID] {
                key = parent.subjectID ?? parent.seriesID ?? parent.id
            } else {
                key = observation.id
            }
            grouped[key, default: []].append(observation)
        }
        for (id, records) in grouped where result[id] == nil {
            result[id] = makePlantSubject(id: id, records: records)
        }
        return result.values.sorted { $0.updatedAt > $1.updatedAt }
    }

    private static func makePlantSubject(
        id: String,
        records: [PlantObservationRecord]
    ) -> PlantSubject {
        let ordered = records.sorted { $0.createdAt < $1.createdAt }
        let first = ordered.first!
        let latest = ordered.last!
        let plantID = latest.hypothesisPlantID ?? first.hypothesisPlantID
        let plantName = SampleContent.plants.first { $0.id == plantID }?.name ?? "未命名植物"
        return PlantSubject(
            id: id,
            plantID: plantID,
            nickname: plantName,
            locationName: latest.locationName.isEmpty ? first.locationName : latest.locationName,
            referencePhotoPath: ordered.compactMap(\.photoPath).first,
            createdAt: first.createdAt,
            updatedAt: latest.createdAt
        )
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
            archiveQuestObservationIfNeeded(
                questID: questID,
                session: archivedSession
            )
        }
        activeSessions.removeValue(forKey: questID)
        persist()
    }

    private func archiveQuestObservationIfNeeded(
        questID: String,
        session: QuestSession
    ) {
        let observationID = "quest-observation-\(questID)"
        guard
            !plantObservations.contains(where: { $0.id == observationID }),
            session.plantRecognitionCompleted,
            let plantID = session.selectedHostPlantID,
            let quest = SampleContent.quest(id: questID)
        else { return }

        let matchingSubject = plantSubjects.first {
            $0.plantID == plantID && $0.locationName == quest.location
        }
        let subjectID = matchingSubject?.id ?? "quest-subject-\(questID)-\(plantID)"
        let source: PlantObservationSource = switch session.investigationMode {
        case .augmentedReality: .augmentedReality
        case .camera: .camera
        case .demo: .photoLibrary
        case nil: .notesOnly
        }
        let note = session.evidenceObservations
            .sorted { $0.key < $1.key }
            .map(\.value)
            .filter { !$0.isEmpty }
            .joined(separator: "；")
        let record = PlantObservationRecord(
            id: observationID,
            createdAt: session.completedAt ?? .now,
            source: source,
            hypothesisPlantID: plantID,
            traitObservations: session.plantTraitObservations,
            note: note,
            locationName: quest.location,
            photoPath: session.plantRecognitionPhotoPath,
            observationLens: nil,
            revisitOfID: matchingSubject.flatMap { subject in
                plantObservationSeries.first { $0.id == subject.id }?.latest.id
            },
            seriesID: subjectID,
            subjectID: subjectID,
            findings: [],
            identityConfirmed: session.plantRecognitionCompleted
        )
        plantObservations.append(record)
        plantObservations.sort { $0.createdAt > $1.createdAt }
        upsertPlantSubject(for: record)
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
                plantObservations: plantObservations,
                plantSubjects: plantSubjects
            )
        )
    }
}
