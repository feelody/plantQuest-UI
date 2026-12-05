import Foundation
import PlantQuestContracts

struct BadgeModuleState: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion = currentSchemaVersion
    var processedEventIDs: Set<DomainEventID> = []
    var students: [StudentBadgeState] = []
    var pendingBadgeUnlockedEvents: [BadgeUnlocked] = []
}

struct StudentBadgeState: Codable, Equatable, Sendable {
    let studentID: StudentID
    var progressRecords: [BadgeProgressRecord] = []
    var unlockRecords: [BadgeUnlockRecord] = []
    var updatedAt: Date
}

struct BadgeProgressRecord: Codable, Equatable, Sendable {
    let badgeID: BadgeID
    var knowledgeUnitIDs: Set<KnowledgeUnitID> = []
    var plantIDs: Set<PlantID> = []
    var gardenPlantInstanceIDs: Set<GardenPlantInstanceID> = []
    var cultivationKeys: Set<GardenCultivationKey> = []
    var highestLevel = 0
    var currentValue = 0
    var updatedAt: Date
}

struct GardenCultivationKey: Codable, Hashable, Sendable {
    let gardenPlantInstanceID: GardenPlantInstanceID
    let growthStage: Int
}

struct BadgeUnlockRecord: Codable, Equatable, Sendable {
    let badgeID: BadgeID
    let displayName: String
    let summary: String
    let artworkKey: String?
    let catalogVersion: Int
    let unlockedAt: Date
    let sourceEventID: DomainEventID
}

enum BadgeFact: Sendable {
    case knowledgeUnitUnlocked(plantID: PlantID, knowledgeUnitID: KnowledgeUnitID)
    case gardenPlantPlaced(instanceID: GardenPlantInstanceID)
    case gardenPlantCultivated(instanceID: GardenPlantInstanceID, growthStage: Int)
    case studentLevelIncreased(level: StudentLevel)
    case plantRevisited
}

struct BadgeEventContext: Sendable {
    let eventID: DomainEventID
    let studentID: StudentID
    let occurredAt: Date
    let schemaVersion: Int
    let expectedSchemaVersion: Int
    let fact: BadgeFact
}
