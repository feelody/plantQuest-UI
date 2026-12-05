import Foundation

public protocol DomainEvent: Codable, Sendable {
    static var eventName: String { get }
    static var currentSchemaVersion: Int { get }

    var eventID: DomainEventID { get }
    var occurredAt: Date { get }
    var schemaVersion: Int { get }
    var causationEventID: DomainEventID? { get }
}

public protocol DomainEventPublishing: Sendable {
    func publish<Event: DomainEvent>(_ event: Event) async throws
}

public enum DomainEventHandlingOutcome: String, Codable, Hashable, Sendable {
    case applied
    case duplicateIgnored
}

public struct KnowledgeUnitUnlocked: DomainEvent, Hashable {
    public static let eventName = "knowledge.unit.unlocked"
    public static let currentSchemaVersion = 1

    public let eventID: DomainEventID
    public let studentID: StudentID
    public let plantID: PlantID
    public let knowledgeUnitID: KnowledgeUnitID
    public let occurredAt: Date
    public let schemaVersion: Int
    public let causationEventID: DomainEventID?

    public init(
        eventID: DomainEventID = DomainEventID(),
        studentID: StudentID,
        plantID: PlantID,
        knowledgeUnitID: KnowledgeUnitID,
        occurredAt: Date,
        schemaVersion: Int = KnowledgeUnitUnlocked.currentSchemaVersion,
        causationEventID: DomainEventID? = nil
    ) {
        self.eventID = eventID
        self.studentID = studentID
        self.plantID = plantID
        self.knowledgeUnitID = knowledgeUnitID
        self.occurredAt = occurredAt
        self.schemaVersion = schemaVersion
        self.causationEventID = causationEventID
    }
}

public struct GardenPlantPlaced: DomainEvent, Hashable {
    public static let eventName = "garden.plant.placed"
    public static let currentSchemaVersion = 1

    public let eventID: DomainEventID
    public let studentID: StudentID
    public let plantID: PlantID
    public let gardenPlantInstanceID: GardenPlantInstanceID
    public let plotID: GardenPlotID
    public let pointTransactionID: PointTransactionID?
    public let occurredAt: Date
    public let schemaVersion: Int
    public let causationEventID: DomainEventID?

    public init(
        eventID: DomainEventID = DomainEventID(),
        studentID: StudentID,
        plantID: PlantID,
        gardenPlantInstanceID: GardenPlantInstanceID,
        plotID: GardenPlotID,
        pointTransactionID: PointTransactionID?,
        occurredAt: Date,
        schemaVersion: Int = GardenPlantPlaced.currentSchemaVersion,
        causationEventID: DomainEventID? = nil
    ) {
        self.eventID = eventID
        self.studentID = studentID
        self.plantID = plantID
        self.gardenPlantInstanceID = gardenPlantInstanceID
        self.plotID = plotID
        self.pointTransactionID = pointTransactionID
        self.occurredAt = occurredAt
        self.schemaVersion = schemaVersion
        self.causationEventID = causationEventID
    }
}

public struct GardenPlantCultivated: DomainEvent, Hashable {
    public static let eventName = "garden.plant.cultivated"
    public static let currentSchemaVersion = 1

    public let eventID: DomainEventID
    public let studentID: StudentID
    public let plantID: PlantID
    public let gardenPlantInstanceID: GardenPlantInstanceID
    public let previousGrowthStage: Int
    public let currentGrowthStage: Int
    public let pointTransactionID: PointTransactionID?
    public let occurredAt: Date
    public let schemaVersion: Int
    public let causationEventID: DomainEventID?

    public init(
        eventID: DomainEventID = DomainEventID(),
        studentID: StudentID,
        plantID: PlantID,
        gardenPlantInstanceID: GardenPlantInstanceID,
        previousGrowthStage: Int,
        currentGrowthStage: Int,
        pointTransactionID: PointTransactionID?,
        occurredAt: Date,
        schemaVersion: Int = GardenPlantCultivated.currentSchemaVersion,
        causationEventID: DomainEventID? = nil
    ) {
        precondition(previousGrowthStage >= 0 && currentGrowthStage > previousGrowthStage)
        self.eventID = eventID
        self.studentID = studentID
        self.plantID = plantID
        self.gardenPlantInstanceID = gardenPlantInstanceID
        self.previousGrowthStage = previousGrowthStage
        self.currentGrowthStage = currentGrowthStage
        self.pointTransactionID = pointTransactionID
        self.occurredAt = occurredAt
        self.schemaVersion = schemaVersion
        self.causationEventID = causationEventID
    }
}

public struct GardenEventCompleted: DomainEvent, Hashable {
    public static let eventName = "garden.event.completed"
    public static let currentSchemaVersion = 1

    public let eventID: DomainEventID
    public let studentID: StudentID
    public let plantID: PlantID
    public let gardenPlantInstanceID: GardenPlantInstanceID
    public let eventKey: String
    public let contentVersion: String
    public let growthStage: Int
    public let resultKey: String
    public let occurredAt: Date
    public let schemaVersion: Int
    public let causationEventID: DomainEventID?

    public init(
        eventID: DomainEventID,
        studentID: StudentID,
        plantID: PlantID,
        gardenPlantInstanceID: GardenPlantInstanceID,
        eventKey: String,
        contentVersion: String,
        growthStage: Int,
        resultKey: String,
        occurredAt: Date,
        schemaVersion: Int = GardenEventCompleted.currentSchemaVersion,
        causationEventID: DomainEventID? = nil
    ) {
        self.eventID = eventID
        self.studentID = studentID
        self.plantID = plantID
        self.gardenPlantInstanceID = gardenPlantInstanceID
        self.eventKey = eventKey
        self.contentVersion = contentVersion
        self.growthStage = growthStage
        self.resultKey = resultKey
        self.occurredAt = occurredAt
        self.schemaVersion = schemaVersion
        self.causationEventID = causationEventID
    }
}

