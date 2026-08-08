import Foundation
import SwiftData

struct ProgressSnapshot: Codable, Equatable {
    static let currentSchemaVersion = 1

    var schemaVersion = currentSchemaVersion
    var acceptedQuestIDs: Set<String> = []
    var completedQuestIDs: Set<String> = []
    var collectedEvidenceCount = 0
    var evidencePhotoPaths: [String: String] = [:]
    var discoveredPlantIDs: Set<String> = []
    var discoveredPlantCount = 0
    var seasonalRevisitCount = 0
    var completedSessions: [String: QuestSession] = [:]
    var activeSessions: [String: QuestSession] = [:]
    var preservedSessions: [String: [QuestSession]] = [:]
    var plantObservations: [PlantObservationRecord] = []
    var plantSubjects: [PlantSubject] = []

    init(
        schemaVersion: Int = currentSchemaVersion,
        acceptedQuestIDs: Set<String> = [],
        completedQuestIDs: Set<String> = [],
        collectedEvidenceCount: Int = 0,
        evidencePhotoPaths: [String: String] = [:],
        discoveredPlantIDs: Set<String> = [],
        discoveredPlantCount: Int = 0,
        seasonalRevisitCount: Int = 0,
        completedSessions: [String: QuestSession] = [:],
        activeSessions: [String: QuestSession] = [:],
        preservedSessions: [String: [QuestSession]] = [:],
        plantObservations: [PlantObservationRecord] = [],
        plantSubjects: [PlantSubject] = []
    ) {
        self.schemaVersion = schemaVersion
        self.acceptedQuestIDs = acceptedQuestIDs
        self.completedQuestIDs = completedQuestIDs
        self.collectedEvidenceCount = collectedEvidenceCount
        self.evidencePhotoPaths = evidencePhotoPaths
        self.discoveredPlantIDs = discoveredPlantIDs
        self.discoveredPlantCount = discoveredPlantCount
        self.seasonalRevisitCount = seasonalRevisitCount
        self.completedSessions = completedSessions
        self.activeSessions = activeSessions
        self.preservedSessions = preservedSessions
        self.plantObservations = plantObservations
        self.plantSubjects = plantSubjects
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case acceptedQuestIDs
        case completedQuestIDs
        case collectedEvidenceCount
        case evidencePhotoPaths
        case discoveredPlantIDs
        case discoveredPlantCount
        case seasonalRevisitCount
        case completedSessions
        case activeSessions
        case preservedSessions
        case plantObservations
        case plantSubjects
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(
            Int.self,
            forKey: .schemaVersion
        ) ?? Self.currentSchemaVersion
        acceptedQuestIDs = try container.decodeIfPresent(
            Set<String>.self,
            forKey: .acceptedQuestIDs
        ) ?? []
        completedQuestIDs = try container.decodeIfPresent(
            Set<String>.self,
            forKey: .completedQuestIDs
        ) ?? []
        collectedEvidenceCount = try container.decodeIfPresent(
            Int.self,
            forKey: .collectedEvidenceCount
        ) ?? 0
        evidencePhotoPaths = try container.decodeIfPresent(
            [String: String].self,
            forKey: .evidencePhotoPaths
        ) ?? [:]
        discoveredPlantIDs = try container.decodeIfPresent(
            Set<String>.self,
            forKey: .discoveredPlantIDs
        ) ?? []
        discoveredPlantCount = try container.decodeIfPresent(
            Int.self,
            forKey: .discoveredPlantCount
        ) ?? 0
        seasonalRevisitCount = try container.decodeIfPresent(
            Int.self,
            forKey: .seasonalRevisitCount
        ) ?? 0
        completedSessions = try container.decodeIfPresent(
            [String: QuestSession].self,
            forKey: .completedSessions
        ) ?? [:]
        activeSessions = try container.decodeIfPresent(
            [String: QuestSession].self,
            forKey: .activeSessions
        ) ?? [:]
        preservedSessions = try container.decodeIfPresent(
            [String: [QuestSession]].self,
            forKey: .preservedSessions
        ) ?? [:]
        plantObservations = try container.decodeIfPresent(
            [PlantObservationRecord].self,
            forKey: .plantObservations
        ) ?? []
        plantSubjects = try container.decodeIfPresent(
            [PlantSubject].self,
            forKey: .plantSubjects
        ) ?? []
    }
}

