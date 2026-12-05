import Foundation

public enum PointSpendPurpose: Codable, Hashable, Sendable {
    /// Garden V2 purchase. Plant assets are sold as seeds, never mature instances.
    case gardenSeedOrDecoration(assetID: String)
    case plantPlacement(plantID: PlantID)
    case plantCultivation(instanceID: GardenPlantInstanceID)
    case plotUnlock(plotID: GardenPlotID)
    case decoration(decorationID: GardenDecorationID)
}

public struct ReservePointsRequest: Codable, Hashable, Sendable {
    public let commandID: CommandID
    public let studentID: StudentID
    public let amount: PointAmount
    public let purpose: PointSpendPurpose
    public let requestedAt: Date

    public init(
        commandID: CommandID = CommandID(),
        studentID: StudentID,
        amount: PointAmount,
        purpose: PointSpendPurpose,
        requestedAt: Date
    ) throws {
        guard amount > .zero else {
            throw ContractValueValidationError.zeroPointSpend
        }
        self.commandID = commandID
        self.studentID = studentID
        self.amount = amount
        self.purpose = purpose
        self.requestedAt = requestedAt
    }
}

public struct PointSpendReservation: Codable, Hashable, Sendable {
    public let reservationID: PointReservationID
    public let commandID: CommandID
    public let studentID: StudentID
    public let amount: PointAmount
    public let purpose: PointSpendPurpose
    public let expiresAt: Date

    public init(
        reservationID: PointReservationID,
        commandID: CommandID,
        studentID: StudentID,
        amount: PointAmount,
        purpose: PointSpendPurpose,
        expiresAt: Date
    ) {
        self.reservationID = reservationID
        self.commandID = commandID
        self.studentID = studentID
        self.amount = amount
        self.purpose = purpose
        self.expiresAt = expiresAt
    }
}

public enum PointReservationRejectionCode: String, Codable, Hashable, Sendable {
    case insufficientPoints
    case spendingNotAllowed
    case duplicateCommandConflict
}

public struct PointReservationRejection: Codable, Hashable, Sendable {
    public let code: PointReservationRejectionCode
    public let availableBalance: PointAmount?

    public init(code: PointReservationRejectionCode, availableBalance: PointAmount? = nil) {
        self.code = code
        self.availableBalance = availableBalance
    }
}

public enum PointReservationOutcome: Codable, Hashable, Sendable {
    case reserved(PointSpendReservation)
    case rejected(PointReservationRejection)
}

public struct CommitPointReservationRequest: Codable, Hashable, Sendable {
    public let commandID: CommandID
    public let reservationID: PointReservationID
    public let requestedAt: Date

    public init(
        commandID: CommandID = CommandID(),
        reservationID: PointReservationID,
        requestedAt: Date
    ) {
        self.commandID = commandID
        self.reservationID = reservationID
        self.requestedAt = requestedAt
    }
}

public struct PointTransactionReceipt: Codable, Hashable, Sendable {
    public let transactionID: PointTransactionID
    public let reservationID: PointReservationID
    public let studentID: StudentID
    public let debitedAmount: PointAmount
    public let balanceAfter: PointAmount
    public let committedAt: Date

    public init(
        transactionID: PointTransactionID,
        reservationID: PointReservationID,
        studentID: StudentID,
        debitedAmount: PointAmount,
        balanceAfter: PointAmount,
        committedAt: Date
    ) {
        self.transactionID = transactionID
        self.reservationID = reservationID
        self.studentID = studentID
        self.debitedAmount = debitedAmount
        self.balanceAfter = balanceAfter
        self.committedAt = committedAt
    }
}

public enum PointCommitRejectionCode: String, Codable, Hashable, Sendable {
    case reservationNotFound
    case reservationExpired
    case reservationCancelled
    case duplicateCommandConflict
}

public enum PointCommitOutcome: Codable, Hashable, Sendable {
    case committed(PointTransactionReceipt)
    case rejected(PointCommitRejectionCode)
}

public enum PointReservationCancellationReason: String, Codable, Hashable, Sendable {
    case userCancelled
    case gardenMutationFailed
    case eligibilityChanged
    case systemFailure
}

public struct CancelPointReservationRequest: Codable, Hashable, Sendable {
    public let commandID: CommandID
    public let reservationID: PointReservationID
    public let reason: PointReservationCancellationReason
    public let requestedAt: Date

    public init(
        commandID: CommandID = CommandID(),
        reservationID: PointReservationID,
        reason: PointReservationCancellationReason,
        requestedAt: Date
    ) {
        self.commandID = commandID
        self.reservationID = reservationID
        self.reason = reason
        self.requestedAt = requestedAt
    }
}

public struct PointReservationCancellationReceipt: Codable, Hashable, Sendable {
    public let reservationID: PointReservationID
    public let studentID: StudentID
    public let releasedAmount: PointAmount
    public let cancelledAt: Date

    public init(
        reservationID: PointReservationID,
        studentID: StudentID,
        releasedAmount: PointAmount,
        cancelledAt: Date
    ) {
        self.reservationID = reservationID
        self.studentID = studentID
        self.releasedAmount = releasedAmount
        self.cancelledAt = cancelledAt
    }
}

public enum PointCancellationRejectionCode: String, Codable, Hashable, Sendable {
    case reservationNotFound
    case reservationAlreadyCommitted
    case duplicateCommandConflict
}

