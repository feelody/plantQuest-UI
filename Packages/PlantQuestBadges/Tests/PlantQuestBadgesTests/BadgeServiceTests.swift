import Foundation
import PlantQuestContracts
import XCTest
@testable import PlantQuestBadges

final class BadgeServiceTests: XCTestCase {
    private let studentID = StudentID(
        UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    )
    private let occurredAt = Date(timeIntervalSince1970: 1_787_500_800)

    func testCollectionReturnsEveryBadgeWithCategoryAvailabilityAndProgress() async throws {
        let publisher = InMemoryBadgeEventPublisher()
        let service = try BadgeService(publisher: publisher)

        _ = try await service.handle(
            knowledgeEvent(plant: "ginkgo", unit: "ginkgo.leaf")
        )
        let collection = try await service.badgeCollection(for: studentID)

        XCTAssertEqual(collection.items.count, BadgeCatalog.standard.definitions.count)
        XCTAssertEqual(collection.earnedCount, 1)

        let firstUnlock = try XCTUnwrap(
            collection.items.first { $0.badgeID == badgeID("first-codex-unlock") }
        )
        XCTAssertEqual(firstUnlock.category, .milestone)
        XCTAssertEqual(firstUnlock.availability, .active)
        XCTAssertEqual(firstUnlock.currentValue, 1)
        XCTAssertEqual(firstUnlock.targetValue, 1)
        XCTAssertTrue(firstUnlock.isUnlocked)

        let leafExpert = try XCTUnwrap(
            collection.items.first { $0.badgeID == badgeID("leaf-expert") }
        )
        XCTAssertEqual(leafExpert.category, .knowledgeExpert)
        XCTAssertEqual(leafExpert.currentValue, 1)
        XCTAssertEqual(leafExpert.targetValue, 5)
        XCTAssertFalse(leafExpert.isUnlocked)

        let pending = try XCTUnwrap(
            collection.items.first { $0.badgeID == badgeID("first-knowledge-import") }
        )
        XCTAssertEqual(pending.availability, .awaitingEventContract)
    }

    func testExactEventReplayIsIgnoredWithoutRepeatingProgressOrUnlock() async throws {
        let publisher = InMemoryBadgeEventPublisher()
        let service = try BadgeService(publisher: publisher)
        let event = knowledgeEvent(
            plant: "ginkgo",
            unit: "ginkgo.leaf"
        )

        let first = try await service.handle(event)
        let replay = try await service.handle(event)
        let summary = try await service.badgeSummary(for: studentID)
        let published = await publisher.publishedBadgeUnlockedEvents()

        XCTAssertEqual(first, .applied)
        XCTAssertEqual(replay, .duplicateIgnored)
        XCTAssertEqual(summary.earnedCount, 1)
        XCTAssertEqual(summary.earnedBadges.map(\.badgeID), [badgeID("first-codex-unlock")])
        XCTAssertEqual(published.count, 1)
        XCTAssertEqual(published.first?.causationEventID, event.eventID)
    }

    func testSameKnowledgeUnitWithDifferentEventIDsDoesNotDoubleCount() async throws {
        let unitA = knowledgeUnitID("ginkgo.leaf")
        let unitB = knowledgeUnitID("camphor.leaf")
        let expert = BadgeDefinition(
            id: badgeID("test-expert"),
            displayName: "测试达人",
            summary: "掌握两个知识单元。",
            system: .knowledgeExpert,
            targetValue: 2,
            rule: .knowledgeUnits(eligibleUnitIDs: [unitA, unitB])
        )
        let catalog = BadgeCatalog(version: 1, definitions: [expert])
        let publisher = InMemoryBadgeEventPublisher()
        let service = try BadgeService(catalog: catalog, publisher: publisher)

        let first = try await service.handle(
            knowledgeEvent(plant: "ginkgo", unit: "ginkgo.leaf")
        )
        let logicalDuplicate = try await service.handle(
            knowledgeEvent(plant: "ginkgo", unit: "ginkgo.leaf")
        )
        let beforeSecondUnit = try await service.badgeSummary(for: studentID)

        XCTAssertEqual(first, .applied)
        XCTAssertEqual(logicalDuplicate, .applied)
        XCTAssertEqual(beforeSecondUnit.earnedCount, 0)

        let secondUnit = try await service.handle(
            knowledgeEvent(plant: "camphor", unit: "camphor.leaf")
        )
        XCTAssertEqual(secondUnit, .applied)
        let summary = try await service.badgeSummary(for: studentID)
        XCTAssertEqual(summary.earnedBadges.map(\.badgeID), [badgeID("test-expert")])
    }

