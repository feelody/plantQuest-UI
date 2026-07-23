//
//  PlantQuestTests.swift
//  PlantQuestTests
//
//  Created by Xie on 2026/7/23.
//

import Foundation
import Testing
@testable import PlantQuest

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

    @Test func conclusionRequiresASelectedHypothesis() {
        var session = QuestSession(questID: quest.id)
        session.stage = .reasoning

        session.conclude()
        #expect(session.stage == .reasoning)

        session.selectSuspect(quest.suspects[2])
        session.conclude()
        #expect(session.stage == .conclusion)
    }

    @Test func completionPersistsOnlyOnce() {
        let suiteName = "PlantQuestTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = AppState(defaults: defaults)
        let photoPaths = ["edge": "/tmp/edge.jpg"]
        state.recordCompletion(
            of: quest.id,
            evidenceCount: quest.evidence.count,
            photoPaths: photoPaths
        )
        state.recordCompletion(of: quest.id, evidenceCount: quest.evidence.count)

        #expect(state.completedQuestCount == 1)
        #expect(state.collectedEvidenceCount == quest.evidence.count)

        let restoredState = AppState(defaults: defaults)
        #expect(restoredState.hasAccepted(quest.id))
        #expect(restoredState.hasCompleted(quest.id))
        #expect(restoredState.collectedEvidenceCount == quest.evidence.count)
        #expect(restoredState.evidencePhotoPaths == photoPaths)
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
        #expect(state.discoveredPlantCount == 1)
        #expect(state.experiencePoints == 230)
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
}
