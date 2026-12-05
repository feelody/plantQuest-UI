import Foundation

public protocol KnowledgeProgressProviding: Sendable {
    func mastery(
        studentID: StudentID,
        plantID: PlantID
    ) async throws -> PlantMasterySnapshot
}

public protocol KnowledgeSummaryProviding: Sendable {
    func knowledgeSummary(for studentID: StudentID) async throws -> KnowledgeSummary
}

public protocol ExperienceProgressProviding: Sendable {
    func experienceProgress(for studentID: StudentID) async throws -> ExperienceProgressSnapshot
}

public protocol PointBalanceProviding: Sendable {
    func pointBalance(for studentID: StudentID) async throws -> PointBalanceSnapshot
}

public protocol RevisitContributionProviding: Sendable {
    func revisitContribution(for studentID: StudentID) async throws -> RevisitContributionSnapshot
}

public protocol BadgeSummaryProviding: Sendable {
    func badgeSummary(for studentID: StudentID) async throws -> BadgeSummary
}

public protocol BadgeCollectionProviding: Sendable {
    func badgeCollection(for studentID: StudentID) async throws -> BadgeCollectionSnapshot
}

public protocol GardenPreviewProviding: Sendable {
    func gardenPreview(for studentID: StudentID) async throws -> GardenPreview
}

public protocol GardenPlantInstancesProviding: Sendable {
    func gardenPlantInstances(
        studentID: StudentID,
        plantID: PlantID
    ) async throws -> [GardenPlantInstanceSummary]
}

public protocol StudentPublicSettingsProviding: Sendable {
    func publicSettings(for studentID: StudentID) async throws -> StudentPublicSettingsSnapshot
}

public struct StudentPublicProfileQuery: Codable, Hashable, Sendable {
    public let viewerStudentID: StudentID
    public let subjectStudentID: StudentID

    public init(viewerStudentID: StudentID, subjectStudentID: StudentID) {
        self.viewerStudentID = viewerStudentID
        self.subjectStudentID = subjectStudentID
    }
}

public protocol StudentPublicProfileProviding: Sendable {
    /// The adapter must authorize same-class access before returning a snapshot.
    func publicProfile(
        for query: StudentPublicProfileQuery
    ) async throws -> StudentPublicProfileSnapshot
}
