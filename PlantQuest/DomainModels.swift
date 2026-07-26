import Foundation

enum QuestStage: String, Codable, CaseIterable {
    case briefing
    case locating
    case investigating
    case reviewingEvidence
    case reasoning
    case spatialConclusion
    case conclusion
    case completed
}

enum QuestTemplate: String, Codable, CaseIterable, Hashable {
    case identityAndDamage
    case seasonalRevisit
    case lookalikeComparison
}

enum InvestigationMode: String, Codable, CaseIterable {
    case demo
    case camera
    case augmentedReality
}

struct Evidence: Identifiable, Hashable, Codable {
    let id: String
    let title: String
    let instruction: String
    let finding: String
    let symbol: String
}

struct ConclusionEvidence: Hashable, Codable {
    let text: String
    let isSupporting: Bool
}

enum EvidenceRelation: String, Codable, CaseIterable, Hashable {
    case supports
    case conflicts
    case uncertain
}

enum SuspectDisposition: String, Codable, CaseIterable, Hashable {
    case retained
    case excluded
    case needsMoreEvidence
}

enum SeasonalChangeFinding: String, Codable, CaseIterable, Hashable {
    case budScalesOpening
    case directionalGrowth
    case noClearChange
}

enum TraitComparisonFinding: String, Codable, CaseIterable, Hashable {
    case clearlyDifferent
    case appearsSimilar
    case needsMoreObservation
}

struct EvidenceInference: Hashable, Codable {
    let evidenceID: String
    let suspectID: String
    let expectedRelation: EvidenceRelation
    let feedback: String
}

struct Suspect: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let subtitle: String
    let symbol: String
}

struct Quest: Identifiable, Hashable, Codable {
    let id: String
    let caseNumber: String
    let title: String
    let hook: String
    let template: QuestTemplate
    let symbol: String
    let briefing: String
    let location: String
    let duration: Int
    let evidence: [Evidence]
    let suspects: [Suspect]
    let inferences: [EvidenceInference]
    let reasoningPrompt: String
    let recommendedSuspectID: String
    let confidence: String
    let conclusionEvidence: [ConclusionEvidence]
    let hostCandidateIDs: [String]
    let recommendedHostPlantID: String?
    let plantIDs: [String]
    let completionAchievementID: String
}

struct PlantProfile: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let scientificName: String
    let summary: String
    let leafShape: String
    let leafMargin: String
    let leafArrangement: String
    let leafVein: String
    let leaf: String
    let bark: String
    let flowerFruit: String
    let season: String
    let habitat: String
    let comparison: String
    let observationTip: String
    let symbol: String
    let imageName: String
    let relatedQuestIDs: [String]
}

struct QuestSession: Equatable, Codable {
    let questID: String
    var stage: QuestStage = .briefing
    var evidenceIndex = 0
    var collectedEvidenceIDs: Set<String> = []
    var evidencePhotoPaths: [String: String] = [:]
    var selectedSuspectID: String?
    var evidenceJudgements: [String: EvidenceRelation] = [:]
    var suspectDispositions: [String: SuspectDisposition] = [:]
    var reviewedComparisonKeys: Set<String> = []
    var comparisonOpacity = 0.55
    var isTemplateWorkbenchCompleted = false
    var investigationMode: InvestigationMode?
    var selectedHostPlantID: String?
    var excludedHostPlantIDs: Set<String>?
    var startedAt: Date?
    var completedAt: Date?
    var awardedExperience: Int?
    var seasonalChangeFinding: SeasonalChangeFinding?
    var traitComparisonFindings: [String: TraitComparisonFinding]?

    mutating func begin() {
        startedAt = startedAt ?? .now
        stage = .locating
    }

    mutating func enterInvestigation(mode: InvestigationMode? = nil) {
        if let mode {
            investigationMode = mode
        }
        stage = .investigating
    }

    mutating func collect(
        _ evidence: Evidence,
        photoPath: String? = nil,
        totalEvidence: Int
    ) {
        collectedEvidenceIDs.insert(evidence.id)
        if let photoPath {
            evidencePhotoPaths[evidence.id] = photoPath
        }
        if evidenceIndex + 1 < totalEvidence {
            evidenceIndex += 1
        } else {
            stage = .reviewingEvidence
        }
    }

    mutating func beginReasoning() {
        stage = .reasoning
    }

    mutating func selectSuspect(_ suspect: Suspect) {
        selectedSuspectID = suspect.id
    }

    mutating func assess(
        evidenceID: String,
        suspectID: String,
        as relation: EvidenceRelation
    ) {
        evidenceJudgements[Self.judgementKey(evidenceID: evidenceID, suspectID: suspectID)] = relation
    }

