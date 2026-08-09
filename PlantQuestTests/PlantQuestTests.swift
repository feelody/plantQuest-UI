//
//  PlantQuestTests.swift
//  PlantQuestTests
//
//  Created by Xie on 2026/7/23.
//

import Foundation
import SwiftData
import Testing
import UIKit
@testable import PlantQuest

@MainActor
struct PlantQuestTests {
    private let quest = SampleContent.flagshipQuest

    @Test func investigationAdvancesOnlyAfterEveryEvidenceItem() {
        var session = QuestSession(questID: quest.id)

        session.begin()
        #expect(session.stage == .locating)
        session.enterInvestigation()

        for evidence in quest.evidence.dropLast() {
            session.collect(evidence, totalEvidence: quest.evidence.count)
            #expect(session.stage == .investigating)
        }

        session.collect(quest.evidence.last!, totalEvidence: quest.evidence.count)
        #expect(session.stage == .reviewingEvidence)
        #expect(session.collectedEvidenceIDs.count == quest.evidence.count)
    }

    @Test func plantRecognitionRequiresAChosenCandidateAndObservableTraits() {
        var session = QuestSession(questID: quest.id)
        session.stage = .plantRecognition
        session.finishPlantRecognition()
        #expect(session.stage == .plantRecognition)

        let plant = SampleContent.plants.first {
            $0.id == quest.recommendedHostPlantID
        }!
        session.selectHostPlant(plant.id)
        session.recordPlantTrait(.leafShape, observation: plant.leafShape)
        session.recordPlantTrait(.leafMargin, observation: plant.leafMargin)
        session.recordPlantTrait(.leafArrangement, observation: plant.leafArrangement)
        session.recordPlantTrait(.leafVein, observation: plant.leafVein)

        #expect(session.isPlantRecognitionReady())
        session.finishPlantRecognition()
        #expect(session.stage == .investigating)
        #expect(session.plantRecognitionCompleted)
    }

    @Test func adaptiveIdentificationStopsWhenOneObservationSeparatesTheCandidate() {
        let candidates = Array(SampleContent.plants.prefix(4))
        let plant = candidates[0]
        let identification = AdaptivePlantIdentification(
            candidates: candidates,
            observations: [
                PlantRecognitionTrait.leafShape.rawValue: plant.leafShape
            ],
            selectedPlantID: plant.id
        )

        #expect(identification.viableCandidates.map(\.id) == [plant.id])
        #expect(identification.canConfirmSelection)
        #expect(identification.observedTraits == [.leafShape])
    }

    @Test func adaptiveIdentificationChoosesAnotherDiscriminatingTraitAfterObservation() throws {
        let candidates = Array(SampleContent.plants.prefix(4))
        let first = AdaptivePlantIdentification(
            candidates: candidates,
            observations: [:],
            selectedPlantID: candidates[0].id
        )
        let firstTrait = try #require(first.nextTrait)
        let observation = firstTrait.value(for: candidates[0])
        let next = AdaptivePlantIdentification(
            candidates: candidates,
            observations: [firstTrait.rawValue: observation],
            selectedPlantID: candidates[0].id
        )

        #expect(next.nextTrait != firstTrait)
    }

    @Test func adaptiveIdentificationBlocksAConflictingHypothesis() {
        let candidates = Array(SampleContent.plants.prefix(4))
        let selected = candidates[0]
        let conflictingValue = PlantRecognitionTrait.leafShape.value(for: candidates[1])
        let identification = AdaptivePlantIdentification(
            candidates: candidates,
            observations: [
                PlantRecognitionTrait.leafShape.rawValue: conflictingValue
            ],
            selectedPlantID: selected.id
        )

        #expect(!identification.canConfirmSelection)
        #expect(identification.selectedMatch?.conflictingTraits == 1)
        #expect(identification.conflictingTraits(for: selected) == [.leafShape])
    }