public struct PlantRevisitCompleted: DomainEvent, Hashable {
    public static let eventName = "plant.revisit.completed"
    public static let currentSchemaVersion = 1

    public let eventID: DomainEventID
    public let studentID: StudentID
    public let plantID: PlantID
    public let observationID: String
    public let previousObservationID: String
    public let subjectID: String
    public let occurredAt: Date
    public let schemaVersion: Int
    public let causationEventID: DomainEventID?

    public init(
        eventID: DomainEventID,
        studentID: StudentID,
        plantID: PlantID,
        observationID: String,
        previousObservationID: String,
        subjectID: String,
        occurredAt: Date,
        schemaVersion: Int = PlantRevisitCompleted.currentSchemaVersion,
        causationEventID: DomainEventID? = nil
    ) {
        self.eventID = eventID
        self.studentID = studentID
        self.plantID = plantID
        self.observationID = observationID
        self.previousObservationID = previousObservationID
        self.subjectID = subjectID
        self.occurredAt = occurredAt
        self.schemaVersion = schemaVersion
        self.causationEventID = causationEventID
    }
}

public struct PlantDigitalObservationCompleted: DomainEvent, Hashable {
    public static let eventName = "plant.digital-observation.completed"
    public static let currentSchemaVersion = 1

    public let eventID: DomainEventID
    public let studentID: StudentID
    public let plantID: PlantID
    public let subjectID: String
    public let sourceGardenPlantInstanceID: GardenPlantInstanceID?
    public let occurredAt: Date
    public let schemaVersion: Int
    public let causationEventID: DomainEventID?

    public init(
        eventID: DomainEventID,
        studentID: StudentID,
        plantID: PlantID,
        subjectID: String,
        sourceGardenPlantInstanceID: GardenPlantInstanceID?,
        occurredAt: Date,
        schemaVersion: Int = PlantDigitalObservationCompleted.currentSchemaVersion,
        causationEventID: DomainEventID? = nil
    ) {
        self.eventID = eventID
        self.studentID = studentID
        self.plantID = plantID
        self.subjectID = subjectID
        self.sourceGardenPlantInstanceID = sourceGardenPlantInstanceID
        self.occurredAt = occurredAt
        self.schemaVersion = schemaVersion
        self.causationEventID = causationEventID
    }
}

public struct BadgeUnlocked: DomainEvent, Hashable {
    public static let eventName = "badge.unlocked"
    public static let currentSchemaVersion = 1

    public let eventID: DomainEventID
    public let studentID: StudentID
    public let badgeID: BadgeID
    public let occurredAt: Date
    public let schemaVersion: Int
    public let causationEventID: DomainEventID?

    public init(
        eventID: DomainEventID = DomainEventID(),
        studentID: StudentID,
        badgeID: BadgeID,
        occurredAt: Date,
        schemaVersion: Int = BadgeUnlocked.currentSchemaVersion,
        causationEventID: DomainEventID? = nil
    ) {
        self.eventID = eventID
        self.studentID = studentID
        self.badgeID = badgeID
        self.occurredAt = occurredAt
        self.schemaVersion = schemaVersion
        self.causationEventID = causationEventID
    }
}

public struct StudentLevelIncreased: DomainEvent, Hashable {
    public static let eventName = "experience.level.increased"
    public static let currentSchemaVersion = 1

    public let eventID: DomainEventID
    public let studentID: StudentID
    public let previousLevel: StudentLevel
    public let currentLevel: StudentLevel
    public let levelUpPointTransactionID: PointTransactionID
    public let occurredAt: Date
    public let schemaVersion: Int
    public let causationEventID: DomainEventID?

    public init(
        eventID: DomainEventID = DomainEventID(),
        studentID: StudentID,
        previousLevel: StudentLevel,
        currentLevel: StudentLevel,
        levelUpPointTransactionID: PointTransactionID,
        occurredAt: Date,
        schemaVersion: Int = StudentLevelIncreased.currentSchemaVersion,
        causationEventID: DomainEventID? = nil
    ) {
        precondition(currentLevel > previousLevel)
        self.eventID = eventID
        self.studentID = studentID
        self.previousLevel = previousLevel
        self.currentLevel = currentLevel
        self.levelUpPointTransactionID = levelUpPointTransactionID
        self.occurredAt = occurredAt
        self.schemaVersion = schemaVersion
        self.causationEventID = causationEventID
    }
}

public protocol KnowledgeUnitUnlockedHandling: Sendable {
    func handle(_ event: KnowledgeUnitUnlocked) async throws -> DomainEventHandlingOutcome
}

public protocol GardenPlantPlacedHandling: Sendable {
    func handle(_ event: GardenPlantPlaced) async throws -> DomainEventHandlingOutcome
}

public protocol GardenPlantCultivatedHandling: Sendable {
    func handle(_ event: GardenPlantCultivated) async throws -> DomainEventHandlingOutcome
}

public protocol GardenEventCompletedHandling: Sendable {
    func handle(_ event: GardenEventCompleted) async throws -> DomainEventHandlingOutcome
}

public protocol PlantRevisitCompletedHandling: Sendable {
    func handle(_ event: PlantRevisitCompleted) async throws -> DomainEventHandlingOutcome
}

public protocol PlantDigitalObservationCompletedHandling: Sendable {
    func handle(_ event: PlantDigitalObservationCompleted) async throws -> DomainEventHandlingOutcome
}

public protocol StudentLevelIncreasedHandling: Sendable {
    func handle(_ event: StudentLevelIncreased) async throws -> DomainEventHandlingOutcome
}
