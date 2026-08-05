import Foundation

struct ContentCatalog: Codable, Equatable {
    let schemaVersion: Int
    let quests: [Quest]
    let plants: [PlantProfile]
}

enum LocalContentCatalog {
    static let supportedSchemaVersion = 1

    static func load(bundle: Bundle = .plantQuestModule) -> ContentCatalog? {
        let candidateURLs = [
            bundle.url(
                forResource: "plantquest-content",
                withExtension: "json",
                subdirectory: "Resources"
            ),
            bundle.url(
                forResource: "plantquest-content",
                withExtension: "json"
            )
        ]

        for case let url? in candidateURLs {
            guard
                let data = try? Data(contentsOf: url),
                let catalog = try? decode(data)
            else { continue }

            let bundledIDs = Set(catalog.plants.map(\.id))
            let supplementalPlants = CampusPlantSupplement.profiles.filter {
                !bundledIDs.contains($0.id)
            }
            let enrichedCatalog = ContentCatalog(
                schemaVersion: catalog.schemaVersion,
                quests: catalog.quests,
                plants: catalog.plants + supplementalPlants
            )
            guard validationIssues(in: enrichedCatalog).isEmpty else { continue }
            return enrichedCatalog
        }
        return nil
    }

    static func decode(_ data: Data) throws -> ContentCatalog {
        let catalog = try JSONDecoder().decode(ContentCatalog.self, from: data)
        let issues = validationIssues(in: catalog)
        guard issues.isEmpty else {
            throw ContentCatalogError.invalid(issues)
        }
        return catalog
    }

    static func validationIssues(in catalog: ContentCatalog) -> [String] {
        var issues: [String] = []
        let questIDs = catalog.quests.map(\.id)
        let plantIDs = catalog.plants.map(\.id)
        let questIDSet = Set(questIDs)
        let plantIDSet = Set(plantIDs)

        if catalog.schemaVersion != supportedSchemaVersion {
            issues.append("不支持的内容版本：\(catalog.schemaVersion)")
        }
        if questIDs.isEmpty || Set(questIDs).count != questIDs.count {
            issues.append("案件 ID 必须存在且保持唯一")
        }
        if plantIDs.isEmpty || Set(plantIDs).count != plantIDs.count {
            issues.append("植物 ID 必须存在且保持唯一")
        }

        for quest in catalog.quests {
            let evidenceIDs = Set(quest.evidence.map(\.id))
            let suspectIDs = Set(quest.suspects.map(\.id))

            if !suspectIDs.contains(quest.recommendedSuspectID) {
                issues.append("\(quest.id) 的推荐嫌疑对象不存在")
            }
            if !Set(quest.plantIDs).isSubset(of: plantIDSet) {
                issues.append("\(quest.id) 引用了不存在的植物")
            }
            if !Set(quest.hostCandidateIDs).isSubset(of: plantIDSet) {
                issues.append("\(quest.id) 的宿主候选不存在")
            }
            if
                let hostID = quest.recommendedHostPlantID,
                !quest.hostCandidateIDs.contains(hostID)
            {
                issues.append("\(quest.id) 的推荐宿主不在候选列表中")
            }
            if quest.inferences.contains(where: {
                !evidenceIDs.contains($0.evidenceID)
                    || !suspectIDs.contains($0.suspectID)
            }) {
                issues.append("\(quest.id) 的证据推理引用无效")
            }
        }

        for plant in catalog.plants {
            if !Set(plant.relatedQuestIDs).isSubset(of: questIDSet) {
                issues.append("\(plant.id) 引用了不存在的案件")
            }
            for questID in plant.relatedQuestIDs {
                if
                    let quest = catalog.quests.first(where: { $0.id == questID }),
                    !quest.plantIDs.contains(plant.id)
                {
                    issues.append("\(plant.id) 与 \(questID) 的关联不是双向的")
                }
            }
        }

        return issues
    }
}

enum ContentCatalogError: Error, Equatable {
    case invalid([String])
}

private final class PlantQuestBundleToken: NSObject {}

private extension Bundle {
    static var plantQuestModule: Bundle {
        Bundle(for: PlantQuestBundleToken.self)
    }
}
