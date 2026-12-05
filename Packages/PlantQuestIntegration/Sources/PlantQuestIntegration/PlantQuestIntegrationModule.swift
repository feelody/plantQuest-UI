import Foundation
import PlantQuestContracts
import PlantQuestBadges

public enum PlantQuestIntegrationModule {
    public static let contractVersion = ContractVersion.current

    public static func badgeCollectionItems(unlockedIDs: Set<String>) -> [BadgeCollectionItemSnapshot] {
        BadgeCatalog.standard.collectionItems(unlockedIDs: unlockedIDs)
    }

    public static func badgeCollectionItems(unlockedAtByID: [String: Date]) -> [BadgeCollectionItemSnapshot] {
        BadgeCatalog.standard.collectionItems(unlockedAtByID: unlockedAtByID)
    }
}
