import Foundation

public enum KnowledgeEvidenceKind: String, Codable, CaseIterable, Hashable, Sendable {
    case freeExpression
    case quiz
    case imageChoice
    case imageRegionSelection
    case taskObservation
    case legacyMigration
}

public enum KnowledgeEvidenceSource: Codable, Hashable, Sendable {
    case studentInput
    case taskObservation(referenceID: String)
    case legacyMigration(referenceID: String)
}

public enum KnowledgeEvidenceValidation: String, Codable, Hashable, Sendable {
    case valid
    case partial
    case invalid
}

public struct KnowledgeEvidenceKindPair: Codable, Hashable, Sendable {
    public let first: KnowledgeEvidenceKind
    public let second: KnowledgeEvidenceKind

    public init(_ lhs: KnowledgeEvidenceKind, _ rhs: KnowledgeEvidenceKind) {
        precondition(lhs != rhs, "Independent evidence kinds must differ.")
        if lhs.rawValue < rhs.rawValue {
            first = lhs
            second = rhs
        } else {
            first = rhs
            second = lhs
        }
    }

    public func contains(
        _ lhs: KnowledgeEvidenceKind,
        _ rhs: KnowledgeEvidenceKind
    ) -> Bool {
        guard lhs != rhs else { return false }
        return self == KnowledgeEvidenceKindPair(lhs, rhs)
    }
}

public struct SubmitKnowledgeEvidenceRequest: Codable, Hashable, Sendable {
    public let commandID: CommandID
    public let evidenceID: MasteryEvidenceID
    public let studentID: StudentID
    public let plantID: PlantID
    public let knowledgeUnitID: KnowledgeUnitID
    public let kind: KnowledgeEvidenceKind
    public let source: KnowledgeEvidenceSource
    public let validation: KnowledgeEvidenceValidation
    public let independenceKey: String
    public let sourceEventID: DomainEventID?
    public let submittedAt: Date

    public init(
        commandID: CommandID = CommandID(),
        evidenceID: MasteryEvidenceID = MasteryEvidenceID(),
        studentID: StudentID,
        plantID: PlantID,
        knowledgeUnitID: KnowledgeUnitID,
        kind: KnowledgeEvidenceKind,
        source: KnowledgeEvidenceSource,
        validation: KnowledgeEvidenceValidation,
        independenceKey: String,
        sourceEventID: DomainEventID? = nil,
        submittedAt: Date
    ) throws {
        let trimmedKey = independenceKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty, trimmedKey == independenceKey else {
            throw ContractValueValidationError.invalidIndependenceKey
        }
        self.commandID = commandID
        self.evidenceID = evidenceID
        self.studentID = studentID
        self.plantID = plantID
        self.knowledgeUnitID = knowledgeUnitID
        self.kind = kind
        self.source = source
        self.validation = validation
        self.independenceKey = independenceKey
        self.sourceEventID = sourceEventID
        self.submittedAt = submittedAt
    }
}

public enum KnowledgeEvidenceSubmissionRejection: String, Codable, Hashable, Sendable {
    case partialEvidence
    case invalidEvidence
    case unsupportedPlant
    case unsupportedKnowledgeUnit
    case unsupportedEvidenceKind
    case duplicateEvidence
    case duplicateSourceEvent
    case duplicateCommandConflict
}

public struct KnowledgeUnitProgressSnapshot: Codable, Hashable, Sendable {
    public let knowledgeUnitID: KnowledgeUnitID
    public let validEvidenceKinds: [KnowledgeEvidenceKind]
    public let isUnlocked: Bool
    public let unlockedAt: Date?
    public let reviewSuggested: Bool
    public let updatedAt: Date

    public init(
        knowledgeUnitID: KnowledgeUnitID,
        validEvidenceKinds: [KnowledgeEvidenceKind],
        isUnlocked: Bool,
        unlockedAt: Date?,
        reviewSuggested: Bool,
        updatedAt: Date
    ) {
        self.knowledgeUnitID = knowledgeUnitID
        self.validEvidenceKinds = validEvidenceKinds
        self.isUnlocked = isUnlocked
        self.unlockedAt = unlockedAt
        self.reviewSuggested = reviewSuggested
        self.updatedAt = updatedAt
    }
}

public enum KnowledgeEvidenceSubmissionOutcome: Codable, Hashable, Sendable {
    case accepted(
        progress: KnowledgeUnitProgressSnapshot,
        newlyUnlocked: Bool
    )
    case rejected(
        reason: KnowledgeEvidenceSubmissionRejection,
        progress: KnowledgeUnitProgressSnapshot?
    )
}

public protocol KnowledgeEvidenceSubmitting: Sendable {
    func submit(
        _ request: SubmitKnowledgeEvidenceRequest
    ) async throws -> KnowledgeEvidenceSubmissionOutcome
}

public protocol KnowledgeUnitProgressProviding: Sendable {
    func knowledgeUnitProgress(
        studentID: StudentID,
        plantID: PlantID
    ) async throws -> [KnowledgeUnitProgressSnapshot]
}

public enum MemoryTreeEntryKind: String, Codable, Hashable, Sendable {
    case verifiedEvidence
    case knowledgeUnlock
    case gardenEvent
    case digitalObservation
    case realRevisit
}