    func assessment(evidenceID: String, suspectID: String) -> EvidenceRelation? {
        evidenceJudgements[Self.judgementKey(evidenceID: evidenceID, suspectID: suspectID)]
    }

    mutating func setDisposition(
        _ disposition: SuspectDisposition,
        for suspectID: String
    ) {
        suspectDispositions[suspectID] = disposition
        if disposition == .retained {
            selectedSuspectID = suspectID
        }
    }

    func disposition(for suspectID: String) -> SuspectDisposition {
        suspectDispositions[suspectID] ?? .needsMoreEvidence
    }

    func assessedEvidenceCount(for suspectID: String, evidenceIDs: [String]) -> Int {
        evidenceIDs.filter {
            assessment(evidenceID: $0, suspectID: suspectID) != nil
        }.count
    }

    mutating func toggleComparisonReview(_ key: String) {
        if reviewedComparisonKeys.contains(key) {
            reviewedComparisonKeys.remove(key)
        } else {
            reviewedComparisonKeys.insert(key)
        }
        isTemplateWorkbenchCompleted = false
    }

    mutating func updateComparisonOpacity(_ opacity: Double) {
        comparisonOpacity = min(max(opacity, 0.15), 0.90)
        isTemplateWorkbenchCompleted = false
    }

    mutating func selectSeasonalChange(_ finding: SeasonalChangeFinding) {
        seasonalChangeFinding = finding
        isTemplateWorkbenchCompleted = false
    }

    mutating func recordTraitComparison(
        _ finding: TraitComparisonFinding,
        for evidenceID: String
    ) {
        var findings = traitComparisonFindings ?? [:]
        findings[evidenceID] = finding
        traitComparisonFindings = findings
        reviewedComparisonKeys.insert(evidenceID)
        isTemplateWorkbenchCompleted = false
    }

    mutating func completeTemplateWorkbench() {
        isTemplateWorkbenchCompleted = true
    }

    mutating func selectHostPlant(_ plantID: String) {
        selectedHostPlantID = plantID
        excludedHostPlantIDs?.remove(plantID)
        isTemplateWorkbenchCompleted = false
    }

    mutating func toggleHostPlantExclusion(_ plantID: String) {
        var excluded = excludedHostPlantIDs ?? []
        if excluded.contains(plantID) {
            excluded.remove(plantID)
        } else {
            excluded.insert(plantID)
            if selectedHostPlantID == plantID {
                selectedHostPlantID = nil
            }
        }
        excludedHostPlantIDs = excluded
        isTemplateWorkbenchCompleted = false
    }

    func isHostPlantExcluded(_ plantID: String) -> Bool {
        excludedHostPlantIDs?.contains(plantID) == true
    }

    func isHostIdentificationReady(candidateIDs: [String]) -> Bool {
        guard let selectedHostPlantID, candidateIDs.contains(selectedHostPlantID) else {
            return false
        }
        let alternatives = Set(candidateIDs).subtracting([selectedHostPlantID])
        return alternatives.isSubset(of: excludedHostPlantIDs ?? [])
    }

    mutating func conclude() {
        guard
            let selectedSuspectID,
            disposition(for: selectedSuspectID) == .retained
        else { return }
        stage = .spatialConclusion
    }

    mutating func finishSpatialConclusion() {
        guard stage == .spatialConclusion else { return }
        stage = .conclusion
    }

    @discardableResult
    mutating func returnToPreviousStage() -> Bool {
        let previousStage: QuestStage?
        switch stage {
        case .briefing, .completed:
            previousStage = nil
        case .locating:
            previousStage = .briefing
        case .investigating:
            previousStage = .locating
        case .reviewingEvidence:
            previousStage = .investigating
        case .reasoning:
            previousStage = .reviewingEvidence
        case .spatialConclusion:
            previousStage = .reasoning
        case .conclusion:
            previousStage = .spatialConclusion
        }

        guard let previousStage else { return false }
        stage = previousStage
        return true
    }

    mutating func complete() {
        stage = .completed
        completedAt = .now
    }

    private static func judgementKey(evidenceID: String, suspectID: String) -> String {
        "\(evidenceID)::\(suspectID)"
    }
}

enum JournalArchive {
    static func photoPath(
        questID: String,
        evidenceID: String,
        session: QuestSession?,
        legacyPhotoPaths: [String: String]
    ) -> String? {
        session?.evidencePhotoPaths[evidenceID]
            ?? legacyPhotoPaths["\(questID)::\(evidenceID)"]
            ?? legacyPhotoPaths[evidenceID]
    }
}
