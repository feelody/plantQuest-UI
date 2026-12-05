import Foundation
import PlantQuestContracts

/// Owns badge progress, unlock records, consumed event IDs, and the badge
/// outbox. Actor isolation makes the event check and state transition atomic
/// within this module.
public actor BadgeService<Publisher: DomainEventPublishing>:
    BadgeSummaryProviding,
    BadgeCollectionProviding,
    KnowledgeUnitUnlockedHandling,
    GardenPlantPlacedHandling,
    GardenPlantCultivatedHandling,
    PlantRevisitCompletedHandling,
    StudentLevelIncreasedHandling
{
    private let catalog: BadgeCatalog
    private let persistenceURL: URL?
    private let publisher: Publisher
    private var state: BadgeModuleState

    /// Pass `nil` for an in-memory service. A file URL enables durable state
    /// for progress, unlocks, consumed event IDs, and pending outbox events.
    public init(
        catalog: BadgeCatalog = .standard,
        persistenceURL: URL? = nil,
        publisher: Publisher
    ) throws {
        self.catalog = catalog
        self.persistenceURL = persistenceURL
        self.publisher = publisher
        state = try Self.loadState(from: persistenceURL)
    }

    public func badgeSummary(for studentID: StudentID) async throws -> BadgeSummary {
        guard let student = studentState(for: studentID) else {
            return BadgeSummary(
                studentID: studentID,
                earnedCount: 0,
                earnedBadges: [],
                updatedAt: .distantPast
            )
        }

        let earnedBadges = student.unlockRecords
            .sorted {
                if $0.unlockedAt == $1.unlockedAt {
                    return $0.badgeID < $1.badgeID
                }
                return $0.unlockedAt > $1.unlockedAt
            }
            .map {
                BadgeSummaryItem(
                    badgeID: $0.badgeID,
                    displayName: $0.displayName,
                    summary: $0.summary,
                    artworkKey: $0.artworkKey,
                    unlockedAt: $0.unlockedAt
                )
            }

        return BadgeSummary(
            studentID: studentID,
            earnedCount: earnedBadges.count,
            earnedBadges: earnedBadges,
            updatedAt: student.updatedAt
        )
    }

    public func badgeCollection(
        for studentID: StudentID
    ) async throws -> BadgeCollectionSnapshot {
        let student = studentState(for: studentID)
        let items = catalog.definitions.map { definition in
            let progress = student?.progressRecords.first {
                $0.badgeID == definition.id
            }
            let unlock = student?.unlockRecords.first {
                $0.badgeID == definition.id
            }
            return BadgeCollectionItemSnapshot(
                badgeID: definition.id,
                displayName: definition.displayName,
                summary: definition.summary,
                artworkKey: definition.artworkKey,
                category: collectionCategory(for: definition),
                availability: collectionAvailability(for: definition),
                currentValue: unlock == nil
                    ? min(progress?.currentValue ?? 0, definition.targetValue)
                    : definition.targetValue,
                targetValue: definition.targetValue,
                unlockedAt: unlock?.unlockedAt
            )
        }
        return BadgeCollectionSnapshot(
            studentID: studentID,
            items: items,
            updatedAt: student?.updatedAt ?? .distantPast
        )
    }

    public func handle(
        _ event: KnowledgeUnitUnlocked
    ) async throws -> DomainEventHandlingOutcome {
        try await process(
            BadgeEventContext(
                eventID: event.eventID,
                studentID: event.studentID,
                occurredAt: event.occurredAt,
                schemaVersion: event.schemaVersion,
                expectedSchemaVersion: KnowledgeUnitUnlocked.currentSchemaVersion,
                fact: .knowledgeUnitUnlocked(
                    plantID: event.plantID,
                    knowledgeUnitID: event.knowledgeUnitID
                )
            )
        )
    }

    public func handle(
        _ event: GardenPlantPlaced
    ) async throws -> DomainEventHandlingOutcome {
        try await process(
            BadgeEventContext(
                eventID: event.eventID,
                studentID: event.studentID,
                occurredAt: event.occurredAt,
                schemaVersion: event.schemaVersion,
                expectedSchemaVersion: GardenPlantPlaced.currentSchemaVersion,
                fact: .gardenPlantPlaced(instanceID: event.gardenPlantInstanceID)
            )
        )
    }

    public func handle(
        _ event: GardenPlantCultivated
    ) async throws -> DomainEventHandlingOutcome {
        guard event.previousGrowthStage >= 0,
              event.currentGrowthStage > event.previousGrowthStage else {
            throw ContractFailure(
                code: .invalidRequest,
                diagnostic: "Garden cultivation stages are invalid."
            )
        }
        return try await process(
            BadgeEventContext(
                eventID: event.eventID,
                studentID: event.studentID,
                occurredAt: event.occurredAt,
                schemaVersion: event.schemaVersion,
                expectedSchemaVersion: GardenPlantCultivated.currentSchemaVersion,
                fact: .gardenPlantCultivated(
                    instanceID: event.gardenPlantInstanceID,
                    growthStage: event.currentGrowthStage
                )
            )
        )
    }

    public func handle(
        _ event: StudentLevelIncreased
    ) async throws -> DomainEventHandlingOutcome {
        guard event.currentLevel > event.previousLevel else {
            throw ContractFailure(
                code: .invalidRequest,
                diagnostic: "The current level must exceed the previous level."
            )
        }
        return try await process(
            BadgeEventContext(
                eventID: event.eventID,
                studentID: event.studentID,
                occurredAt: event.occurredAt,
                schemaVersion: event.schemaVersion,
                expectedSchemaVersion: StudentLevelIncreased.currentSchemaVersion,
                fact: .studentLevelIncreased(level: event.currentLevel)
            )
        )
    }

    public func handle(
        _ event: PlantRevisitCompleted
    ) async throws -> DomainEventHandlingOutcome {
        try await process(
            BadgeEventContext(
                eventID: event.eventID,
                studentID: event.studentID,
                occurredAt: event.occurredAt,
                schemaVersion: event.schemaVersion,
                expectedSchemaVersion: PlantRevisitCompleted.currentSchemaVersion,
                fact: .plantRevisited
            )
        )
    }

    /// Retries the durable badge outbox. The same BadgeUnlocked event ID is
    /// reused until removal is persisted, so delivery is safely at-least-once.
    public func publishPendingEvents() async throws {
        while let event = state.pendingBadgeUnlockedEvents.first {
            try await publisher.publish(event)

            var nextState = state
            nextState.pendingBadgeUnlockedEvents.removeAll {
                $0.eventID == event.eventID
            }
            try persist(nextState)
            state = nextState
        }
    }

    private func process(
        _ context: BadgeEventContext
    ) async throws -> DomainEventHandlingOutcome {
        // Event identity is checked before schema or business processing, as
        // required by the at-least-once contract.
        if state.processedEventIDs.contains(context.eventID) {
            return .duplicateIgnored
        }

        guard context.schemaVersion == context.expectedSchemaVersion else {
            throw ContractFailure(
                code: .unsupportedSchemaVersion,
                diagnostic: "Unsupported event schema version \(context.schemaVersion)."
            )
        }

        var nextState = state
        let studentIndex = nextState.students.firstIndex {
            $0.studentID == context.studentID
        }
        var student = studentIndex.map { nextState.students[$0] }
            ?? StudentBadgeState(
                studentID: context.studentID,
                updatedAt: context.occurredAt
            )

        for definition in catalog.definitions {
            guard !student.unlockRecords.contains(where: {
                $0.badgeID == definition.id
            }) else { continue }

            let progressIndex = student.progressRecords.firstIndex {
                $0.badgeID == definition.id
            }
            var progress = progressIndex.map { student.progressRecords[$0] }
                ?? BadgeProgressRecord(
                    badgeID: definition.id,
                    updatedAt: context.occurredAt
                )

            guard apply(
                context.fact,
                to: &progress,
                definition: definition,
                occurredAt: context.occurredAt
            ) else { continue }

            if let progressIndex {
                student.progressRecords[progressIndex] = progress
            } else {
                student.progressRecords.append(progress)
            }

            guard progress.currentValue >= definition.targetValue else {
                continue
            }

            let unlock = BadgeUnlockRecord(
                badgeID: definition.id,
                displayName: definition.displayName,
                summary: definition.summary,
                artworkKey: definition.artworkKey,
                catalogVersion: catalog.version,
                unlockedAt: context.occurredAt,
                sourceEventID: context.eventID
            )
            student.unlockRecords.append(unlock)
            nextState.pendingBadgeUnlockedEvents.append(
                BadgeUnlocked(
                    studentID: context.studentID,
                    badgeID: definition.id,
                    occurredAt: context.occurredAt,
                    causationEventID: context.eventID
                )
            )
        }

        nextState.processedEventIDs.insert(context.eventID)
        student.updatedAt = max(student.updatedAt, context.occurredAt)
        if let studentIndex {
            nextState.students[studentIndex] = student
        } else {
            nextState.students.append(student)
        }

        // The source event ID, progress, unlocks, and outbox are written in one
        // atomic state replacement before any BadgeUnlocked event is published.
        try persist(nextState)
        state = nextState
        try await publishPendingEvents()
        return .applied
    }

    private func apply(
        _ fact: BadgeFact,
        to progress: inout BadgeProgressRecord,
        definition: BadgeDefinition,
        occurredAt: Date
    ) -> Bool {
        let changed: Bool

        switch (definition.rule, fact) {
        case let (
            .knowledgeUnits(eligibleUnitIDs),
            .knowledgeUnitUnlocked(_, knowledgeUnitID)
        ):
            guard eligibleUnitIDs?.contains(knowledgeUnitID) ?? true else {
                return false
            }
            changed = progress.knowledgeUnitIDs.insert(knowledgeUnitID).inserted
            progress.currentValue = min(
                progress.knowledgeUnitIDs.count,
                definition.targetValue
            )

        case let (
            .distinctPlants,
            .knowledgeUnitUnlocked(plantID, _)
        ):
            changed = progress.plantIDs.insert(plantID).inserted
            progress.currentValue = min(
                progress.plantIDs.count,
                definition.targetValue
            )

        case let (.gardenPlacements, .gardenPlantPlaced(instanceID)):
            changed = progress.gardenPlantInstanceIDs.insert(instanceID).inserted
            progress.currentValue = min(
                progress.gardenPlantInstanceIDs.count,
                definition.targetValue
            )

        case let (
            .gardenCultivations,
            .gardenPlantCultivated(instanceID, growthStage)
        ):
            changed = progress.cultivationKeys.insert(
                GardenCultivationKey(
                    gardenPlantInstanceID: instanceID,
                    growthStage: growthStage
                )
            ).inserted
            progress.currentValue = min(
                progress.cultivationKeys.count,
                definition.targetValue
            )

        case let (.levelReached, .studentLevelIncreased(level)):
            guard level.rawValue > progress.highestLevel else { return false }
            progress.highestLevel = level.rawValue
            progress.currentValue = min(level.rawValue, definition.targetValue)
            changed = true

        case let (.growthStageReached(requiredStage), .gardenPlantCultivated(_, growthStage)):
            let newValue = definition.targetValue == 1
                ? (growthStage >= requiredStage ? 1 : 0)
                : min(growthStage, definition.targetValue)
            guard newValue > progress.currentValue else { return false }
            progress.currentValue = newValue
            changed = true

        case (.firstPlantRevisit, .plantRevisited):
            progress.currentValue = 1
            changed = true

        case (.pendingContract, _):
            return false

        default:
            return false
        }

        guard changed else { return false }
        progress.updatedAt = max(progress.updatedAt, occurredAt)
        return true
    }

    private func studentState(for studentID: StudentID) -> StudentBadgeState? {
        state.students.first { $0.studentID == studentID }
    }

    private func collectionCategory(
        for definition: BadgeDefinition
    ) -> BadgeCollectionCategory {
        if definition.origin == .page23 {
            return .album
        }
        if definition.origin == .classic {
            return .classic
        }
        switch definition.system {
        case .knowledgeExpert:
            return .knowledgeExpert
        case .milestone:
            return .milestone
        }
    }

    private func collectionAvailability(
        for definition: BadgeDefinition
    ) -> BadgeCollectionAvailability {
        if case .pendingContract = definition.rule {
            return .awaitingEventContract
        }
        return .active
    }

    private func persist(_ nextState: BadgeModuleState) throws {
        guard let persistenceURL else { return }

        do {
            let directory = persistenceURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(nextState)
            try data.write(to: persistenceURL, options: .atomic)
        } catch {
            throw ContractFailure(
                code: .unavailable,
                diagnostic: "Badge state persistence failed: \(error.localizedDescription)",
                isRetryable: true
            )
        }
    }

    private static func loadState(from persistenceURL: URL?) throws -> BadgeModuleState {
        guard let persistenceURL,
              FileManager.default.fileExists(atPath: persistenceURL.path) else {
            return BadgeModuleState()
        }

        do {
            var state = try JSONDecoder().decode(
                BadgeModuleState.self,
                from: Data(contentsOf: persistenceURL)
            )
            guard state.schemaVersion == BadgeModuleState.currentSchemaVersion else {
                throw ContractFailure(
                    code: .unsupportedSchemaVersion,
                    diagnostic: "Unsupported badge state schema version \(state.schemaVersion)."
                )
            }
            // A legacy first-plant unlock is durable proof of the Page 23
            // planting badge. Preserve the old record and add its new album ID.
            let albumID = BadgeID(rawValue: "album-03")!
            let legacyID = BadgeID(rawValue: "first-garden-plant")!
            var migrated = false
            for index in state.students.indices {
                let student = state.students[index]
                guard !student.unlockRecords.contains(where: { $0.badgeID == albumID }),
                      let legacy = student.unlockRecords.first(where: { $0.badgeID == legacyID }) else {
                    continue
                }
                state.students[index].unlockRecords.append(
                    BadgeUnlockRecord(
                        badgeID: albumID,
                        displayName: "花园开拓者",
                        summary: "在花园种下第一颗种子",
                        artworkKey: "V6Badge03",
                        catalogVersion: 2,
                        unlockedAt: legacy.unlockedAt,
                        sourceEventID: legacy.sourceEventID
                    )
                )
                migrated = true
            }
            if migrated {
                try JSONEncoder().encode(state).write(to: persistenceURL, options: .atomic)
            }
            return state
        } catch let error as ContractFailure {
            throw error
        } catch {
            throw ContractFailure(
                code: .unavailable,
                diagnostic: "Badge state loading failed: \(error.localizedDescription)",
                isRetryable: false
            )
        }
    }
}