public struct MemoryTreeEntrySnapshot: Codable, Hashable, Sendable {
    public let entryID: MemoryTreeEntryID
    public let kind: MemoryTreeEntryKind
    public let knowledgeUnitID: KnowledgeUnitID?
    public let evidenceID: MasteryEvidenceID?
    public let eventID: DomainEventID?
    public let occurredAt: Date

    public init(
        entryID: MemoryTreeEntryID,
        kind: MemoryTreeEntryKind,
        knowledgeUnitID: KnowledgeUnitID?,
        evidenceID: MasteryEvidenceID?,
        eventID: DomainEventID?,
        occurredAt: Date
    ) {
        self.entryID = entryID
        self.kind = kind
        self.knowledgeUnitID = knowledgeUnitID
        self.evidenceID = evidenceID
        self.eventID = eventID
        self.occurredAt = occurredAt
    }
}

public struct MemoryTreeSnapshot: Codable, Hashable, Sendable {
    public let studentID: StudentID
    public let plantID: PlantID
    public let entries: [MemoryTreeEntrySnapshot]
    public let updatedAt: Date

    public init(
        studentID: StudentID,
        plantID: PlantID,
        entries: [MemoryTreeEntrySnapshot],
        updatedAt: Date
    ) {
        self.studentID = studentID
        self.plantID = plantID
        self.entries = entries
        self.updatedAt = updatedAt
    }
}

public protocol MemoryTreeProviding: Sendable {
    func memoryTree(
        studentID: StudentID,
        plantID: PlantID
    ) async throws -> MemoryTreeSnapshot
}

public enum KnowledgeDiscoveryMode: String, Codable, Hashable, Sendable {
    case quickFind
    case continueObserving
    case waitForOpportunity
}

public struct LockedKnowledgeHints: Codable, Hashable, Sendable {
    public let timing: String?
    public let location: String?
    public let observationMethod: String?

    public init(
        timing: String? = nil,
        location: String? = nil,
        observationMethod: String? = nil
    ) {
        self.timing = timing
        self.location = location
        self.observationMethod = observationMethod
    }
}

public struct KnowledgeUnitCatalogSnapshot: Codable, Hashable, Sendable {
    public let plantID: PlantID
    public let knowledgeUnitID: KnowledgeUnitID
    public let discoveryMode: KnowledgeDiscoveryMode
    public let qualifyingEvidencePairs: Set<KnowledgeEvidenceKindPair>
    public let lockedHints: LockedKnowledgeHints
    public let isSafetyCritical: Bool
    public let contentVersion: String

    public init(
        plantID: PlantID,
        knowledgeUnitID: KnowledgeUnitID,
        discoveryMode: KnowledgeDiscoveryMode,
        qualifyingEvidencePairs: Set<KnowledgeEvidenceKindPair>,
        lockedHints: LockedKnowledgeHints = LockedKnowledgeHints(),
        isSafetyCritical: Bool = false,
        contentVersion: String
    ) {
        precondition(!qualifyingEvidencePairs.isEmpty)
        precondition(!contentVersion.isEmpty)
        self.plantID = plantID
        self.knowledgeUnitID = knowledgeUnitID
        self.discoveryMode = discoveryMode
        self.qualifyingEvidencePairs = qualifyingEvidencePairs
        self.lockedHints = lockedHints
        self.isSafetyCritical = isSafetyCritical
        self.contentVersion = contentVersion
    }
}

public struct PlantKnowledgeCatalogSnapshot: Codable, Hashable, Sendable {
    public let plantID: PlantID
    public let identityKnowledgeUnitID: KnowledgeUnitID
    public let knowledgeUnits: [KnowledgeUnitCatalogSnapshot]
    public let growthStageByUnlockedUnitCount: [Int: Int]
    public let contentVersion: String

    public init(
        plantID: PlantID,
        identityKnowledgeUnitID: KnowledgeUnitID,
        knowledgeUnits: [KnowledgeUnitCatalogSnapshot],
        growthStageByUnlockedUnitCount: [Int: Int],
        contentVersion: String
    ) {
        let unitIDs = Set(knowledgeUnits.map(\.knowledgeUnitID))
        precondition(unitIDs.count == knowledgeUnits.count)
        precondition(unitIDs.contains(identityKnowledgeUnitID))
        precondition(knowledgeUnits.allSatisfy { $0.plantID == plantID })
        precondition(
            growthStageByUnlockedUnitCount.allSatisfy {
                $0.key >= 0 && $0.value >= 0
            }
        )
        precondition(!contentVersion.isEmpty)
        self.plantID = plantID
        self.identityKnowledgeUnitID = identityKnowledgeUnitID
        self.knowledgeUnits = knowledgeUnits
        self.growthStageByUnlockedUnitCount = growthStageByUnlockedUnitCount
        self.contentVersion = contentVersion
    }
}

public protocol PlantKnowledgeCatalogProviding: Sendable {
    func plantKnowledgeCatalog(
        for plantID: PlantID
    ) async throws -> PlantKnowledgeCatalogSnapshot?
}
