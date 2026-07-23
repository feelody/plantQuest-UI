import Foundation

enum QuestStage: String, Codable, CaseIterable {
    case briefing
    case locating
    case investigating
    case reviewingEvidence
    case reasoning
    case conclusion
    case completed
}

struct Evidence: Identifiable, Hashable, Codable {
    let id: String
    let title: String
    let instruction: String
    let finding: String
    let symbol: String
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
    let location: String
    let duration: Int
    let evidence: [Evidence]
    let suspects: [Suspect]
}

struct QuestSession: Equatable {
    let questID: String
    var stage: QuestStage = .briefing
    var evidenceIndex = 0
    var collectedEvidenceIDs: Set<String> = []
    var evidencePhotoPaths: [String: String] = [:]
    var selectedSuspectID: String?
    var startedAt: Date?
    var completedAt: Date?

    mutating func begin() {
        startedAt = startedAt ?? .now
        stage = .locating
    }

    mutating func enterInvestigation() {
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

    mutating func conclude() {
        guard selectedSuspectID != nil else { return }
        stage = .conclusion
    }

    mutating func complete() {
        stage = .completed
        completedAt = .now
    }
}