    func testOneKnowledgeUnitCanContributeToMultipleCategories() async throws {
        let sharedUnit = knowledgeUnitID("camphor.leaf")
        let catalog = BadgeCatalog(
            version: 1,
            definitions: [
                BadgeDefinition(
                    id: badgeID("leaf-category"),
                    displayName: "叶片分类",
                    summary: "测试分类。",
                    system: .knowledgeExpert,
                    targetValue: 1,
                    rule: .knowledgeUnits(eligibleUnitIDs: [sharedUnit])
                ),
                BadgeDefinition(
                    id: badgeID("evergreen-category"),
                    displayName: "常绿分类",
                    summary: "测试分类。",
                    system: .knowledgeExpert,
                    targetValue: 1,
                    rule: .knowledgeUnits(eligibleUnitIDs: [sharedUnit])
                ),
            ]
        )
        let publisher = InMemoryBadgeEventPublisher()
        let service = try BadgeService(catalog: catalog, publisher: publisher)

        _ = try await service.handle(
            knowledgeEvent(plant: "camphor", unit: "camphor.leaf")
        )
        let summary = try await service.badgeSummary(for: studentID)

        XCTAssertEqual(
            Set(summary.earnedBadges.map(\.badgeID)),
            [badgeID("leaf-category"), badgeID("evergreen-category")]
        )
        let published = await publisher.publishedBadgeUnlockedEvents()
        XCTAssertEqual(published.count, 2)
    }

    func testGardenAndLevelHandlersUnlockSupportedMilestones() async throws {
        let publisher = InMemoryBadgeEventPublisher()
        let service = try BadgeService(publisher: publisher)
        let plantID = plantID("ginkgo")
        let instanceID = GardenPlantInstanceID()
        let pointTransactionID = PointTransactionID()

        let placed = GardenPlantPlaced(
            studentID: studentID,
            plantID: plantID,
            gardenPlantInstanceID: instanceID,
            plotID: GardenPlotID(),
            pointTransactionID: pointTransactionID,
            occurredAt: occurredAt
        )
        let cultivated = GardenPlantCultivated(
            studentID: studentID,
            plantID: plantID,
            gardenPlantInstanceID: instanceID,
            previousGrowthStage: 0,
            currentGrowthStage: 1,
            pointTransactionID: pointTransactionID,
            occurredAt: occurredAt.addingTimeInterval(1)
        )
        let level = StudentLevelIncreased(
            studentID: studentID,
            previousLevel: StudentLevel(rawValue: 1)!,
            currentLevel: StudentLevel(rawValue: 2)!,
            levelUpPointTransactionID: PointTransactionID(),
            occurredAt: occurredAt.addingTimeInterval(2)
        )

        let placedOutcome = try await service.handle(placed)
        let cultivatedOutcome = try await service.handle(cultivated)
        let levelOutcome = try await service.handle(level)
        XCTAssertEqual(placedOutcome, .applied)
        XCTAssertEqual(cultivatedOutcome, .applied)
        XCTAssertEqual(levelOutcome, .applied)

        let earnedIDs = Set(
            try await service.badgeSummary(for: studentID).earnedBadges.map(\.badgeID)
        )
        XCTAssertTrue(earnedIDs.contains(badgeID("first-garden-plant")))
        XCTAssertTrue(earnedIDs.contains(badgeID("first-garden-cultivation")))
        XCTAssertTrue(earnedIDs.contains(badgeID("level-two")))
    }

    func testProcessedEventIDsSurviveServiceRecreation() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let stateURL = directory.appendingPathComponent("badges.json")
        defer { try? FileManager.default.removeItem(at: directory) }

        let publisher = InMemoryBadgeEventPublisher()
        let event = knowledgeEvent(plant: "ginkgo", unit: "ginkgo.leaf")
        let firstService = try BadgeService(
            persistenceURL: stateURL,
            publisher: publisher
        )
        let firstOutcome = try await firstService.handle(event)
        XCTAssertEqual(firstOutcome, .applied)