@MainActor
protocol ProgressPersistence: AnyObject {
    func load() throws -> ProgressSnapshot?
    func save(_ snapshot: ProgressSnapshot) throws
}

@Model
final class LocalProgressRecord {
    @Attribute(.unique) var id: String
    var schemaVersion: Int
    @Attribute(.externalStorage) var payload: Data
    var updatedAt: Date

    init(
        id: String,
        schemaVersion: Int,
        payload: Data,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.payload = payload
        self.updatedAt = updatedAt
    }
}

@MainActor
final class SwiftDataProgressPersistence: ProgressPersistence {
    private static let primaryRecordID = "primary-investigator"

    private let container: ModelContainer
    private let context: ModelContext

    init(container: ModelContainer) {
        self.container = container
        context = ModelContext(container)
        context.autosaveEnabled = false
    }

    static func live(
        migrating defaults: UserDefaults = .standard
    ) throws -> SwiftDataProgressPersistence {
        let container = try ModelContainer(for: LocalProgressRecord.self)
        return try migratingLegacy(defaults: defaults, container: container)
    }

    static func migratingLegacy(
        defaults: UserDefaults,
        container: ModelContainer
    ) throws -> SwiftDataProgressPersistence {
        let store = SwiftDataProgressPersistence(container: container)
        if try store.load() == nil {
            let legacyStore = UserDefaultsProgressPersistence(defaults: defaults)
            try store.save(try legacyStore.load() ?? ProgressSnapshot())
        }
        return store
    }

    func load() throws -> ProgressSnapshot? {
        guard let record = try primaryRecord() else { return nil }
        guard
            record.schemaVersion == ProgressSnapshot.currentSchemaVersion
        else {
            throw ProgressPersistenceError.unsupportedSchema(
                record.schemaVersion
            )
        }
        let snapshot = try JSONDecoder().decode(
            ProgressSnapshot.self,
            from: record.payload
        )
        guard snapshot.schemaVersion == ProgressSnapshot.currentSchemaVersion else {
            throw ProgressPersistenceError.unsupportedSchema(
                snapshot.schemaVersion
            )
        }
        return snapshot
    }

    func save(_ snapshot: ProgressSnapshot) throws {
        let data = try JSONEncoder().encode(snapshot)
        if let record = try primaryRecord() {
            record.schemaVersion = snapshot.schemaVersion
            record.payload = data
            record.updatedAt = .now
        } else {
            context.insert(
                LocalProgressRecord(
                    id: Self.primaryRecordID,
                    schemaVersion: snapshot.schemaVersion,
                    payload: data
                )
            )
        }
        try context.save()
    }

    private func primaryRecord() throws -> LocalProgressRecord? {
        var descriptor = FetchDescriptor<LocalProgressRecord>()
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}

@MainActor
final class ResilientProgressPersistence: ProgressPersistence {
    private let primary: any ProgressPersistence
    private let fallback: any ProgressPersistence

    init(
        primary: any ProgressPersistence,
        fallback: any ProgressPersistence
    ) {
        self.primary = primary
        self.fallback = fallback
    }

    func load() throws -> ProgressSnapshot? {
        do {
            if let snapshot = try primary.load() {
                return snapshot
            }
        } catch {
            return try fallback.load()
        }
        return try fallback.load()
    }

