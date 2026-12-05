import Foundation

public enum PlantingIneligibilityReason: String, Codable, Hashable, Sendable {
    case identityNotConfirmed
    case noVerifiedKnowledge
    case plantNotSupported
}

public enum PlantingEligibility: Codable, Hashable, Sendable {
    case eligible
    case ineligible(PlantingIneligibilityReason)
}

public struct PlantMasterySnapshot: Codable, Hashable, Sendable {
    public let studentID: StudentID
    public let plantID: PlantID
    public let mastery: ProgressFraction
    public let unlockedKnowledgeUnitIDs: [KnowledgeUnitID]
    public let plantingEligibility: PlantingEligibility
    public let maximumGardenGrowthStage: Int
    public let updatedAt: Date

    public init(
        studentID: StudentID,
        plantID: PlantID,
        mastery: ProgressFraction,
        unlockedKnowledgeUnitIDs: [KnowledgeUnitID],
        plantingEligibility: PlantingEligibility,
        maximumGardenGrowthStage: Int,
        updatedAt: Date
    ) {
        precondition(maximumGardenGrowthStage >= 0)
        self.studentID = studentID
        self.plantID = plantID
        self.mastery = mastery
        self.unlockedKnowledgeUnitIDs = unlockedKnowledgeUnitIDs
        self.plantingEligibility = plantingEligibility
        self.maximumGardenGrowthStage = maximumGardenGrowthStage
        self.updatedAt = updatedAt
    }
}

public struct KnowledgeSummary: Codable, Hashable, Sendable {
    public let studentID: StudentID
    public let verifiedPlantCount: Int
    public let unlockedKnowledgeUnitCount: Int
    public let memoryTreeCount: Int
    public let updatedAt: Date

    public init(
        studentID: StudentID,
        verifiedPlantCount: Int,
        unlockedKnowledgeUnitCount: Int,
        memoryTreeCount: Int,
        updatedAt: Date
    ) {
        precondition(verifiedPlantCount >= 0 && unlockedKnowledgeUnitCount >= 0 && memoryTreeCount >= 0)
        self.studentID = studentID
        self.verifiedPlantCount = verifiedPlantCount
        self.unlockedKnowledgeUnitCount = unlockedKnowledgeUnitCount
        self.memoryTreeCount = memoryTreeCount
        self.updatedAt = updatedAt
    }
}

public struct ExperienceProgressSnapshot: Codable, Hashable, Sendable {
    public let studentID: StudentID
    public let level: StudentLevel
    public let totalExperience: ExperienceAmount
    public let progressToNextLevel: ProgressFraction
    public let updatedAt: Date

    public init(
        studentID: StudentID,
        level: StudentLevel,
        totalExperience: ExperienceAmount,
        progressToNextLevel: ProgressFraction,
        updatedAt: Date
    ) {
        self.studentID = studentID
        self.level = level
        self.totalExperience = totalExperience
        self.progressToNextLevel = progressToNextLevel
        self.updatedAt = updatedAt
    }
}

public struct PointBalanceSnapshot: Codable, Hashable, Sendable {
    public let studentID: StudentID
    public let available: PointAmount
    public let reserved: PointAmount
    public let updatedAt: Date

    public init(
        studentID: StudentID,
        available: PointAmount,
        reserved: PointAmount,
        updatedAt: Date
    ) {
        self.studentID = studentID
        self.available = available
        self.reserved = reserved
        self.updatedAt = updatedAt
    }
}

public struct RevisitContributionSnapshot: Codable, Hashable, Sendable {
    public let studentID: StudentID
    public let completedCount: Int
    public let earnedExperience: ExperienceAmount
    public let earnedPoints: PointAmount
    public let updatedAt: Date

    public init(studentID: StudentID, completedCount: Int, earnedExperience: ExperienceAmount,
                earnedPoints: PointAmount, updatedAt: Date) {
        precondition(completedCount >= 0)
        self.studentID = studentID
        self.completedCount = completedCount
        self.earnedExperience = earnedExperience
        self.earnedPoints = earnedPoints
        self.updatedAt = updatedAt
    }
}

public struct BadgeSummaryItem: Codable, Hashable, Sendable {
    public let badgeID: BadgeID
    public let displayName: String
    public let summary: String
    public let artworkKey: String?
    public let unlockedAt: Date

    public init(
        badgeID: BadgeID,
        displayName: String,
        summary: String,
        artworkKey: String? = nil,
        unlockedAt: Date
    ) {
        self.badgeID = badgeID
        self.displayName = displayName
        self.summary = summary
        self.artworkKey = artworkKey
        self.unlockedAt = unlockedAt
    }
}

public struct BadgeSummary: Codable, Hashable, Sendable {
    public let studentID: StudentID
    public let earnedCount: Int
    public let earnedBadges: [BadgeSummaryItem]
    public let updatedAt: Date

    public init(
        studentID: StudentID,
        earnedCount: Int,
        earnedBadges: [BadgeSummaryItem],
        updatedAt: Date
    ) {
        precondition(earnedCount >= earnedBadges.count)
        self.studentID = studentID
        self.earnedCount = earnedCount
        self.earnedBadges = earnedBadges
        self.updatedAt = updatedAt
    }
}

public enum BadgeCollectionCategory: String, Codable, CaseIterable, Hashable, Sendable {
    case album
    case knowledgeExpert
    case milestone
    case classic
}