        let restoredService = try BadgeService(
            persistenceURL: stateURL,
            publisher: publisher
        )
        let restoredOutcome = try await restoredService.handle(event)
        let restoredSummary = try await restoredService.badgeSummary(for: studentID)
        XCTAssertEqual(restoredOutcome, .duplicateIgnored)
        XCTAssertEqual(restoredSummary.earnedCount, 1)
    }

    func testPublisherFailureLeavesDurableOutboxForExplicitRetry() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let stateURL = directory.appendingPathComponent("badges.json")
        defer { try? FileManager.default.removeItem(at: directory) }

        let publisher = InMemoryBadgeEventPublisher(failuresRemaining: 1)
        let service = try BadgeService(
            persistenceURL: stateURL,
            publisher: publisher
        )
        let event = knowledgeEvent(plant: "ginkgo", unit: "ginkgo.leaf")

        do {
            _ = try await service.handle(event)
            XCTFail("Expected injected publication failure.")
        } catch let failure as ContractFailure {
            XCTAssertEqual(failure.code, .unavailable)
            XCTAssertTrue(failure.isRetryable)
        }

        let replayOutcome = try await service.handle(event)
        let persistedSummary = try await service.badgeSummary(for: studentID)
        XCTAssertEqual(replayOutcome, .duplicateIgnored)
        XCTAssertEqual(persistedSummary.earnedCount, 1)

        try await service.publishPendingEvents()
        let events = await publisher.publishedBadgeUnlockedEvents()
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.causationEventID, event.eventID)
    }

    func testPendingOutboxSurvivesRestartAndKeepsOutgoingEventID() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let stateURL = directory.appendingPathComponent("badges.json")
        defer { try? FileManager.default.removeItem(at: directory) }

        let event = knowledgeEvent(plant: "ginkgo", unit: "ginkgo.leaf")
        do {
            let failingPublisher = InMemoryBadgeEventPublisher(failuresRemaining: 1)
            let firstService = try BadgeService(
                persistenceURL: stateURL,
                publisher: failingPublisher
            )

            do {
                _ = try await firstService.handle(event)
                XCTFail("Expected injected publication failure.")
            } catch let failure as ContractFailure {
                XCTAssertEqual(failure.code, .unavailable)
            }
        }

        let persistedBeforeRetry = try decodeState(at: stateURL)
        let pendingEvent = try XCTUnwrap(
            persistedBeforeRetry.pendingBadgeUnlockedEvents.first
        )

        let retryPublisher = InMemoryBadgeEventPublisher()
        let restoredService = try BadgeService(
            persistenceURL: stateURL,
            publisher: retryPublisher
        )
        try await restoredService.publishPendingEvents()

        let published = await retryPublisher.publishedBadgeUnlockedEvents()
        XCTAssertEqual(published.map(\.eventID), [pendingEvent.eventID])
        XCTAssertEqual(published.first?.causationEventID, event.eventID)
        XCTAssertTrue(
            try decodeState(at: stateURL).pendingBadgeUnlockedEvents.isEmpty
        )
    }

    func testUnlockAndOutboxArePersistedBeforePublication() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let stateURL = directory.appendingPathComponent("badges.json")
        defer { try? FileManager.default.removeItem(at: directory) }

        let publisher = PersistedStateInspectingPublisher(stateURL: stateURL)
        let service = try BadgeService(
            persistenceURL: stateURL,
            publisher: publisher
        )

        _ = try await service.handle(
            knowledgeEvent(plant: "ginkgo", unit: "ginkgo.leaf")
        )

        let observations = await publisher.observations()
        let observation = try XCTUnwrap(observations.first)
        XCTAssertEqual(observation.unlockCount, 1)
        XCTAssertEqual(observation.pendingOutboxCount, 1)
        XCTAssertTrue(observation.sourceEventWasProcessed)
    }

    func testStudentProgressAndUnlocksRemainIsolated() async throws {
        let secondStudentID = StudentID(
            UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        )
        let publisher = InMemoryBadgeEventPublisher()
        let service = try BadgeService(publisher: publisher)

        _ = try await service.handle(
            knowledgeEvent(plant: "ginkgo", unit: "ginkgo.leaf")
        )
        _ = try await service.handle(
            KnowledgeUnitUnlocked(
                studentID: secondStudentID,
                plantID: plantID("camphor"),
                knowledgeUnitID: knowledgeUnitID("camphor.leaf"),
                occurredAt: occurredAt
            )
        )

        let firstSummary = try await service.badgeSummary(for: studentID)
        let secondSummary = try await service.badgeSummary(for: secondStudentID)
        XCTAssertEqual(firstSummary.earnedCount, 1)
        XCTAssertEqual(secondSummary.earnedCount, 1)
        XCTAssertEqual(firstSummary.studentID, studentID)
        XCTAssertEqual(secondSummary.studentID, secondStudentID)
    }

    func testUnsupportedSchemaDoesNotConsumeEventID() async throws {
        let publisher = InMemoryBadgeEventPublisher()
        let service = try BadgeService(publisher: publisher)
        let eventID = DomainEventID()
        let unsupported = KnowledgeUnitUnlocked(
            eventID: eventID,
            studentID: studentID,
            plantID: plantID("ginkgo"),
            knowledgeUnitID: knowledgeUnitID("ginkgo.leaf"),
            occurredAt: occurredAt,
            schemaVersion: 99
        )

        do {
            _ = try await service.handle(unsupported)
            XCTFail("Expected unsupported schema failure.")
        } catch let failure as ContractFailure {
            XCTAssertEqual(failure.code, .unsupportedSchemaVersion)
        }

        let supported = KnowledgeUnitUnlocked(
            eventID: eventID,
            studentID: studentID,
            plantID: plantID("ginkgo"),
            knowledgeUnitID: knowledgeUnitID("ginkgo.leaf"),
            occurredAt: occurredAt
        )
        let supportedOutcome = try await service.handle(supported)
        XCTAssertEqual(supportedOutcome, .applied)
    }

    func testConcurrentReplayCreatesOneUnlockRecord() async throws {
        let publisher = InMemoryBadgeEventPublisher()
        let service = try BadgeService(publisher: publisher)
        let event = knowledgeEvent(plant: "ginkgo", unit: "ginkgo.leaf")

        async let first = service.handle(event)
        async let second = service.handle(event)
        let outcomes = try await (first, second)
        let summary = try await service.badgeSummary(for: studentID)

        XCTAssertEqual(
            Set([outcomes.0, outcomes.1]),
            [.applied, .duplicateIgnored]
        )
        XCTAssertEqual(summary.earnedCount, 1)
    }

    func testEventIDIsDeduplicatedAcrossStudents() async throws {
        let publisher = InMemoryBadgeEventPublisher()
        let service = try BadgeService(publisher: publisher)
        let eventID = DomainEventID()
        let first = KnowledgeUnitUnlocked(
            eventID: eventID,
            studentID: studentID,
            plantID: plantID("ginkgo"),
            knowledgeUnitID: knowledgeUnitID("ginkgo.leaf"),
            occurredAt: occurredAt
        )
        let anotherStudent = StudentID(
            UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        )
        let conflictingReplay = KnowledgeUnitUnlocked(
            eventID: eventID,
            studentID: anotherStudent,
            plantID: plantID("camphor"),
            knowledgeUnitID: knowledgeUnitID("camphor.leaf"),
            occurredAt: occurredAt
        )

        let firstOutcome = try await service.handle(first)
        let replayOutcome = try await service.handle(conflictingReplay)
        let otherSummary = try await service.badgeSummary(for: anotherStudent)

        XCTAssertEqual(firstOutcome, .applied)
        XCTAssertEqual(replayOutcome, .duplicateIgnored)
        XCTAssertEqual(otherSummary.earnedCount, 0)
    }

    func testClassicCatalogPreservesAllTwelveStableIDs() {
        let classicDefinitions = BadgeCatalog.standard.definitions
            .filter { $0.origin == .classic }
        let classicIDs = Set(classicDefinitions.map(\.id))

        XCTAssertEqual(
            classicIDs,
            Set([
                "first-evidence",
                "leaf-detective",
                "control-observer",
                "season-keeper",
                "detail-finder",
                "first-walk",
                "evidence-chain",
                "returning-witness",
                "case-starter",
                "case-collector",
                "feature-learner",
                "campus-naturalist",
            ].map(badgeID))
        )
        XCTAssertTrue(
            classicDefinitions.allSatisfy {
                $0.system == .milestone && $0.rule == .pendingContract
            }
        )

        let stableContent = Dictionary(
            uniqueKeysWithValues: classicDefinitions.map {
                ($0.id.rawValue, [$0.displayName, $0.summary, $0.artworkKey ?? ""])
            }
        )
        XCTAssertEqual(
            stableContent,
            [
                "first-evidence": ["第一份证据", "认真收集第一条现场观察，而不是直接猜答案。", "camera.macro"],
                "leaf-detective": ["叶片侦探", "完成“叶缘失踪案”，形成第一条完整证据链。", "leaf.fill"],
                "control-observer": ["对照观察", "不只观察异常对象，还找到一片完整叶作为对照。", "square.on.square"],
                "season-keeper": ["季节记录者", "重访同一株植物，记录它在不同时间的变化。", "calendar.badge.clock"],
                "detail-finder": ["细节发现者", "累计收集 12 条有效证据，练习从细节建立判断。", "eye.fill"],
                "first-walk": ["走近自然", "第一次把手机带到植物身边，留下自己的观察记录。", "figure.walk"],
                "evidence-chain": ["证据连线", "把零散的叶形、叶缘和叶脉观察连成一条证据链。", "link"],
                "returning-witness": ["回到原地", "再次走到同一株植物身边，看看它有没有新的变化。", "arrow.clockwise"],
                "case-starter": ["接下第一案", "完成第一份调查档案，把观察变成可以回看的故事。", "flag.fill"],
                "case-collector": ["校园线索网", "完成 5 份调查档案，逐渐熟悉校园里的植物线索。", "point.3.connected.trianglepath.dotted"],
                "feature-learner": ["特征记忆家", "累计记录 8 条有效证据，把观察方法真正记在手账里。", "brain.head.profile"],
                "campus-naturalist": ["校园博物家", "完成 3 个案件并解锁 8 种校园植物档案。", "books.vertical.fill"],
            ]
        )
    }

    func testPage23AlbumContainsExactly33OrderedBadgesAndKeepsUnsupportedRulesLocked() async throws {
        let service = try BadgeService(publisher: InMemoryBadgeEventPublisher())
        let album = try await service.badgeCollection(for: studentID).items
            .filter { $0.category == .album }

        XCTAssertEqual(album.count, 33)
        XCTAssertEqual(album.map(\.badgeID.rawValue), (1...33).map { String(format: "album-%02d", $0) })
        XCTAssertEqual(album.first?.displayName, "第一位朋友")
        XCTAssertEqual(album.last?.displayName, "花园整理师")
        XCTAssertEqual(album.first?.artworkKey, "V6Badge01")
        XCTAssertEqual(album.first?.availability, .awaitingEventContract)
        XCTAssertEqual(album[2].availability, .active)
        XCTAssertEqual(album[4].availability, .active)
        XCTAssertEqual(album[5].availability, .active)
        XCTAssertEqual(album[23].availability, .active)
    }

    func testPage23GardenAndRevisitBadgesUnlockOnlyAfterTheirOwnEvents() async throws {
        let publisher = InMemoryBadgeEventPublisher()
        let service = try BadgeService(publisher: publisher)
        let instanceID = GardenPlantInstanceID()
        let plotID = GardenPlotID()

        _ = try await service.handle(GardenPlantPlaced(
            studentID: studentID, plantID: plantID("ginkgo"),
            gardenPlantInstanceID: instanceID, plotID: plotID,
            pointTransactionID: nil, occurredAt: occurredAt
        ))
        var album = try await service.badgeCollection(for: studentID).items
            .filter { $0.category == .album }
        XCTAssertTrue(album[2].isUnlocked)
        XCTAssertFalse(album[5].isUnlocked)

        _ = try await service.handle(GardenPlantCultivated(
            studentID: studentID, plantID: plantID("ginkgo"),
            gardenPlantInstanceID: instanceID, previousGrowthStage: 0,
            currentGrowthStage: 1, pointTransactionID: nil, occurredAt: occurredAt
        ))
        album = try await service.badgeCollection(for: studentID).items
            .filter { $0.category == .album }
        XCTAssertFalse(album[5].isUnlocked)
        XCTAssertEqual(album[23].currentValue, 1)

        _ = try await service.handle(GardenPlantCultivated(
            studentID: studentID, plantID: plantID("ginkgo"),
            gardenPlantInstanceID: instanceID, previousGrowthStage: 1,
            currentGrowthStage: 4, pointTransactionID: nil, occurredAt: occurredAt
        ))
        album = try await service.badgeCollection(for: studentID).items
            .filter { $0.category == .album }
        XCTAssertTrue(album[5].isUnlocked)
        XCTAssertTrue(album[23].isUnlocked)

        let revisit = PlantRevisitCompleted(
            eventID: DomainEventID(), studentID: studentID,
            plantID: plantID("ginkgo"), observationID: "second",
            previousObservationID: "first", subjectID: "tree-1",
            occurredAt: occurredAt
        )
        let firstOutcome = try await service.handle(revisit)
        let replayOutcome = try await service.handle(revisit)
        XCTAssertEqual(firstOutcome, .applied)
        XCTAssertEqual(replayOutcome, .duplicateIgnored)
        album = try await service.badgeCollection(for: studentID).items
            .filter { $0.category == .album }
        XCTAssertTrue(album[4].isUnlocked)
        XCTAssertFalse(album[0].isUnlocked)
    }

    func testLegacyFirstPlantUnlockMigratesIntoAlbumWithoutDroppingOldRecord() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("badges.json")
        var persisted = BadgeModuleState()
        persisted.students = [StudentBadgeState(
            studentID: studentID,
            unlockRecords: [BadgeUnlockRecord(
                badgeID: badgeID("first-garden-plant"),
                displayName: "第一株新芽",
                summary: "第一次种下植物",
                artworkKey: "sprout.fill",
                catalogVersion: 1,
                unlockedAt: occurredAt,
                sourceEventID: DomainEventID()
            )],
            updatedAt: occurredAt
        )]
        try JSONEncoder().encode(persisted).write(to: url)

        let service = try BadgeService(
            persistenceURL: url,
            publisher: InMemoryBadgeEventPublisher()
        )
        let summary = try await service.badgeSummary(for: studentID)
        let collection = try await service.badgeCollection(for: studentID)
        let saved = try decodeState(at: url)

        XCTAssertEqual(summary.earnedCount, 2)
        XCTAssertEqual(collection.items.first { $0.badgeID == badgeID("album-03") }?.isUnlocked, true)
        XCTAssertEqual(saved.students[0].unlockRecords.count, 2)
        XCTAssertEqual(saved.students[0].unlockRecords[0].badgeID, badgeID("first-garden-plant"))
    }

    private func knowledgeEvent(
        plant: String,
        unit: String
    ) -> KnowledgeUnitUnlocked {
        KnowledgeUnitUnlocked(
            studentID: studentID,
            plantID: plantID(plant),
            knowledgeUnitID: knowledgeUnitID(unit),
            occurredAt: occurredAt
        )
    }

    private func badgeID(_ rawValue: String) -> BadgeID {
        BadgeID(rawValue: rawValue)!
    }

    private func plantID(_ rawValue: String) -> PlantID {
        PlantID(rawValue: rawValue)!
    }

    private func knowledgeUnitID(_ rawValue: String) -> KnowledgeUnitID {
        KnowledgeUnitID(rawValue: rawValue)!
    }

    private func decodeState(at url: URL) throws -> BadgeModuleState {
        try JSONDecoder().decode(
            BadgeModuleState.self,
            from: Data(contentsOf: url)
        )
    }
}

private actor PersistedStateInspectingPublisher: DomainEventPublishing {
    struct Observation: Sendable {
        let unlockCount: Int
        let pendingOutboxCount: Int
        let sourceEventWasProcessed: Bool
    }

    private let stateURL: URL
    private var recordedObservations: [Observation] = []

    init(stateURL: URL) {
        self.stateURL = stateURL
    }

    func publish<Event: DomainEvent>(_ event: Event) async throws {
        guard let badgeUnlocked = event as? BadgeUnlocked else { return }
        let state = try JSONDecoder().decode(
            BadgeModuleState.self,
            from: Data(contentsOf: stateURL)
        )
        recordedObservations.append(
            Observation(
                unlockCount: state.students.reduce(0) {
                    $0 + $1.unlockRecords.count
                },
                pendingOutboxCount: state.pendingBadgeUnlockedEvents.count,
                sourceEventWasProcessed: badgeUnlocked.causationEventID.map {
                    state.processedEventIDs.contains($0)
                } ?? false
            )
        )
    }

    func observations() -> [Observation] {
        recordedObservations
    }
}
