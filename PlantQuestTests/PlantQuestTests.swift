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
        state.recordCompletion(of: quest.id, evidenceCount: quest.evidence.count)
        state.recordCompletion(of: quest.id, evidenceCount: quest.evidence.count)

        #expect(state.completedQuestCount == 1)
        #expect(state.collectedEvidenceCount == quest.evidence.count)

        let restoredState = AppState(defaults: defaults)
        #expect(restoredState.hasCompleted(quest.id))
        #expect(restoredState.collectedEvidenceCount == quest.evidence.count)
    }
}