    @Test func evidenceReviewPersistsTheStudentObservationForReasoning() {
        var session = QuestSession(questID: quest.id)
        let evidence = quest.evidence[0]

        #expect(session.evidenceObservation(for: evidence.id) == nil)
        session.recordEvidenceObservation(
            evidenceID: evidence.id,
            observation: "缺口边缘呈平滑弧形"
        )

        #expect(
            session.evidenceObservation(for: evidence.id)
                == "缺口边缘呈平滑弧形"
        )
    }

    @Test func legacyQuestSessionWithoutNewObservationFieldsStillDecodes() throws {
        let data = Data(
            """
            {
              "questID": "case-leaf-edge",
              "stage": "investigating",
              "evidenceIndex": 1,
              "collectedEvidenceIDs": ["edge"]
            }
            """.utf8
        )

        let session = try JSONDecoder().decode(QuestSession.self, from: data)
        #expect(session.stage == .investigating)
        #expect(session.evidenceIndex == 1)
        #expect(session.collectedEvidenceIDs == Set(["edge"]))
        #expect(session.evidenceObservations.isEmpty)
        #expect(session.plantTraitObservations.isEmpty)
        #expect(!session.usesPresetMedia)
    }

    @Test func freePlantObservationPersistsWithoutBecomingACompletedQuest() throws {
        let suiteName = "PlantQuestFreeObservation.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = AppState(defaults: defaults)
        let photoURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("plant-observation-\(UUID().uuidString).jpg")
        try Data([0x01, 0x02]).write(to: photoURL)
        defer { try? FileManager.default.removeItem(at: photoURL) }
        let record = PlantObservationRecord(
            id: "observation-1",
            createdAt: Date(timeIntervalSince1970: 1234),
            source: .augmentedReality,
            hypothesisPlantID: "chinese-elm",
            traitObservations: [
                PlantRecognitionTrait.leafShape.rawValue: "卵形至椭圆形",
                PlantRecognitionTrait.leafMargin.rawValue: "锯齿缘"
            ],
            note: "叶片背面比正面浅。",
            locationName: "图书馆花园",
            photoPath: photoURL.path,
            observationLens: .surface
        )

        state.savePlantObservation(record)
        let restored = AppState(defaults: defaults)

        #expect(restored.plantObservations == [record])
        #expect(restored.plantSubjects.count == 1)
        #expect(restored.plantSubjects[0].plantID == "chinese-elm")
        #expect(restored.hasDiscoveredPlant("chinese-elm"))
        #expect(restored.completedQuestCount == 0)

        restored.deletePlantObservation(id: record.id)
        #expect(AppState(defaults: defaults).plantObservations.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: photoURL.path))
    }

    @Test func legacyProgressWithoutFreeObservationsStillDecodes() throws {
        let data = Data(
            """
            {
              "schemaVersion": 1,
              "acceptedQuestIDs": [],
              "completedQuestIDs": []
            }
            """.utf8
        )

        let snapshot = try JSONDecoder().decode(ProgressSnapshot.self, from: data)
        #expect(snapshot.plantObservations.isEmpty)
        #expect(snapshot.plantSubjects.isEmpty)
    }

    @Test func observationSeasonUsesCalendarMonthBoundaries() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        func date(month: Int) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: month, day: 15))!
        }

        #expect(ObservationSeason(date: date(month: 3), calendar: calendar) == .spring)
        #expect(ObservationSeason(date: date(month: 6), calendar: calendar) == .summer)
        #expect(ObservationSeason(date: date(month: 9), calendar: calendar) == .autumn)
        #expect(ObservationSeason(date: date(month: 12), calendar: calendar) == .winter)
        #expect(ObservationSeason(date: date(month: 2), calendar: calendar) == .winter)
    }

    @Test func freeObservationRevisitsFormOneChronologicalSeasonalSeries() {
        let persistence = MemoryProgressPersistence()
        let state = AppState(persistence: persistence)
        let spring = PlantObservationRecord(
            id: "spring-visit",
            createdAt: Date(timeIntervalSince1970: 1_744_502_400),
            source: .notesOnly,
            hypothesisPlantID: "chinese-elm",
            traitObservations: [:],
            note: "嫩叶",
            locationName: "图书馆花园",
            photoPath: nil,
            seriesID: "elm-series",
            phenologyMarkers: [.newLeaf]
        )
        let autumn = PlantObservationRecord(
            id: "autumn-visit",
            createdAt: Date(timeIntervalSince1970: 1_760_486_400),
            source: .notesOnly,
            hypothesisPlantID: "chinese-elm",
            traitObservations: [:],
            note: "叶色变化",
            locationName: "图书馆花园",
            photoPath: nil,
            revisitOfID: spring.id,
            seriesID: "elm-series",
            phenologyMarkers: [.changingLeaf]
        )

        state.savePlantObservation(spring)
        state.savePlantObservation(autumn)

        #expect(state.plantObservationSeries.count == 1)
        #expect(state.plantObservationSeries[0].latest.id == autumn.id)
        #expect(state.seasonalRevisitCount == 1)
        #expect(
            state.observationTimeline(containing: autumn).map(\.id)
                == [spring.id, autumn.id]
        )
    }

    @Test func sameSeasonAllowsUnlimitedVisitsToOnePlantSubject() {
        let persistence = MemoryProgressPersistence()
        let state = AppState(persistence: persistence)
        let dates = [1_744_502_400.0, 1_745_366_400.0, 1_746_230_400.0]

        for (index, timestamp) in dates.enumerated() {
            state.savePlantObservation(
                PlantObservationRecord(
                    id: "spring-\(index)",
                    createdAt: Date(timeIntervalSince1970: timestamp),
                    source: .notesOnly,
                    hypothesisPlantID: "chinese-elm",
                    traitObservations: [:],
                    note: "第\(index + 1)次",
                    locationName: "图书馆花园",
                    photoPath: nil,
                    revisitOfID: index == 0 ? nil : "spring-\(index - 1)",
                    seriesID: "elm-subject",
                    phenologyMarkers: [.newLeaf],
                    subjectID: "elm-subject",
                    findings: index == 1 ? [.leafDamage] : [.noVisibleChange]
                )
            )
        }

        #expect(state.plantObservationSeries.count == 1)
        #expect(state.plantObservationSeries[0].observations.count == 3)
        #expect(state.plantObservationSeries[0].subject.id == "elm-subject")
        #expect(state.seasonalRevisitCount == 0)
        #expect(state.plantObservationSeries[0].latest.recordedFindings == [.noVisibleChange])
    }

    @Test func legacyObservationRecordWithoutSeasonFieldsStillDecodes() throws {
        let data = Data(
            """
            {
              "id": "legacy-observation",
              "createdAt": 0,
              "source": "notesOnly",
              "hypothesisPlantID": "chinese-elm",
              "traitObservations": {},
              "note": "旧记录",
              "locationName": "校园内",
              "photoPath": null,
              "observationLens": null,
              "revisitOfID": null
            }
            """.utf8
        )

        let record = try JSONDecoder().decode(PlantObservationRecord.self, from: data)
        #expect(record.seriesID == nil)
        #expect(record.phenologyMarkers == nil)
        #expect(record.recordedPhenologyMarkers.isEmpty)
        #expect(record.subjectID == nil)
        #expect(record.recordedFindings.isEmpty)
    }

    @Test func presetMediaChoiceSurvivesQuestResume() throws {
        var session = QuestSession(questID: quest.id)
        session.usesPresetMedia = true
        session.enterPlantRecognition(mode: .augmentedReality)

        let restored = try JSONDecoder().decode(
            QuestSession.self,
            from: JSONEncoder().encode(session)
        )

        #expect(restored.usesPresetMedia)
        #expect(restored.investigationMode == .augmentedReality)
        #expect(restored.stage == .plantRecognition)
    }

    @Test func conclusionRequiresASelectedHypothesis() {
        var session = QuestSession(questID: quest.id)
        session.stage = .reasoning

        session.conclude()
        #expect(session.stage == .reasoning)

        session.selectSuspect(quest.suspects[2])
        session.setDisposition(.retained, for: quest.suspects[2].id)
        session.conclude()
        #expect(session.stage == .spatialConclusion)

        session.finishSpatialConclusion()
        #expect(session.stage == .conclusion)
    }

    @Test func excludingASuspectRemainsReversible() {
        let suspect = quest.suspects[0]
        var session = QuestSession(questID: quest.id)
        session.selectSuspect(suspect)

        session.setDisposition(.excluded, for: suspect.id)
        #expect(session.disposition(for: suspect.id) == .excluded)
        #expect(session.selectedSuspectID == suspect.id)

        session.setDisposition(.needsMoreEvidence, for: suspect.id)
        #expect(session.disposition(for: suspect.id) == .needsMoreEvidence)

        session.setDisposition(.retained, for: suspect.id)
        #expect(session.disposition(for: suspect.id) == .retained)
        #expect(session.selectedSuspectID == suspect.id)
    }

    @Test func investigationCanMoveBackwardWithoutLosingEvidenceOrReasoning() {
        let evidence = quest.evidence[0]
        let suspect = quest.suspects[0]
        var session = QuestSession(questID: quest.id)
        session.stage = .spatialConclusion
        session.collect(
            evidence,
            photoPath: "/tmp/edge.jpg",
            totalEvidence: quest.evidence.count
        )
        session.selectSuspect(suspect)
        session.setDisposition(.retained, for: suspect.id)
        session.assess(
            evidenceID: evidence.id,
            suspectID: suspect.id,
            as: .supports
        )
        session.stage = .spatialConclusion

        let didReturn = session.returnToPreviousStage()
        #expect(didReturn)
        #expect(session.stage == .reasoning)
        #expect(session.collectedEvidenceIDs.contains(evidence.id))
        #expect(session.evidencePhotoPaths[evidence.id] == "/tmp/edge.jpg")
        #expect(session.selectedSuspectID == suspect.id)
        #expect(
            session.assessment(evidenceID: evidence.id, suspectID: suspect.id)
                == .supports
        )
    }

    @Test func terminalAndInitialQuestStagesCannotMoveBackward() {
        var initial = QuestSession(questID: quest.id)
        let initialDidReturn = initial.returnToPreviousStage()
        #expect(!initialDidReturn)
        #expect(initial.stage == .briefing)

        var completed = QuestSession(questID: quest.id)
        completed.complete()
        let completedDidReturn = completed.returnToPreviousStage()
        #expect(!completedDidReturn)
        #expect(completed.stage == .completed)
    }

    @Test func preservingAQuestSessionKeepsItWhenANewSessionIsSaved() {
        let suiteName = "PlantQuestPreservedSessions.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = AppState(defaults: defaults)
        var previousSession = QuestSession(questID: quest.id)
        previousSession.begin()
        state.saveActiveSession(previousSession)
        state.preserveActiveSession(for: quest.id)

        var newSession = QuestSession(questID: quest.id)
        newSession.begin()
        newSession.enterInvestigation(mode: .demo)
        state.saveActiveSession(newSession)

        let restored = AppState(defaults: defaults)
        #expect(restored.activeSession(for: quest.id) == newSession)
        #expect(restored.preservedSessions(for: quest.id).contains(previousSession))

        restored.deletePreservedSession(previousSession, for: quest.id)

        let afterDeletion = AppState(defaults: defaults)
        #expect(afterDeletion.preservedSessions(for: quest.id).isEmpty)
        #expect(afterDeletion.activeSession(for: quest.id) == newSession)
    }

    @Test func localInvestigatorProfilePersistsWithoutTouchingQuestProgress() {
        let suiteName = "PlantQuestInvestigatorProfile.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let profileStore = InvestigatorProfileStore(defaults: defaults)
        #expect(
            profileStore.createProfile(
                nickname: "  青桐  ",
                school: "春芽自然小队",
                avatar: .binoculars
            )
        )

        let restored = InvestigatorProfileStore(defaults: defaults)
        #expect(restored.isSignedIn)
        #expect(restored.profile?.nickname == "青桐")
        #expect(restored.profile?.school == "春芽自然小队")
        #expect(restored.profile?.avatar == .binoculars)

        restored.signOut()
        let signedOut = InvestigatorProfileStore(defaults: defaults)
        #expect(!signedOut.isSignedIn)
        #expect(signedOut.profile?.nickname == "青桐")
    }

    @Test func customAvatarAndExpandedDefaultsPersistLocally() {
        let suiteName = "PlantQuestCustomAvatar.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let avatarData = Data([0x01, 0x02, 0x03])

        let profileStore = InvestigatorProfileStore(defaults: defaults)
        #expect(
            profileStore.createProfile(
                nickname: "小叶",
                school: "",
                avatar: .flower,
                customAvatarData: avatarData
            )
        )

        let restored = InvestigatorProfileStore(defaults: defaults)
        #expect(restored.profile?.avatar == .flower)
        #expect(restored.profile?.customAvatarData == avatarData)
        #expect(InvestigatorProfile.Avatar.allCases.count == 10)
    }

    @Test func deletingLocalIdentityDoesNotDeleteInvestigationProgress() {
        let suiteName = "PlantQuestIdentityDeletion.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = AppState(defaults: defaults)
        state.accept(quest.id)
        let profileStore = InvestigatorProfileStore(defaults: defaults)
        profileStore.continueAsGuest()
        profileStore.deleteLocalProfile()

        #expect(profileStore.profile == nil)
        #expect(!profileStore.isSignedIn)
        #expect(AppState(defaults: defaults).hasAccepted(quest.id))
    }

    @Test func studentAndTeacherProfilesCanSwitchWithoutReplacingEachOther() {
        let suiteName = "PlantQuestRoles.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = InvestigatorProfileStore(defaults: defaults)
        #expect(store.createProfile(nickname: "青禾", school: "一中", avatar: .leaf))
        #expect(store.currentRole == .student)
        #expect(
            store.createTeacherProfile(
                displayName: "林老师",
                school: "一中",
                subject: "科学"
            )
        )
        #expect(store.currentRole == .teacher)
        #expect(store.profile?.nickname == "青禾")
        #expect(store.switchRole(to: .student))
        #expect(store.teacherProfile?.displayName == "林老师")

        let restored = InvestigatorProfileStore(defaults: defaults)
        #expect(restored.currentRole == .student)
        #expect(restored.profile?.nickname == "青禾")
        #expect(restored.teacherProfile?.displayName == "林老师")
    }

    @Test func signingOutRequiresAnExplicitSavedProfileLogin() {
        let suiteName = "PlantQuestExplicitRelogin.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = InvestigatorProfileStore(defaults: defaults)
        #expect(store.createProfile(nickname: "青禾", school: "一中", avatar: .leaf))

        store.signOut()

        #expect(!store.isSignedIn)
        #expect(store.profile?.nickname == "青禾")
        #expect(!store.switchRole(to: .student))
        #expect(!store.isSignedIn)

        store.resumeExistingProfile()
        #expect(store.isSignedIn)
        #expect(store.currentRole == .student)
    }

    @Test func classroomJoinSubmitAndReviewPersistWithoutOverwritingVersions() {
        let suiteName = "PlantQuestClassroom.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let classroom = ClassroomStore(defaults: defaults)
        let student = InvestigatorProfile(nickname: "小叶")
        let scienceClass = classroom.createClassroom(
            name: "校园自然观察班",
            teacherName: "林老师",
            code: "123456"
        )
        let assignment = classroom.publish(
            questID: quest.id,
            teacherName: "林老师",
            classroomID: scienceClass.id
        )
        #expect(classroom.assignments(for: student.id).isEmpty)
        #expect(classroom.joinClassroom(code: "12345", student: student) == .invalidCode)
        #expect(
            classroom.joinClassroom(code: "123456", student: student)
                == .joined(scienceClass)
        )
        #expect(
            classroom.joinClassroom(code: "123456", student: student)
                == .alreadyJoined(scienceClass)
        )
        #expect(classroom.assignments(for: student.id) == [assignment])

        let duplicatePublish = classroom.publish(
            questID: quest.id,
            teacherName: "林老师",
            classroomID: scienceClass.id
        )
        #expect(duplicatePublish.id == assignment.id)
        #expect(classroom.assignments.count == 1)

        let newlyPublished = classroom.publish(
            questID: SampleContent.allQuests[1].id,
            teacherName: "林老师",
            classroomID: scienceClass.id
        )
        #expect(classroom.assignments(for: student.id).contains(newlyPublished))

        var incomplete = QuestSession(questID: quest.id)
        incomplete.begin()
        #expect(classroom.submit(assignment: assignment, student: student, session: incomplete) == nil)

        var completed = QuestSession(questID: quest.id)
        completed.stage = .completed
        completed.completedAt = .now
        let first = classroom.submit(
            assignment: assignment,
            student: student,
            session: completed
        )
        #expect(first?.version == 1)

        completed.awardedExperience = 80
        let second = classroom.submit(
            assignment: assignment,
            student: student,
            session: completed
        )
        #expect(second?.version == 2)
        #expect(classroom.submissions(for: assignment.id).count == 2)

        classroom.review(
            submissionID: second!.id,
            observation: .excellent,
            evidence: .strong,
            reasoning: .developing,
            comment: "证据完整，再补充排除过程。"
        )

        let restored = ClassroomStore(defaults: defaults)
        #expect(restored.submissions(for: assignment.id).count == 2)
        #expect(
            restored.latestSubmission(
                assignmentID: assignment.id,
                studentProfileID: student.id
            )?.review?.comment == "证据完整，再补充排除过程。"
        )

        restored.leaveClassroom(
            classroomID: scienceClass.id,
            studentProfileID: student.id
        )
        #expect(restored.assignments(for: student.id).isEmpty)
        #expect(restored.submissions(for: assignment.id).count == 2)
        #expect(
            restored.joinClassroom(code: "123456", student: student)
                == .joined(scienceClass)
        )
        #expect(restored.assignments(for: student.id).count == 2)
    }

    @Test func demoClassroomSeedIsExplicitAndIdempotent() {
        let suiteName = "PlantQuestDemoClassroom.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let classroom = ClassroomStore(defaults: defaults)
        let first = classroom.seedDemoClassroom(teacherName: "林老师")
        let second = classroom.seedDemoClassroom(teacherName: "林老师")

        #expect(first.id == second.id)
        #expect(classroom.assignments.count == 1)
        #expect(classroom.participantCount(forClassroom: first.id) == 3)
        let assignment = classroom.assignments[0]
        #expect(assignment.classroomID == first.id)
        #expect(classroom.submissions(for: assignment.id).count == 3)
        #expect(
            classroom.submissions(for: assignment.id)
                .filter { $0.review != nil }.count == 2
        )
    }

    @Test func legacyTaskEnrollmentsMigrateToOneClassroomMembership() throws {
        struct LegacySnapshot: Encodable {
            let assignments: [ClassroomAssignment]
            let enrollments: [ClassroomEnrollment]
            let submissions: [ClassroomSubmission]
        }

        let suiteName = "PlantQuestLegacyClassroom.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let student = InvestigatorProfile(nickname: "小叶")
        let assignment = ClassroomAssignment(
            questID: quest.id,
            code: "654321",
            teacherName: "林老师"
        )
        let enrollment = ClassroomEnrollment(
            assignmentID: assignment.id,
            studentProfileID: student.id,
            studentAlias: student.nickname
        )
        let legacyData = try JSONEncoder().encode(
            LegacySnapshot(
                assignments: [assignment],
                enrollments: [enrollment],
                submissions: []
            )
        )
        defaults.set(legacyData, forKey: "plantQuest.classroom.snapshot.v1")

        let restored = ClassroomStore(defaults: defaults)
        #expect(restored.classrooms.count == 1)
        #expect(restored.classrooms(for: student.id).count == 1)
        #expect(restored.assignments(for: student.id).count == 1)
        #expect(restored.assignments[0].classroomID == restored.classrooms[0].id)
    }

    @Test func legacyProgressSnapshotWithoutPreservedSessionsStillDecodes() throws {
        let data = Data(
            """
            {
              "schemaVersion": 1,
              "acceptedQuestIDs": [],
              "activeSessions": {}
            }
            """.utf8
        )

        let snapshot = try JSONDecoder().decode(ProgressSnapshot.self, from: data)
        #expect(snapshot.preservedSessions.isEmpty)
        #expect(snapshot.activeSessions.isEmpty)
    }

    @Test func everyActiveQuestStageReturnsToItsImmediatePreviousStep() {
        let transitions: [(QuestStage, QuestStage)] = [
            (.locating, .briefing),
            (.plantRecognition, .locating),
            (.investigating, .plantRecognition),
            (.reviewingEvidence, .investigating),
            (.reasoning, .reviewingEvidence),
            (.spatialConclusion, .reasoning),
            (.conclusion, .spatialConclusion)
        ]

        for (current, expectedPrevious) in transitions {
            var session = QuestSession(questID: quest.id)
            session.stage = current
            let didReturn = session.returnToPreviousStage()
            #expect(didReturn)
            #expect(session.stage == expectedPrevious)
        }
    }

    @Test func questFlowTransitionDirectionMatchesStageNavigation() {
        #expect(
            QuestFlowTransitionPolicy.direction(from: .briefing, to: .locating)
                == .forward
        )
        #expect(
            QuestFlowTransitionPolicy.direction(from: .locating, to: .briefing)
                == .backward
        )
        #expect(
            QuestFlowTransitionPolicy.direction(
                from: .reviewingEvidence,
                to: .investigating
            ) == .backward
        )
        #expect(
            QuestFlowTransitionPolicy.direction(
                from: .reasoning,
                to: .spatialConclusion
            ) == .forward
        )
    }

    @Test func traceOverlayCanReachTheWholeCanvasAndScaleDefensively() {
        let canvas = CGSize(width: 390, height: 330)
        let farCorner = TraceOverlayTransformPolicy.boundedOffset(
            CGSize(width: 1_000, height: -1_000),
            in: canvas
        )

        #expect(farCorner.width == 187.2)
        #expect(farCorner.height == -158.4)
        #expect(
            TraceOverlayTransformPolicy.clampedScale(0.1)
                == TraceOverlayTransformPolicy.minimumScale
        )
        #expect(
            TraceOverlayTransformPolicy.clampedScale(9)
                == TraceOverlayTransformPolicy.maximumScale
        )
        #expect(
            TraceOverlayTransformPolicy.clampedStretch(0.1)
                == TraceOverlayTransformPolicy.minimumStretch
        )
        #expect(
            TraceOverlayTransformPolicy.clampedStretch(9)
                == TraceOverlayTransformPolicy.maximumStretch
        )
        let defaultOffset = TraceOverlayTransformPolicy.defaultOffset(in: canvas)
        #expect(abs(defaultOffset.width - 66.3) < 0.000_001)
        #expect(abs(defaultOffset.height + 75.9) < 0.000_001)
    }

    @Test func traceOverlayOnlyAcceptsTouchesNearTheVisibleContour() {
        let rect = CGRect(x: 0, y: 0, width: 220, height: 100)

        #expect(
            TraceContourHitPolicy.contains(
                CGPoint(x: 5, y: 22),
                pattern: .smoothArc,
                in: rect
            )
        )
        #expect(
            !TraceContourHitPolicy.contains(
                CGPoint(x: 110, y: 98),
                pattern: .smoothArc,
                in: rect
            )
        )
    }

    @Test func spatialConclusionWidthAlwaysFitsTheViewport() {
        #expect(
            SpatialConclusionLayoutPolicy.contentWidth(viewportWidth: 393)
                == 361
        )
        #expect(
            SpatialConclusionLayoutPolicy.contentWidth(viewportWidth: 1_024)
                == SpatialConclusionLayoutPolicy.maximumContentWidth
        )
        #expect(
            SpatialConclusionLayoutPolicy.contentWidth(viewportWidth: 24)
                == 0
        )
        for viewportWidth in [320.0, 375.0, 393.0, 430.0] {
            let contentWidth = SpatialConclusionLayoutPolicy.contentWidth(
                viewportWidth: viewportWidth
            )
            #expect(contentWidth + PQSpacing.md * 2 <= viewportWidth)
        }
    }

    @Test func everyNonEdgeFlagshipEvidenceHasAnInteractiveReview() {
        let reviewEvidence = quest.evidence.filter { $0.id != "edge" }

        #expect(reviewEvidence.map(\.id) == ["underside", "ground", "control"])
        for evidence in reviewEvidence {
            let configuration = EvidenceReviewConfigurationPolicy.configuration(
                for: evidence
            )
            #expect(configuration.choices.count >= 2)
            #expect(configuration.choices.filter(\.isBestMatch).count == 1)
        }
    }

    @Test func evidenceReviewTeachesTheLimitOfEveryObservation() {
        for evidence in quest.evidence.filter({ $0.id != "edge" }) {
            let configuration = EvidenceReviewConfigurationPolicy.configuration(
                for: evidence
            )
            for choice in configuration.choices {
                let feedback = EvidenceReviewConfigurationPolicy.learningFeedback(
                    for: evidence,
                    choice: choice
                )
                #expect(!feedback.isEmpty)
                #expect(feedback != evidence.finding)
            }
        }
    }

    @Test func traceComparisonProducesAReusableWrittenObservation() {
        for pattern in TracePattern.allCases {
            #expect(pattern.observationText.contains(pattern.title))
            #expect(pattern.observationText.contains(pattern.clue))
        }
    }

    @Test func demoSeedAlwaysPopulatesTheCurrentTeachersVisibleClassroom() {
        let suiteName = "PlantQuestTeacherDemoClassroom.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let classroom = ClassroomStore(defaults: defaults)
        _ = classroom.seedDemoClassroom(teacherName: "林老师")
        let teacherClassroom = classroom.ensurePrimaryClassroom(for: "陈老师")

        let seeded = classroom.seedDemoClassroom(teacherName: "陈老师")
        let seededAgain = classroom.seedDemoClassroom(teacherName: "陈老师")

        #expect(seeded.id == teacherClassroom.id)
        #expect(seededAgain.id == teacherClassroom.id)
        let assignments = classroom.assignments.filter {
            $0.classroomID == teacherClassroom.id
        }
        #expect(assignments.count == 1)
        #expect(assignments[0].status == .active)
        #expect(classroom.submissions(for: assignments[0].id).count == 3)
        #expect(classroom.participantCount(forClassroom: teacherClassroom.id) == 3)
    }

    @Test func flagshipReasoningExplainsEveryCandidateAgainstEveryClue() {
        for suspect in quest.suspects {
            for evidence in quest.evidence {
                #expect(
                    quest.inferences.contains {
                        $0.suspectID == suspect.id && $0.evidenceID == evidence.id
                    }
                )
            }
        }
    }

    @Test func completionPersistsOnlyOnce() {
        let suiteName = "PlantQuestTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = AppState(defaults: defaults)
        let photoPaths = ["edge": "/tmp/edge.jpg"]
        var completedSession = QuestSession(questID: quest.id)
        completedSession.begin()
        completedSession.stage = .reasoning
        completedSession.selectSuspect(quest.suspects[2])
        completedSession.setDisposition(.retained, for: quest.suspects[2].id)
        completedSession.assess(
            evidenceID: quest.evidence[0].id,
            suspectID: quest.suspects[2].id,
            as: .supports
        )
        completedSession.complete()
        state.recordCompletion(
            of: quest.id,
            evidenceCount: quest.evidence.count,
            photoPaths: photoPaths,
            session: completedSession
        )
        state.recordCompletion(of: quest.id, evidenceCount: quest.evidence.count)

        #expect(state.completedQuestCount == 1)
        #expect(state.collectedEvidenceCount == quest.evidence.count)

        let restoredState = AppState(defaults: defaults)
        #expect(restoredState.hasAccepted(quest.id))
        #expect(restoredState.hasCompleted(quest.id))
        #expect(restoredState.collectedEvidenceCount == quest.evidence.count)
        #expect(restoredState.evidencePhotoPaths == photoPaths)
        #expect(
            restoredState.completedSession(for: quest.id)?.selectedSuspectID
                == quest.suspects[2].id
        )
        #expect(
            restoredState.completedSession(for: quest.id)?.assessment(
                evidenceID: quest.evidence[0].id,
                suspectID: quest.suspects[2].id
            ) == .supports
        )
        #expect(restoredState.completedSession(for: quest.id)?.completedAt != nil)
        #expect(
            restoredState.completedSession(for: quest.id)?.awardedExperience
                == 260
        )
        #expect(restoredState.activeSession(for: quest.id) == nil)
    }

    @Test func completedTeacherQuestUsesThePlantObservationArchive() {
        let persistence = MemoryProgressPersistence()
        let state = AppState(persistence: persistence)
        var session = QuestSession(questID: quest.id)
        session.begin()
        session.enterInvestigation(mode: .camera)
        session.selectedHostPlantID = "chinese-elm"
        session.plantRecognitionCompleted = true
        session.plantRecognitionPhotoPath = "/tmp/teacher-task-elm.jpg"
        session.plantTraitObservations = [
            PlantRecognitionTrait.leafMargin.rawValue: "单锯齿"
        ]
        session.complete()

        state.recordCompletion(
            of: quest.id,
            evidenceCount: quest.evidence.count,
            session: session
        )
        state.recordCompletion(
            of: quest.id,
            evidenceCount: quest.evidence.count,
            session: session
        )

        #expect(state.plantObservations.count == 1)
        #expect(state.plantObservationSeries.count == 1)
        #expect(state.plantObservationSeries[0].subject.plantID == "chinese-elm")
        #expect(state.plantObservations[0].source == .camera)
    }

    @Test func SwiftDataPersistsActiveAndCompletedInvestigations() throws {
        let container = try inMemoryProgressContainer()
        let store = SwiftDataProgressPersistence(container: container)
        let state = AppState(persistence: store)

        var activeSession = QuestSession(
            questID: SampleContent.springQuest.id
        )
        activeSession.begin()
        activeSession.enterInvestigation(mode: .camera)
        activeSession.collect(
            SampleContent.springQuest.evidence[0],
            photoPath: "/tmp/spring-bud.jpg",
            totalEvidence: SampleContent.springQuest.evidence.count
        )
        state.saveActiveSession(activeSession)

        var completedSession = QuestSession(questID: quest.id)
        completedSession.begin()
        completedSession.stage = .reasoning
        completedSession.selectSuspect(quest.suspects[2])
        completedSession.setDisposition(.retained, for: quest.suspects[2].id)
        completedSession.complete()
        state.recordCompletion(
            of: quest.id,
            evidenceCount: quest.evidence.count,
            photoPaths: ["edge": "/tmp/edge.jpg"],
            session: completedSession
        )

        let restored = AppState(
            persistence: SwiftDataProgressPersistence(container: container)
        )
        #expect(restored.hasCompleted(quest.id))
        #expect(
            restored.completedSession(for: quest.id)?.selectedSuspectID
                == quest.suspects[2].id
        )
        #expect(
            restored.activeSession(for: SampleContent.springQuest.id)?
                .evidencePhotoPaths["bud-position"]
                == "/tmp/spring-bud.jpg"
        )
        #expect(
            restored.activeSession(for: SampleContent.springQuest.id)?
                .investigationMode == .camera
        )
    }

    @Test func SwiftDataImportsLegacyProgressOnlyOnce() throws {
        let suiteName = "PlantQuestLegacyMigration.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let legacyState = AppState(defaults: defaults)
        legacyState.accept(quest.id)
        var session = QuestSession(questID: quest.id)
        session.begin()
        session.enterInvestigation(mode: .demo)
        legacyState.saveActiveSession(session)

        let container = try inMemoryProgressContainer()
        let migratedStore = try SwiftDataProgressPersistence.migratingLegacy(
            defaults: defaults,
            container: container
        )
        let migratedState = AppState(persistence: migratedStore)
        #expect(migratedState.hasAccepted(quest.id))
        #expect(migratedState.activeSession(for: quest.id)?.stage == .investigating)

        legacyState.accept(SampleContent.springQuest.id)
        let reopenedStore = try SwiftDataProgressPersistence.migratingLegacy(
            defaults: defaults,
            container: container
        )
        let reopenedState = AppState(persistence: reopenedStore)
        #expect(!reopenedState.hasAccepted(SampleContent.springQuest.id))
    }

    @Test func persistenceFallsBackWhenPrimaryDatabaseFails() {
        let fallback = MemoryProgressPersistence()
        let persistence = ResilientProgressPersistence(
            primary: FailingProgressPersistence(),
            fallback: fallback
        )
        let state = AppState(persistence: persistence)

        state.accept(quest.id)
        var session = QuestSession(questID: quest.id)
        session.begin()
        state.saveActiveSession(session)

        #expect(fallback.snapshot?.acceptedQuestIDs == [quest.id])
        #expect(fallback.snapshot?.activeSessions[quest.id]?.stage == .locating)

        let restored = AppState(persistence: persistence)
        #expect(restored.hasAccepted(quest.id))
        #expect(restored.activeSession(for: quest.id)?.stage == .locating)
    }

    @Test func capturedPhotoIsAssociatedWithItsEvidence() {
        var session = QuestSession(questID: quest.id)
        let evidence = quest.evidence[0]

        session.collect(
            evidence,
            photoPath: "/tmp/\(evidence.id).jpg",
            totalEvidence: quest.evidence.count
        )

        #expect(session.evidencePhotoPaths[evidence.id] == "/tmp/edge.jpg")
    }

    @Test func cameraEntryPolicyExplainsBeforeTheSystemPrompt() {
        #expect(
            CameraEntryPolicy.decision(for: .notDetermined)
                == .explainBeforeRequest
        )
        #expect(CameraEntryPolicy.decision(for: .authorized) == .begin)
    }

    @Test func cameraEntryPolicyAlwaysOffersAnOfflineFallbackWhenUnavailable() {
        let unavailableStates: [CameraAccessStatus] = [
            .denied,
            .restricted,
            .unavailable
        ]

        for status in unavailableStates {
            #expect(CameraEntryPolicy.decision(for: status) == .offerFallback)
        }
    }

    @Test func cameraZoomUsesDeviceZoomWithoutLeavingTheSupportedRange() {
        #expect(
            CameraZoomPolicy.normalizedFactor(
                requested: 1.6,
                maximumSupported: 3
            ) == 1.6
        )
        #expect(
            CameraZoomPolicy.normalizedFactor(
                requested: 0.4,
                maximumSupported: 3
            ) == 1
        )
        #expect(
            CameraZoomPolicy.normalizedFactor(
                requested: 4,
                maximumSupported: 2
            ) == 2
        )
    }

    @Test func lifecycleInterruptionCancelsOnlyAnUncommittedLiveCapture() {
        let interruptedCapture = InvestigationLifecyclePolicy.interruptionResponse(
            stage: .investigating,
            mode: .camera,
            isCapturing: true,
            isCommittingEvidence: false
        )
        #expect(interruptedCapture.shouldCancelCapture)
        #expect(interruptedCapture.trackingIssue == nil)

        let committingEvidence = InvestigationLifecyclePolicy.interruptionResponse(
            stage: .investigating,
            mode: .camera,
            isCapturing: true,
            isCommittingEvidence: true
        )
        #expect(!committingEvidence.shouldCancelCapture)
    }

    @Test func lifecycleInterruptionOffersARRelocalizationOnlyInTheLiveARStage() {
        let liveAR = InvestigationLifecyclePolicy.interruptionResponse(
            stage: .investigating,
            mode: .augmentedReality,
            isCapturing: false,
            isCommittingEvidence: false
        )
        #expect(liveAR.trackingIssue == .interrupted)

        let reasoning = InvestigationLifecyclePolicy.interruptionResponse(
            stage: .reasoning,
            mode: .augmentedReality,
            isCapturing: true,
            isCommittingEvidence: false
        )
        #expect(!reasoning.shouldCancelCapture)
        #expect(reasoning.trackingIssue == nil)
    }

    @Test func journalArchivePrefersCaseSessionPhotosOverLegacyKeys() {
        var session = QuestSession(questID: quest.id)
        session.evidencePhotoPaths["edge"] = "/case-leaf-edge/edge.jpg"
        let legacy = [
            "edge": "/legacy/edge.jpg",
            "\(quest.id)::edge": "/namespaced/edge.jpg"
        ]

        #expect(
            JournalArchive.photoPath(
                questID: quest.id,
                evidenceID: "edge",
                session: session,
                legacyPhotoPaths: legacy
            ) == "/case-leaf-edge/edge.jpg"
        )
        #expect(
            JournalArchive.photoPath(
                questID: quest.id,
                evidenceID: "edge",
                session: nil,
                legacyPhotoPaths: legacy
            ) == "/namespaced/edge.jpg"
        )
    }

    @Test func completingFlagshipUnlocksCoreAchievements() {
        let suiteName = "PlantQuestAchievements.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = AppState(defaults: defaults)
        state.recordCompletion(
            of: quest.id,
            evidenceCount: quest.evidence.count
        )

        let unlockedIDs = Set(
            AchievementCatalog.all
                .filter(state.isUnlocked)
                .map(\.id)
        )

        #expect(unlockedIDs.contains("first-evidence"))
        #expect(unlockedIDs.contains("leaf-detective"))
        #expect(unlockedIDs.contains("control-observer"))
        #expect(state.discoveredPlantCount == quest.plantIDs.count)
        #expect(state.experiencePoints == 260)
        #expect(state.investigatorProgress.level == 2)
        #expect(state.investigatorProgress.title == "叶片侦探")
    }

    @Test func quickStartCopyMatchesOpenAndCompletedCaseState() {
        let initial = QuickStartPresentation(
            quest: quest,
            progress: InvestigatorProgress(totalExperience: 0),
            hasAcceptedQuest: false,
            hasCompletedQuest: false
        )

        #expect(initial.statusTitle == "今日委托")
        #expect(initial.actionTitle == "接受委托")
        #expect(initial.caseCode == "CASE 001")
        #expect(initial.evidenceSummary == "叶片边缘发现多处缺口，原因尚待调查")
        #expect(initial.progress.title == "见习观察员")

        let completed = QuickStartPresentation(
            quest: quest,
            progress: InvestigatorProgress(totalExperience: 230),
            hasAcceptedQuest: true,
            hasCompletedQuest: true
        )

        #expect(completed.statusTitle == "已完成案件")
        #expect(completed.actionTitle == "进入调查局")
        #expect(completed.evidenceSummary == "4 条证据已归档，完整结论保存在本机")
        #expect(completed.progress.level == 2)
        #expect(completed.progress.title == "叶片侦探")
    }

    @Test func acceptedCommissionPersistsWithoutAwardingExperience() {
        let suiteName = "PlantQuestAcceptedQuest.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = AppState(defaults: defaults)
        state.accept(quest.id)

        #expect(state.hasAccepted(quest.id))
        #expect(!state.hasCompleted(quest.id))
        #expect(state.experiencePoints == 0)

        let accepted = QuickStartPresentation(
            quest: quest,
            progress: state.investigatorProgress,
            hasAcceptedQuest: state.hasAccepted(quest.id),
            hasCompletedQuest: state.hasCompleted(quest.id)
        )

        #expect(accepted.statusTitle == "委托已接受")
        #expect(accepted.actionTitle == "进入调查局")
        #expect(
            accepted.evidenceSummary
                == "委托已加入调查局，等待前往现场收集 4 条证据"
        )
    }

    @Test func allQuestTemplatesHaveCompleteDynamicContent() {
        #expect(SampleContent.allQuests.count == 3)
        #expect(Set(SampleContent.allQuests.map(\.template)).count == 3)
        #expect((20...30).contains(SampleContent.plants.count))

        for quest in SampleContent.allQuests {
            #expect(quest.evidence.count == 4)
            #expect(quest.suspects.contains { $0.id == quest.recommendedSuspectID })
            #expect(!quest.briefing.isEmpty)
            #expect(!quest.reasoningPrompt.isEmpty)
            #expect(!quest.conclusionEvidence.isEmpty)
            #expect(quest.inferences.count >= quest.evidence.count)
            #expect(
                Set(quest.inferences.map(\.evidenceID))
                    == Set(quest.evidence.map(\.id))
            )
            #expect(
                Set(
                    quest.inferences
                        .filter { $0.suspectID == quest.recommendedSuspectID }
                        .map(\.evidenceID)
                ) == Set(quest.evidence.map(\.id))
            )
            #expect(
                quest.plantIDs.allSatisfy { plantID in
                    SampleContent.plants.contains { $0.id == plantID }
                }
            )

            if quest.template == .identityAndDamage {
                #expect(quest.hostCandidateIDs.count == 3)
                #expect(
                    quest.recommendedHostPlantID.map {
                        quest.hostCandidateIDs.contains($0)
                    } == true
                )
                #expect(
                    quest.hostCandidateIDs.allSatisfy { plantID in
                        SampleContent.plants.contains { $0.id == plantID }
                    }
                )
            }
        }
    }

    @Test func bundledOfflineCatalogLoadsAllCompetitionContent() throws {
        let catalog = try #require(LocalContentCatalog.load())

        #expect(catalog.schemaVersion == 1)
        #expect(catalog.quests.count == 3)
        #expect((20...30).contains(catalog.plants.count))
        #expect(Set(catalog.quests.map(\.template)).count == 3)
        #expect(LocalContentCatalog.validationIssues(in: catalog).isEmpty)
        #expect(catalog.quests == SampleContent.allQuests)
        #expect(catalog.plants == SampleContent.plants)
    }

    @Test func offlineCatalogRejectsUnsupportedOrAmbiguousContent() {
        let validCatalog = ContentCatalog(
            schemaVersion: LocalContentCatalog.supportedSchemaVersion,
            quests: SampleContent.allQuests,
            plants: SampleContent.plants
        )
        let unsupportedCatalog = ContentCatalog(
            schemaVersion: 99,
            quests: validCatalog.quests,
            plants: validCatalog.plants
        )
        let duplicateQuestCatalog = ContentCatalog(
            schemaVersion: LocalContentCatalog.supportedSchemaVersion,
            quests: validCatalog.quests + [validCatalog.quests[0]],
            plants: validCatalog.plants
        )

        #expect(
            LocalContentCatalog.validationIssues(in: unsupportedCatalog)
                .contains { $0.contains("内容版本") }
        )
        #expect(
            LocalContentCatalog.validationIssues(in: duplicateQuestCatalog)
                .contains { $0.contains("案件 ID") }
        )
    }

    @Test func completingAllCasesRecordsEveryFeaturedCampusPlant() {
        let suiteName = "PlantQuestAllCases.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = AppState(defaults: defaults)
        for quest in SampleContent.allQuests {
            state.recordCompletion(of: quest.id, evidenceCount: quest.evidence.count)
        }

        #expect(state.completedQuestCount == 3)
        #expect(state.collectedEvidenceCount == 12)
        #expect(state.discoveredPlantCount == 8)
        #expect(state.seasonalRevisitCount == 1)
        let featuredPlantIDs = Set(SampleContent.allQuests.flatMap(\.plantIDs))
        #expect(state.discoveredPlantIDs == featuredPlantIDs)
        #expect(state.discoveredPlantIDs.isSubset(of: Set(SampleContent.plants.map(\.id))))
        #expect(
            ["season-keeper", "detail-finder", "campus-naturalist"].allSatisfy { id in
                AchievementCatalog.all
                    .first(where: { $0.id == id })
                    .map(state.isUnlocked) == true
            }
        )
    }

    @Test func evidenceReasoningIsReversibleAndPersisted() {
        let suiteName = "PlantQuestActiveSession.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = AppState(defaults: defaults)
        let suspect = quest.suspects.first { $0.id == quest.recommendedSuspectID }!
        var session = QuestSession(questID: quest.id)
        session.stage = .reasoning
        session.investigationMode = .augmentedReality
        session.selectSuspect(suspect)
        session.setDisposition(.needsMoreEvidence, for: suspect.id)
        session.assess(
            evidenceID: quest.evidence[0].id,
            suspectID: suspect.id,
            as: .uncertain
        )
        session.assess(
            evidenceID: quest.evidence[0].id,
            suspectID: suspect.id,
            as: .supports
        )
        session.toggleComparisonReview("same-species")
        session.updateComparisonOpacity(0.74)
        session.completeTemplateWorkbench()
        session.selectHostPlant("chinese-elm")
        session.toggleHostPlantExclusion("plane-tree")
        session.toggleHostPlantExclusion("ginkgo")
        session.completeTemplateWorkbench()
        state.saveActiveSession(session)

        let restored = AppState(defaults: defaults).activeSession(for: quest.id)
        #expect(restored?.stage == .reasoning)
        #expect(restored?.selectedSuspectID == suspect.id)
        #expect(
            restored?.assessment(
                evidenceID: quest.evidence[0].id,
                suspectID: suspect.id
            ) == .supports
        )
        #expect(restored?.disposition(for: suspect.id) == .needsMoreEvidence)
        #expect(restored?.reviewedComparisonKeys == ["same-species"])
        #expect(restored?.comparisonOpacity == 0.74)
        #expect(restored?.isTemplateWorkbenchCompleted == true)
        #expect(restored?.investigationMode == .augmentedReality)
        #expect(restored?.selectedHostPlantID == "chinese-elm")
        #expect(
            restored?.excludedHostPlantIDs
                == Set(["plane-tree", "ginkgo"])
        )

        state.clearActiveSession(for: quest.id)
        #expect(state.activeSession(for: quest.id) == nil)
    }

    @Test func changingTemplateComparisonInvalidatesPreviousConfirmation() {
        var session = QuestSession(questID: SampleContent.springQuest.id)

        session.updateComparisonOpacity(2)
        #expect(session.comparisonOpacity == 0.90)
        session.updateComparisonOpacity(0)
        #expect(session.comparisonOpacity == 0.15)

        session.selectSeasonalChange(.budScalesOpening)
        #expect(session.seasonalChangeFinding == .budScalesOpening)

        session.toggleComparisonReview("same-species")
        session.completeTemplateWorkbench()
        #expect(session.isTemplateWorkbenchCompleted)

        session.toggleComparisonReview("light-direction")
        #expect(!session.isTemplateWorkbenchCompleted)
        #expect(session.reviewedComparisonKeys == ["same-species", "light-direction"])
    }

    @Test func traitComparisonFindingsPersistAsInvestigationState() {
        var session = QuestSession(questID: SampleContent.lookalikeQuest.id)

        session.recordTraitComparison(
            .clearlyDifferent,
            for: "leaf-arrangement"
        )
        session.completeTemplateWorkbench()

        #expect(
            session.traitComparisonFindings?["leaf-arrangement"]
                == .clearlyDifferent
        )
        #expect(session.reviewedComparisonKeys.contains("leaf-arrangement"))
        #expect(session.isTemplateWorkbenchCompleted)

        session.recordTraitComparison(
            .needsMoreObservation,
            for: "leaf-arrangement"
        )
        #expect(!session.isTemplateWorkbenchCompleted)
        #expect(
            session.traitComparisonFindings?["leaf-arrangement"]
                == .needsMoreObservation
        )
    }

    @Test func hostIdentificationRequiresOneHostAndEveryAlternativeExcluded() {
        var session = QuestSession(questID: quest.id)
        let candidates = quest.hostCandidateIDs

        session.selectHostPlant("chinese-elm")
        #expect(!session.isHostIdentificationReady(candidateIDs: candidates))

        session.toggleHostPlantExclusion("plane-tree")
        #expect(!session.isHostIdentificationReady(candidateIDs: candidates))

        session.toggleHostPlantExclusion("ginkgo")
        #expect(session.isHostIdentificationReady(candidateIDs: candidates))

        session.completeTemplateWorkbench()
        #expect(session.isTemplateWorkbenchCompleted)

        session.toggleHostPlantExclusion("ginkgo")
        #expect(!session.isHostIdentificationReady(candidateIDs: candidates))
        #expect(!session.isTemplateWorkbenchCompleted)

        session.selectHostPlant("ginkgo")
        #expect(!session.isHostPlantExcluded("ginkgo"))
        #expect(session.selectedHostPlantID == "ginkgo")
    }

    @Test func spatialConclusionIsAResumableQuestStage() {
        let suiteName = "PlantQuestSpatialConclusion.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = AppState(defaults: defaults)
        let suspect = quest.suspects.first { $0.id == quest.recommendedSuspectID }!
        var session = QuestSession(questID: quest.id)
        session.stage = .reasoning
        session.investigationMode = .augmentedReality
        session.selectSuspect(suspect)
        session.setDisposition(.retained, for: suspect.id)
        session.conclude()
        state.saveActiveSession(session)

        var restored = AppState(defaults: defaults).activeSession(for: quest.id)
        #expect(restored?.stage == .spatialConclusion)
        #expect(restored?.investigationMode == .augmentedReality)

        restored?.finishSpatialConclusion()
        #expect(restored?.stage == .conclusion)
    }

    @Test func plantArchiveContainsCompleteTraitsAndReciprocalQuestLinks() {
        #expect((20...30).contains(SampleContent.plants.count))

        for plant in SampleContent.plants {
            #expect(!plant.leafShape.isEmpty)
            #expect(!plant.leafMargin.isEmpty)
            #expect(!plant.leafArrangement.isEmpty)
            #expect(!plant.leafVein.isEmpty)
            #expect(!plant.bark.isEmpty)
            #expect(!plant.flowerFruit.isEmpty)
            #expect(!plant.habitat.isEmpty)
            #expect(!plant.comparison.isEmpty)
            #expect(!plant.observationTip.isEmpty)
            #expect(!plant.imageName.isEmpty)

            for questID in plant.relatedQuestIDs {
                let relatedQuest = SampleContent.quest(id: questID)
                #expect(relatedQuest != nil)
                #expect(relatedQuest?.plantIDs.contains(plant.id) == true)
            }
        }
    }

    @Test func everyQuestTemplateHasAReusableInquiryPlaybook() {
        for template in QuestTemplate.allCases {
            let playbook = template.playbook
            #expect(playbook.steps.count == 4)
            #expect(Set(playbook.steps.map(\.title)).count == 4)
            #expect(!playbook.learningGoal.isEmpty)
            #expect(!playbook.feedbackRule.isEmpty)
        }
    }

    @Test func everyQuestTemplateProvidesAHumanAuthoredStoryFrame() {
        for template in QuestTemplate.allCases {
            let story = template.storyArc
            #expect(!story.sender.isEmpty)
            #expect(!story.role.isEmpty)
            #expect(!story.dispatch.isEmpty)
            #expect(!story.stakes.isEmpty)
            #expect(!story.closing.isEmpty)
        }
    }

    @Test func everyEvidenceBecomesAnARFieldMissionWithoutRevealingTheAnswer() {
        var representedLenses = Set<ObservationLens>()

        for quest in SampleContent.allQuests {
            let missions = quest.evidence.indices.map { quest.fieldMission(at: $0) }
            #expect(missions.count == quest.evidence.count)
            #expect(Set(missions.map(\.actTitle)).count == missions.count)

            for mission in missions {
                representedLenses.insert(mission.recommendedLens)
                #expect(!mission.markerTitle.isEmpty)
                #expect(!mission.focusPrompt.isEmpty)
                #expect(!mission.knowledgeReveal.isEmpty)
                #expect(!mission.knowledgeReveal.contains(quest.recommendedSuspectID))
            }
        }

        #expect(representedLenses == Set(ObservationLens.allCases))
    }

    @Test func campusMapHasOnlyValidQuestBackedDemoPoints() {
        #expect((3...5).contains(CampusQuestPoint.demoPoints.count))
        #expect(Set(CampusQuestPoint.demoPoints.map(\.id)).count == CampusQuestPoint.demoPoints.count)
        #expect(
            CampusQuestPoint.demoPoints.allSatisfy {
                SampleContent.quest(id: $0.questID) != nil
            }
        )
    }

    @Test func locationEntryPolicyExplainsBeforeTheSystemPrompt() {
        #expect(
            LocationEntryPolicy.decision(for: .notDetermined)
                == .explainBeforeRequest
        )
        #expect(LocationEntryPolicy.decision(for: .authorized) == .locate)
    }

    @Test func locationEntryPolicyKeepsTheLocalMapAvailableWhenDenied() {
        #expect(LocationEntryPolicy.decision(for: .denied) == .offerFallback)
        #expect(LocationEntryPolicy.decision(for: .restricted) == .offerFallback)
    }

    @Test func campusDistanceCopyAvoidsMisleadingLongRangeMeasurements() {
        #expect(CampusDistanceFormatter.text(meters: 79.6) == "距离约 80 米")
        #expect(CampusDistanceFormatter.text(meters: 1_250) == "距离约 1.2 公里")
        #expect(CampusDistanceFormatter.text(meters: 80_000) == nil)
        #expect(CampusDistanceFormatter.text(meters: .nan) == nil)
    }

    @Test func everyARTrackingFailureHasActionableCopy() {
        #expect(ARTrackingIssue.allCases.count == 6)
        #expect(Set(ARTrackingIssue.allCases.map(\.title)).count == ARTrackingIssue.allCases.count)

        for issue in ARTrackingIssue.allCases {
            #expect(!issue.title.isEmpty)
            #expect(!issue.message.isEmpty)
            #expect(!issue.symbol.isEmpty)
            #expect(
                issue.message.contains("位置")
                    || issue.message.contains("区域")
                    || issue.message.contains("移动")
                    || issue.message.contains("光线")
                    || issue.message.contains("纹理")
                    || issue.message.contains("预置")
                    || issue.message.contains("恢复")
            )
        }
    }

    @Test func ARClueGuidanceRespondsToDirectionAndDistance() {
        #expect(
            ARClueGuidanceState.evaluate(
                distance: .nan,
                alignment: 1
            ) == .finding
        )
        #expect(
            ARClueGuidanceState.evaluate(
                distance: 0.7,
                alignment: 0.4
            ) == .turnTowardClue
        )
        #expect(
            ARClueGuidanceState.evaluate(
                distance: 1.3,
                alignment: 0.95
            ) == .moveCloser
        )
        #expect(
            ARClueGuidanceState.evaluate(
                distance: 0.12,
                alignment: 0.95
            ) == .stepBack
        )
        #expect(
            ARClueGuidanceState.evaluate(
                distance: 0.62,
                alignment: 0.95
            ) == .ready
        )
        #expect(
            Set(ARClueGuidanceState.allCases.map(\.title)).count
                == ARClueGuidanceState.allCases.count
        )
    }

    @Test func photoQualityAnalysisFlagsExposureAndAcceptsDetailedImages() {
        let dark = solidImage(color: .black)
        let bright = solidImage(color: .white)
        let detailed = checkerboardImage()

        #expect(
            EvidencePhotoQualityAnalyzer.analyze(dark).issues.contains(.tooDark)
        )
        #expect(
            EvidencePhotoQualityAnalyzer.analyze(bright).issues.contains(.tooBright)
        )
        #expect(EvidencePhotoQualityAnalyzer.analyze(detailed).isGoodEnough)
    }

    @Test func evidenceCaptureFramingMapsGuideToPreviewAndCropsThatRegion() {
        let normalizedRect = EvidenceCaptureFraming.normalizedGuideRect(
            guideFrame: CGRect(x: 25, y: 100, width: 50, height: 50),
            previewBounds: CGRect(x: 0, y: 0, width: 100, height: 200)
        )

        #expect(
            normalizedRect == CGRect(
                x: 0.25,
                y: 0.5,
                width: 0.5,
                height: 0.25
            )
        )

        let source = UIGraphicsImageRenderer(
            size: CGSize(width: 100, height: 200)
        )
        .image { context in
            UIColor.systemGreen.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 100, height: 200))
        }
        let cropped = normalizedRect.flatMap {
            EvidenceCaptureFraming.crop(source, to: $0)
        }

        #expect(cropped?.size == CGSize(width: 50, height: 50))
    }

    @Test func privacyProtectionPreservesEvidenceDimensionsAndChangesSurroundings() {
        let original = checkerboardImage()
        let protected = EvidencePhotoPrivacyProcessor.obscuringSurroundings(in: original)

        #expect(protected.size == original.size)
        #expect(protected.pngData() != original.pngData())
    }

    @Test func evidencePhotosUseSanitizedProtectedLocalPaths() throws {
        let testRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("PlantQuestMediaTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: testRoot) }

        let path = try EvidencePhotoStore.save(
            checkerboardImage(),
            questID: "case/01",
            evidenceID: "edge shot",
            rootDirectory: testRoot
        )

        #expect(path.hasSuffix("PlantQuest/Evidence/case-01/edge-shot.jpg"))
        #expect(FileManager.default.fileExists(atPath: path))
        #expect(UIImage(contentsOfFile: path) != nil)
    }

    @Test func semanticHapticPatternsAreDistinctAndHardwareSafe() {
        let signatures = PlantQuestHaptic.allCases.map { semantic in
            semantic.pulses.map { pulse in
                "\(pulse.relativeTime)-\(pulse.intensity)-\(pulse.sharpness)"
            }
            .joined(separator: "|")
        }

        #expect(Set(signatures).count == PlantQuestHaptic.allCases.count)
        #expect(
            PlantQuestHaptic.completion.pulses.count
                > PlantQuestHaptic.discovery.pulses.count
        )

        for semantic in PlantQuestHaptic.allCases {
            let pulses = semantic.pulses
            #expect(!pulses.isEmpty)
            #expect(pulses.map(\.relativeTime) == pulses.map(\.relativeTime).sorted())
            #expect(pulses.allSatisfy { (0...1).contains($0.intensity) })
            #expect(pulses.allSatisfy { (0...1).contains($0.sharpness) })
        }
    }

    private func solidImage(color: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96)).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 96, height: 96))
        }
    }

    private func checkerboardImage() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96)).image { context in
            for row in 0..<8 {
                for column in 0..<8 {
                    let isLight = (row + column).isMultiple(of: 2)
                    (isLight ? UIColor.systemGreen : UIColor.brown).setFill()
                    context.fill(
                        CGRect(
                            x: column * 12,
                            y: row * 12,
                            width: 12,
                            height: 12
                        )
                    )
                }
            }
        }
    }

    private func inMemoryProgressContainer() throws -> ModelContainer {
        let configuration = ModelConfiguration(
            isStoredInMemoryOnly: true
        )
        return try ModelContainer(
            for: LocalProgressRecord.self,
            configurations: configuration
        )
    }
}

@MainActor
private final class MemoryProgressPersistence: ProgressPersistence {
    var snapshot: ProgressSnapshot?

    func load() throws -> ProgressSnapshot? {
        snapshot
    }

    func save(_ snapshot: ProgressSnapshot) throws {
        self.snapshot = snapshot
    }
}

@MainActor
private final class FailingProgressPersistence: ProgressPersistence {
    func load() throws -> ProgressSnapshot? {
        throw PersistenceTestError.unavailable
    }

    func save(_ snapshot: ProgressSnapshot) throws {
        throw PersistenceTestError.unavailable
    }
}

private enum PersistenceTestError: Error {
    case unavailable
}
