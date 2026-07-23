import Combine
import Foundation

final class AppState: ObservableObject {
    private enum Key {
        static let acceptedQuestIDs = "acceptedQuestIDs"
        static let completedQuestIDs = "completedQuestIDs"
        static let collectedEvidenceCount = "collectedEvidenceCount"
        static let evidencePhotoPaths = "evidencePhotoPaths"
        static let discoveredPlantIDs = "discoveredPlantIDs"
        static let discoveredPlantCount = "discoveredPlantCount"
        static let seasonalRevisitCount = "seasonalRevisitCount"
        static let completedSessions = "completedQuestSessions"
    }

    private let defaults: UserDefaults

    @Published private(set) var acceptedQuestIDs: Set<String>
    @Published private(set) var completedQuestIDs: Set<String>
    @Published private(set) var collectedEvidenceCount: Int
    @Published private(set) var evidencePhotoPaths: [String: String]
    @Published private(set) var discoveredPlantIDs: Set<String>
    @Published private(set) var discoveredPlantCount: Int
    @Published private(set) var seasonalRevisitCount: Int
    @Published private(set) var completedSessions: [String: QuestSession]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let storedCompletedQuestIDs = Set(
            defaults.stringArray(forKey: Key.completedQuestIDs) ?? []
        )
        var storedAcceptedQuestIDs = Set(
            defaults.stringArray(forKey: Key.acceptedQuestIDs) ?? []
        )
        storedAcceptedQuestIDs.formUnion(storedCompletedQuestIDs)
        acceptedQuestIDs = storedAcceptedQuestIDs
        completedQuestIDs = storedCompletedQuestIDs
        collectedEvidenceCount = defaults.integer(forKey: Key.collectedEvidenceCount)
        evidencePhotoPaths = defaults.dictionary(forKey: Key.evidencePhotoPaths) as? [String: String] ?? [:]
        let migratedPlantIDs = Set(
            storedCompletedQuestIDs.flatMap { questID in
                SampleContent.quest(id: questID)?.plantIDs ?? []
            }
        )
        var storedDiscoveredPlantIDs = Set(
            defaults.stringArray(forKey: Key.discoveredPlantIDs) ?? []
        )
        storedDiscoveredPlantIDs.formUnion(migratedPlantIDs)
        discoveredPlantIDs = storedDiscoveredPlantIDs
        discoveredPlantCount = max(
            defaults.integer(forKey: Key.discoveredPlantCount),
            storedDiscoveredPlantIDs.count
        )
        seasonalRevisitCount = defaults.integer(forKey: Key.seasonalRevisitCount)
        if
            let data = defaults.data(forKey: Key.completedSessions),
            let sessions = try? JSONDecoder().decode(
                [String: QuestSession].self,
                from: data
            )
        {
            completedSessions = sessions
        } else {
            completedSessions = [:]
        }
    }

    var completedQuestCount: Int {
        completedQuestIDs.count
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

    func completedSession(for questID: String) -> QuestSession? {
        completedSessions[questID]
    }

    func activeSession(for questID: String) -> QuestSession? {
        guard
            let data = defaults.data(forKey: activeSessionKey(for: questID)),
            let session = try? JSONDecoder().decode(QuestSession.self, from: data),
            session.stage != .completed
        else {
            return nil
        }
        return session
    }

    func saveActiveSession(_ session: QuestSession) {
        guard session.stage != .completed else {
            clearActiveSession(for: session.questID)
            return
        }
        guard let data = try? JSONEncoder().encode(session) else { return }
        defaults.set(data, forKey: activeSessionKey(for: session.questID))
    }

    func clearActiveSession(for questID: String) {
        defaults.removeObject(forKey: activeSessionKey(for: questID))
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
        if isNewCompletion {
            collectedEvidenceCount += evidenceCount
            if let quest = SampleContent.quest(id: questID) {
                discoveredPlantIDs.formUnion(quest.plantIDs)
                discoveredPlantCount = max(discoveredPlantCount, discoveredPlantIDs.count)
                if quest.template == .seasonalRevisit {
                    seasonalRevisitCount += 1
                }
            }
        }
        evidencePhotoPaths.merge(photoPaths) { _, new in new }
        if let session {
            completedSessions[questID] = session
        }
        persist()
    }

    private func persist() {
        defaults.set(Array(acceptedQuestIDs).sorted(), forKey: Key.acceptedQuestIDs)
        defaults.set(Array(completedQuestIDs).sorted(), forKey: Key.completedQuestIDs)
        defaults.set(collectedEvidenceCount, forKey: Key.collectedEvidenceCount)
        defaults.set(evidencePhotoPaths, forKey: Key.evidencePhotoPaths)
        defaults.set(Array(discoveredPlantIDs).sorted(), forKey: Key.discoveredPlantIDs)
        defaults.set(discoveredPlantCount, forKey: Key.discoveredPlantCount)
        defaults.set(seasonalRevisitCount, forKey: Key.seasonalRevisitCount)
        if let data = try? JSONEncoder().encode(completedSessions) {
            defaults.set(data, forKey: Key.completedSessions)
        }
    }

    private func activeSessionKey(for questID: String) -> String {
        "activeQuestSession.\(questID)"
    }
}