    func save(_ snapshot: ProgressSnapshot) throws {
        var primarySucceeded = false
        var primaryError: Error?
        do {
            try primary.save(snapshot)
            primarySucceeded = true
        } catch {
            primaryError = error
        }

        do {
            try fallback.save(snapshot)
        } catch {
            guard !primarySucceeded else { return }
            throw primaryError ?? error
        }
    }
}

@MainActor
final class UserDefaultsProgressPersistence: ProgressPersistence {
    private enum Key {
        static let acceptedQuestIDs = "acceptedQuestIDs"
        static let completedQuestIDs = "completedQuestIDs"
        static let collectedEvidenceCount = "collectedEvidenceCount"
        static let evidencePhotoPaths = "evidencePhotoPaths"
        static let discoveredPlantIDs = "discoveredPlantIDs"
        static let discoveredPlantCount = "discoveredPlantCount"
        static let seasonalRevisitCount = "seasonalRevisitCount"
        static let completedSessions = "completedQuestSessions"
        static let preservedSessions = "preservedQuestSessions"
        static let plantObservations = "plantObservationRecords"
        static let plantSubjects = "plantSubjects"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    func load() throws -> ProgressSnapshot? {
        var activeSessions: [String: QuestSession] = [:]
        for quest in SampleContent.allQuests {
            guard
                let data = defaults.data(
                    forKey: activeSessionKey(for: quest.id)
                ),
                let session = try? JSONDecoder().decode(
                    QuestSession.self,
                    from: data
                ),
                session.stage != .completed
            else { continue }
            activeSessions[quest.id] = session
        }

        let completedSessions: [String: QuestSession]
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

        let preservedSessions: [String: [QuestSession]]
        if
            let data = defaults.data(forKey: Key.preservedSessions),
            let sessions = try? JSONDecoder().decode(
                [String: [QuestSession]].self,
                from: data
            )
        {
            preservedSessions = sessions
        } else {
            preservedSessions = [:]
        }

        let plantObservations: [PlantObservationRecord]
        if
            let data = defaults.data(forKey: Key.plantObservations),
            let records = try? JSONDecoder().decode(
                [PlantObservationRecord].self,
                from: data
            )
        {
            plantObservations = records
        } else {
            plantObservations = []
        }

        let plantSubjects: [PlantSubject]
        if
            let data = defaults.data(forKey: Key.plantSubjects),
            let subjects = try? JSONDecoder().decode(
                [PlantSubject].self,
                from: data
            )
        {
            plantSubjects = subjects
        } else {
            plantSubjects = []
        }

        return ProgressSnapshot(
            acceptedQuestIDs: Set(
                defaults.stringArray(forKey: Key.acceptedQuestIDs) ?? []
            ),
            completedQuestIDs: Set(
                defaults.stringArray(forKey: Key.completedQuestIDs) ?? []
            ),
            collectedEvidenceCount: defaults.integer(
                forKey: Key.collectedEvidenceCount
            ),
            evidencePhotoPaths:
                defaults.dictionary(forKey: Key.evidencePhotoPaths)
                as? [String: String] ?? [:],
            discoveredPlantIDs: Set(
                defaults.stringArray(forKey: Key.discoveredPlantIDs) ?? []
            ),
            discoveredPlantCount: defaults.integer(
                forKey: Key.discoveredPlantCount
            ),
            seasonalRevisitCount: defaults.integer(
                forKey: Key.seasonalRevisitCount
            ),
            completedSessions: completedSessions,
            activeSessions: activeSessions,
            preservedSessions: preservedSessions,
            plantObservations: plantObservations,
            plantSubjects: plantSubjects
        )
    }

    func save(_ snapshot: ProgressSnapshot) throws {
        defaults.set(
            Array(snapshot.acceptedQuestIDs).sorted(),
            forKey: Key.acceptedQuestIDs
        )
        defaults.set(
            Array(snapshot.completedQuestIDs).sorted(),
            forKey: Key.completedQuestIDs
        )
        defaults.set(
            snapshot.collectedEvidenceCount,
            forKey: Key.collectedEvidenceCount
        )
        defaults.set(
            snapshot.evidencePhotoPaths,
            forKey: Key.evidencePhotoPaths
        )
        defaults.set(
            Array(snapshot.discoveredPlantIDs).sorted(),
            forKey: Key.discoveredPlantIDs
        )
        defaults.set(
            snapshot.discoveredPlantCount,
            forKey: Key.discoveredPlantCount
        )
        defaults.set(
            snapshot.seasonalRevisitCount,
            forKey: Key.seasonalRevisitCount
        )
        defaults.set(
            try JSONEncoder().encode(snapshot.completedSessions),
            forKey: Key.completedSessions
        )
        defaults.set(
            try JSONEncoder().encode(snapshot.preservedSessions),
            forKey: Key.preservedSessions
        )
        defaults.set(
            try JSONEncoder().encode(snapshot.plantObservations),
            forKey: Key.plantObservations
        )
        defaults.set(
            try JSONEncoder().encode(snapshot.plantSubjects),
            forKey: Key.plantSubjects
        )

        for quest in SampleContent.allQuests {
            let key = activeSessionKey(for: quest.id)
            if let session = snapshot.activeSessions[quest.id] {
                defaults.set(
                    try JSONEncoder().encode(session),
                    forKey: key
                )
            } else {
                defaults.removeObject(forKey: key)
            }
        }
    }

    private func activeSessionKey(for questID: String) -> String {
        "activeQuestSession.\(questID)"
    }
}

enum ProgressPersistenceError: Error, Equatable {
    case unsupportedSchema(Int)
}
