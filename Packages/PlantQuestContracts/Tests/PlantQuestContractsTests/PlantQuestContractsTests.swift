import Foundation
import XCTest
@testable import PlantQuestContracts

final class PlantQuestContractsTests: XCTestCase {
    private let studentID = StudentID(
        UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    )
    private let occurredAt = Date(timeIntervalSince1970: 1_787_500_800)

    func testContractVersionIsFrozenAtZeroThree() {
        XCTAssertEqual(ContractVersion.current.description, "0.3.0")
    }

    func testBadgeCollectionRoundTripsLockedAndEarnedProgress() throws {
        let snapshot = BadgeCollectionSnapshot(
            studentID: studentID,
            items: [
                BadgeCollectionItemSnapshot(
                    badgeID: BadgeID(rawValue: "leaf-expert")!,
                    displayName: "叶片达人",
                    summary: "掌握 5 种植物的叶片知识。",
                    artworkKey: "leaf.fill",
                    category: .knowledgeExpert,
                    availability: .active,
                    currentValue: 2,
                    targetValue: 5,
                    unlockedAt: nil
                ),
                BadgeCollectionItemSnapshot(
                    badgeID: BadgeID(rawValue: "first-codex-unlock")!,
                    displayName: "图鉴初启",
                    summary: "第一次解锁图鉴知识。",
                    artworkKey: "book.closed.fill",
                    category: .milestone,
                    availability: .active,
                    currentValue: 1,
                    targetValue: 1,
                    unlockedAt: occurredAt
                ),
            ],
            updatedAt: occurredAt
        )

        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(BadgeCollectionSnapshot.self, from: data)

        XCTAssertEqual(decoded, snapshot)
        XCTAssertEqual(decoded.earnedCount, 1)
        XCTAssertEqual(try XCTUnwrap(decoded.items.first).progress.rawValue, 0.4, accuracy: 0.0001)
    }

    func testDomainIDsEncodeAsSingleValues() throws {
        let plantID = try PlantID(validating: "ginkgo")

        let plantJSON = try JSONEncoder().encode(plantID)
        let studentJSON = try JSONEncoder().encode(studentID)

        XCTAssertEqual(
            try JSONSerialization.jsonObject(with: plantJSON, options: .fragmentsAllowed) as? String,
            "ginkgo"
        )
        XCTAssertEqual(
            try JSONSerialization.jsonObject(with: studentJSON, options: .fragmentsAllowed) as? String,
            "11111111-1111-1111-1111-111111111111"
        )
        XCTAssertEqual(try JSONDecoder().decode(PlantID.self, from: plantJSON), plantID)
        XCTAssertEqual(try JSONDecoder().decode(StudentID.self, from: studentJSON), studentID)
    }

    func testInvalidIdentifiersAndAmountsAreRejected() throws {
        XCTAssertNil(PlantID(rawValue: ""))
        XCTAssertNil(PlantID(rawValue: " ginkgo"))
        XCTAssertNil(PointAmount(rawValue: -1))

        let zeroSpend = PointAmount.zero
        XCTAssertThrowsError(
            try ReservePointsRequest(
                studentID: studentID,
                amount: zeroSpend,
                purpose: .plantPlacement(plantID: PlantID(rawValue: "ginkgo")!),
                requestedAt: occurredAt
            )
        ) { error in
            XCTAssertEqual(error as? ContractValueValidationError, .zeroPointSpend)
        }
    }

    func testKnowledgeUnlockEventRoundTripsWithStableSchema() throws {
        let event = KnowledgeUnitUnlocked(
            eventID: DomainEventID(
                UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
            ),
            studentID: studentID,
            plantID: try PlantID(validating: "ginkgo"),
            knowledgeUnitID: try KnowledgeUnitID(validating: "ginkgo.leaf"),
            occurredAt: occurredAt
        )

        let data = try JSONEncoder().encode(event)
        let decoded = try JSONDecoder().decode(KnowledgeUnitUnlocked.self, from: data)
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(decoded, event)
        XCTAssertEqual(object["schemaVersion"] as? Int, 1)
        XCTAssertEqual(
            object["eventID"] as? String,
            "22222222-2222-2222-2222-222222222222"
        )
    }

    func testKnowledgeEvidenceSubmissionRoundTripsThroughTheSharedContract() throws {
        let request = try SubmitKnowledgeEvidenceRequest(
            commandID: CommandID(
                UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
            ),
            evidenceID: MasteryEvidenceID(
                UUID(uuidString: "44444444-4444-4444-4444-444444444444")!
            ),
            studentID: studentID,
            plantID: try PlantID(validating: "ginkgo"),
            knowledgeUnitID: try KnowledgeUnitID(validating: "ginkgo.leaf"),
            kind: .imageChoice,
            source: .studentInput,
            validation: .valid,
            independenceKey: "image-choice:fan-leaf",
            submittedAt: occurredAt
        )

        let data = try JSONEncoder().encode(request)

        XCTAssertEqual(
            try JSONDecoder().decode(SubmitKnowledgeEvidenceRequest.self, from: data),
            request
        )
    }

    func testReservationOutcomeRoundTrips() throws {
        let amount = try PointAmount(validating: 20)
        let reservation = PointSpendReservation(
            reservationID: PointReservationID(),
            commandID: CommandID(),
            studentID: studentID,
            amount: amount,
            purpose: .plantPlacement(plantID: try PlantID(validating: "ginkgo")),
            expiresAt: occurredAt.addingTimeInterval(60)
        )
        let outcome = PointReservationOutcome.reserved(reservation)

        let data = try JSONEncoder().encode(outcome)
        XCTAssertEqual(
            try JSONDecoder().decode(PointReservationOutcome.self, from: data),
            outcome
        )
    }

    func testPublicProfileSchemaCannotLeakPointBalance() throws {
        let profile = StudentPublicProfileSnapshot(
            studentID: studentID,
            level: try StudentLevel(validating: 3),
            experienceProgress: try ProgressFraction(validating: 0.4),
            badgeCount: 0,
            featuredBadges: [],
            gardenPreview: nil,
            updatedAt: occurredAt
        )

        let data = try JSONEncoder().encode(profile)
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        let forbiddenKeys = ["points", "pointBalance", "available", "reserved"]

        for key in forbiddenKeys {
            XCTAssertNil(object[key], "Public profile unexpectedly exposes \(key)")
        }
    }

    func testKnowledgeHandlerMakesDuplicateDeliveryObservable() async throws {
        let handler = IdempotentKnowledgeHandler()
        let event = KnowledgeUnitUnlocked(
            studentID: studentID,
            plantID: try PlantID(validating: "ginkgo"),
            knowledgeUnitID: try KnowledgeUnitID(validating: "ginkgo.leaf"),
            occurredAt: occurredAt
        )

        let first = try await handler.handle(event)
        let replay = try await handler.handle(event)

        XCTAssertEqual(first, .applied)
        XCTAssertEqual(replay, .duplicateIgnored)
    }
}

private actor IdempotentKnowledgeHandler: KnowledgeUnitUnlockedHandling {
    private var processedEventIDs: Set<DomainEventID> = []

    func handle(_ event: KnowledgeUnitUnlocked) async throws -> DomainEventHandlingOutcome {
        guard processedEventIDs.insert(event.eventID).inserted else {
            return .duplicateIgnored
        }
        return .applied
    }
}