public enum BadgeCollectionAvailability: String, Codable, Hashable, Sendable {
    case active
    case awaitingEventContract
}

public struct BadgeCollectionItemSnapshot: Codable, Hashable, Sendable {
    public let badgeID: BadgeID
    public let displayName: String
    public let summary: String
    public let artworkKey: String?
    public let category: BadgeCollectionCategory
    public let availability: BadgeCollectionAvailability
    public let currentValue: Int
    public let targetValue: Int
    public let unlockedAt: Date?

    public init(
        badgeID: BadgeID,
        displayName: String,
        summary: String,
        artworkKey: String? = nil,
        category: BadgeCollectionCategory,
        availability: BadgeCollectionAvailability,
        currentValue: Int,
        targetValue: Int,
        unlockedAt: Date?
    ) {
        precondition(currentValue >= 0 && targetValue > 0)
        precondition(currentValue <= targetValue)
        self.badgeID = badgeID
        self.displayName = displayName
        self.summary = summary
        self.artworkKey = artworkKey
        self.category = category
        self.availability = availability
        self.currentValue = currentValue
        self.targetValue = targetValue
        self.unlockedAt = unlockedAt
    }

    public var isUnlocked: Bool {
        unlockedAt != nil
    }

    public var progress: ProgressFraction {
        ProgressFraction(rawValue: Double(currentValue) / Double(targetValue))!
    }
}

public struct BadgeCollectionSnapshot: Codable, Hashable, Sendable {
    public let studentID: StudentID
    public let items: [BadgeCollectionItemSnapshot]
    public let updatedAt: Date

    public init(
        studentID: StudentID,
        items: [BadgeCollectionItemSnapshot],
        updatedAt: Date
    ) {
        precondition(Set(items.map(\.badgeID)).count == items.count)
        self.studentID = studentID
        self.items = items
        self.updatedAt = updatedAt
    }

    public var earnedCount: Int {
        items.lazy.filter(\.isUnlocked).count
    }
}

public struct GardenPlantInstanceSummary: Codable, Hashable, Sendable {
    public let instanceID: GardenPlantInstanceID
    public let plantID: PlantID
    public let plotID: GardenPlotID
    public let displayName: String
    public let growthStage: Int
    public let position: GardenPosition

    public init(
        instanceID: GardenPlantInstanceID,
        plantID: PlantID,
        plotID: GardenPlotID,
        displayName: String,
        growthStage: Int,
        position: GardenPosition
    ) {
        precondition(growthStage >= 0)
        self.instanceID = instanceID
        self.plantID = plantID
        self.plotID = plotID
        self.displayName = displayName
        self.growthStage = growthStage
        self.position = position
    }
}

public struct GardenPreview: Codable, Hashable, Sendable {
    public let studentID: StudentID
    public let plantCount: Int
    public let visiblePlants: [GardenPlantInstanceSummary]
    public let themeKey: String?
    public let updatedAt: Date

    public init(
        studentID: StudentID,
        plantCount: Int,
        visiblePlants: [GardenPlantInstanceSummary],
        themeKey: String? = nil,
        updatedAt: Date
    ) {
        precondition(plantCount >= visiblePlants.count)
        self.studentID = studentID
        self.plantCount = plantCount
        self.visiblePlants = visiblePlants
        self.themeKey = themeKey
        self.updatedAt = updatedAt
    }
}

public enum GardenPublicVisibility: String, Codable, Hashable, Sendable {
    case classmates
    case hidden
}

public struct StudentPublicSettingsSnapshot: Codable, Hashable, Sendable {
    public let studentID: StudentID
    public let gardenVisibility: GardenPublicVisibility
    public let hiddenBadgeIDs: Set<BadgeID>
    public let pinnedBadgeID: BadgeID?
    public let updatedAt: Date

    public init(
        studentID: StudentID,
        gardenVisibility: GardenPublicVisibility,
        hiddenBadgeIDs: Set<BadgeID>,
        pinnedBadgeID: BadgeID?,
        updatedAt: Date
    ) {
        self.studentID = studentID
        self.gardenVisibility = gardenVisibility
        self.hiddenBadgeIDs = hiddenBadgeIDs
        self.pinnedBadgeID = pinnedBadgeID
        self.updatedAt = updatedAt
    }
}

/// The only read model permitted to leave the public-profile module.
/// Point balances are intentionally absent from this type.
public struct StudentPublicProfileSnapshot: Codable, Hashable, Sendable {
    public let studentID: StudentID
    public let level: StudentLevel
    public let experienceProgress: ProgressFraction
    public let badgeCount: Int
    public let featuredBadges: [BadgeSummaryItem]
    public let gardenPreview: GardenPreview?
    public let updatedAt: Date

    public init(
        studentID: StudentID,
        level: StudentLevel,
        experienceProgress: ProgressFraction,
        badgeCount: Int,
        featuredBadges: [BadgeSummaryItem],
        gardenPreview: GardenPreview?,
        updatedAt: Date
    ) {
        precondition(badgeCount >= featuredBadges.count)
        self.studentID = studentID
        self.level = level
        self.experienceProgress = experienceProgress
        self.badgeCount = badgeCount
        self.featuredBadges = featuredBadges
        self.gardenPreview = gardenPreview
        self.updatedAt = updatedAt
    }
}
