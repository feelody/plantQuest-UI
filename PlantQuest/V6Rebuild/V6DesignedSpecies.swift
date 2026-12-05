import Foundation

/// The recognition catalog and the designed garden catalog are separate.
/// Explicit model IDs map confirmed taxa into product groups. The archive
/// retains the precise recognition label; group artwork is a species reference.
enum V6DesignedSpecies {
    static func gardenKind(for modelSpeciesID: String) -> V6GardenObjectKind? {
        guard let definition = V6ContentCatalog.shared.plant(modelSpeciesID),
              definition.capabilities.recognition, definition.capabilities.planting,
              definition.modelIDs.contains(modelSpeciesID) else { return nil }
        return V6GardenObjectKind(rawValue: definition.id)
    }
}

struct V6RecognitionReceipt {
    let archiveID: UUID
    let rewardedSeed: V6GardenObjectKind?
}
