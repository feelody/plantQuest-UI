import Foundation

/// A task pins its definition when issued. Editing catalog text or rewards
/// cannot reset a child's existing letter, progress or claim identity.
nonisolated struct V6TaskInstance: Codable, Identifiable, Sendable, Equatable {
    let id: UUID
    let definition: V6TaskDefinition
    let plantID: UUID?
    let archiveID: UUID?
    let issueLetterID: UUID
    let recoveryLetterID: UUID
    let issuedAt: Date
    var readAt: Date?
    var inspectedAt: Date?
    var virtualFinding: String?
    var realRecordID: UUID?
    var adjustedAt: Date?
    var rewardCollectedAt: Date?
    var recoveryStartedAt: Date?
    var recoveredAt: Date?
    var completedAt: Date?
    var cycleID: String?
    var triggerBasis: String?
    var suggestedStageID: String?
    var expiresAt: Date?
    var skippedAt: Date?
    var expiredAt: Date?
    var highlightedAt: Date?
    var recoveryHighlightedAt: Date?
    var pausedAt: Date?
    var notBefore: Date?
    var scheduledCity: String?
    var sourceEvidenceID: UUID?

    var isOpen: Bool { completedAt == nil && skippedAt == nil && expiredAt == nil }

    init(id: UUID = UUID(), definition: V6TaskDefinition, plantID: UUID? = nil,
         archiveID: UUID? = nil, issueLetterID: UUID? = nil,
         recoveryLetterID: UUID = UUID(), issuedAt: Date = .now) {
        self.id = id; self.definition = definition; self.plantID = plantID; self.archiveID = archiveID
        self.issueLetterID = issueLetterID ?? id; self.recoveryLetterID = recoveryLetterID; self.issuedAt = issuedAt
    }
}

nonisolated struct V6GardenEnvironmentFacts: Codable, Sendable, Equatable {
    var wetSoil = false
    var enoughLight = true
    func isSuitable(for task: V6TaskDefinition) -> Bool {
        switch task.environmentCondition {
        case .wetSoil: !wetSoil
        case .insufficientLight: enoughLight
        case nil: true
        }
    }
}

nonisolated enum V6TaskAction: Sendable {
    case read
    case inspect
    case saveVirtualFinding(String)
    case saveRealRecord(UUID)
    case adjustEnvironment(isSuitable: Bool)
    case collectReward
    case advanceRecovery(isSuitable: Bool, duration: Double?)
}

nonisolated struct V6TaskClaim: Sendable {
    let key: String
    let reward: V6TaskReward
}

nonisolated enum V6TaskEngine {
    /// Commands operate on persisted instances; views and opening letters never
    /// manufacture a new task or credit points.
    @discardableResult
    static func apply(_ action: V6TaskAction, to task: inout V6TaskInstance,
                      now: Date = .now) -> V6TaskClaim? {
        func claim(_ action: String) -> V6TaskClaim? {
            task.definition.rewards[action].map { .init(key: "task:\(task.id):\(action)", reward: $0) }
        }
        switch action {
        case .read:
            if task.readAt == nil { task.readAt = now }
        case .inspect:
            if task.inspectedAt == nil { task.inspectedAt = now }
        case let .saveVirtualFinding(finding):
            guard task.definition.template == .observation, task.readAt != nil, task.isOpen,
                  (task.expiresAt ?? .distantFuture) > now,
                  task.virtualFinding == nil, task.realRecordID == nil else { return nil }
            let trimmed = finding.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            task.virtualFinding = String(trimmed.prefix(240)); task.completedAt = now
            return claim("observation")
        case let .saveRealRecord(id):
            guard task.definition.template == .observation, task.realRecordID == nil,
                  task.skippedAt == nil, task.expiredAt == nil,
                  (task.expiresAt ?? .distantFuture) > now else { return nil }
            task.realRecordID = id; task.completedAt = task.completedAt ?? now
            return claim("realRevisit")
        case let .adjustEnvironment(isSuitable):
            guard task.definition.template == .environmentAdjustment, isSuitable,
                  task.adjustedAt == nil else { return nil }
            task.adjustedAt = now; task.completedAt = now
            return claim("adjustment")
        case .collectReward:
            guard task.adjustedAt != nil else { return nil }
            task.rewardCollectedAt = task.rewardCollectedAt ?? now
        case let .advanceRecovery(isSuitable, override):
            guard task.rewardCollectedAt != nil, task.recoveredAt == nil else { return nil }
            guard isSuitable else { task.recoveryStartedAt = nil; return nil }
            guard let started = task.recoveryStartedAt else { task.recoveryStartedAt = now; return nil }
            let duration = override ?? task.definition.recoverySeconds ?? 86_400
            if now.timeIntervalSince(started) >= duration { task.recoveredAt = now }
        }
        return nil
    }
}