public enum PointCancellationOutcome: Codable, Hashable, Sendable {
    case cancelled(PointReservationCancellationReceipt)
    case rejected(PointCancellationRejectionCode)
}

/// Garden mutations must reserve points, persist their own state, then commit the reservation.
/// If persistence fails, they must cancel the reservation with the same durable workflow.
/// A thrown `commit` call has an indeterminate outcome: callers must retry the exact request and
/// `CommandID` until they receive a typed outcome. They must not assume that a thrown call was not committed.
public protocol PointSpending: Sendable {
    func reserve(_ request: ReservePointsRequest) async throws -> PointReservationOutcome
    func commit(_ request: CommitPointReservationRequest) async throws -> PointCommitOutcome
    func cancel(_ request: CancelPointReservationRequest) async throws -> PointCancellationOutcome
}

public struct PlaceGardenPlantRequest: Codable, Hashable, Sendable {
    public let commandID: CommandID
    public let studentID: StudentID
    public let plantID: PlantID
    public let plotID: GardenPlotID
    public let position: GardenPosition
    public let requestedAt: Date

    public init(
        commandID: CommandID = CommandID(),
        studentID: StudentID,
        plantID: PlantID,
        plotID: GardenPlotID,
        position: GardenPosition,
        requestedAt: Date
    ) {
        self.commandID = commandID
        self.studentID = studentID
        self.plantID = plantID
        self.plotID = plotID
        self.position = position
        self.requestedAt = requestedAt
    }
}

public struct GardenPlantPlacementReceipt: Codable, Hashable, Sendable {
    public let plant: GardenPlantInstanceSummary
    public let pointTransactionID: PointTransactionID
    public let eventID: DomainEventID
    public let placedAt: Date

    public init(
        plant: GardenPlantInstanceSummary,
        pointTransactionID: PointTransactionID,
        eventID: DomainEventID,
        placedAt: Date
    ) {
        self.plant = plant
        self.pointTransactionID = pointTransactionID
        self.eventID = eventID
        self.placedAt = placedAt
    }
}

public enum GardenPlantPlacementRejection: String, Codable, Hashable, Sendable {
    case knowledgeRequirementNotMet
    case insufficientPoints
    case plotUnavailable
    case positionOccupied
    case duplicateCommandConflict
}

public enum GardenPlantPlacementOutcome: Codable, Hashable, Sendable {
    case placed(GardenPlantPlacementReceipt)
    case rejected(GardenPlantPlacementRejection)
}

public protocol GardenPlantPlacing: Sendable {
    func place(_ request: PlaceGardenPlantRequest) async throws -> GardenPlantPlacementOutcome
}

public struct CultivateGardenPlantRequest: Codable, Hashable, Sendable {
    public let commandID: CommandID
    public let studentID: StudentID
    public let gardenPlantInstanceID: GardenPlantInstanceID
    public let requestedAt: Date

    public init(
        commandID: CommandID = CommandID(),
        studentID: StudentID,
        gardenPlantInstanceID: GardenPlantInstanceID,
        requestedAt: Date
    ) {
        self.commandID = commandID
        self.studentID = studentID
        self.gardenPlantInstanceID = gardenPlantInstanceID
        self.requestedAt = requestedAt
    }
}

public struct GardenPlantCultivationReceipt: Codable, Hashable, Sendable {
    public let plant: GardenPlantInstanceSummary
    public let pointTransactionID: PointTransactionID
    public let eventID: DomainEventID
    public let cultivatedAt: Date

    public init(
        plant: GardenPlantInstanceSummary,
        pointTransactionID: PointTransactionID,
        eventID: DomainEventID,
        cultivatedAt: Date
    ) {
        self.plant = plant
        self.pointTransactionID = pointTransactionID
        self.eventID = eventID
        self.cultivatedAt = cultivatedAt
    }
}

public enum GardenPlantCultivationRejection: String, Codable, Hashable, Sendable {
    case plantNotFound
    case knowledgeCapReached
    case insufficientPoints
    case duplicateCommandConflict
}

public enum GardenPlantCultivationOutcome: Codable, Hashable, Sendable {
    case cultivated(GardenPlantCultivationReceipt)
    case rejected(GardenPlantCultivationRejection)
}

public protocol GardenPlantCultivating: Sendable {
    func cultivate(_ request: CultivateGardenPlantRequest) async throws -> GardenPlantCultivationOutcome
}

public struct UpdateStudentPublicSettingsRequest: Codable, Hashable, Sendable {
    public let commandID: CommandID
    public let studentID: StudentID
    public let gardenVisibility: GardenPublicVisibility
    public let hiddenBadgeIDs: Set<BadgeID>
    public let pinnedBadgeID: BadgeID?
    public let requestedAt: Date

    public init(
        commandID: CommandID = CommandID(),
        studentID: StudentID,
        gardenVisibility: GardenPublicVisibility,
        hiddenBadgeIDs: Set<BadgeID>,
        pinnedBadgeID: BadgeID?,
        requestedAt: Date
    ) {
        self.commandID = commandID
        self.studentID = studentID
        self.gardenVisibility = gardenVisibility
        self.hiddenBadgeIDs = hiddenBadgeIDs
        self.pinnedBadgeID = pinnedBadgeID
        self.requestedAt = requestedAt
    }
}

public protocol StudentPublicSettingsUpdating: Sendable {
    func updatePublicSettings(
        _ request: UpdateStudentPublicSettingsRequest
    ) async throws -> StudentPublicSettingsSnapshot
}
