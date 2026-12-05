import Foundation

// Build from the repository root:
// xcrun swiftc -parse-as-library Tools/validate_knowledge_media.swift -o /tmp/validate_knowledge_media
// /tmp/validate_knowledge_media PlantQuest/Resources/plantquest-knowledge-media.json

@main
private enum KnowledgeMediaValidator {
    private static let organDetailTokens = [
        "leaf", "leaves", "flower", "fruit", "seed", "bud", "bark",
        "branch", "needle", "cone", "shoot", "catkin", "inflorescence",
        "samara", "follicle", "stem", "trunk",
    ]
    private static let contextOnlyTokens = [
        "habit", "whole", "group", "unspecified", "botanical-plate", "grove",
    ]
    private static let frozenPlantIDs: Set<String> = [
        "chinese-elm", "plane-tree", "ginkgo", "magnolia", "camphor",
        "osmanthus", "privet", "loquat", "cherry", "weeping-willow",
        "goldenrain-tree", "purpleleaf-plum", "japanese-maple", "deodar-cedar",
        "dawn-redwood", "southern-magnolia", "chinese-flowering-crabapple",
        "crape-myrtle", "chinese-holly", "oleander",
    ]

    static func main() throws {
        guard let inputPath = CommandLine.arguments.dropFirst().first else {
            throw ValidationError.missingInputPath
        }
        let data = try Data(contentsOf: URL(fileURLWithPath: inputPath))
        guard
            let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let schemaVersion = root["schemaVersion"] as? Int,
            schemaVersion == 1,
            let items = root["items"] as? [[String: Any]]
        else {
            throw ValidationError.invalidSchema
        }

        var issues: [String] = []
        let plantIDs = Set(items.compactMap { $0["plantID"] as? String })
        let candidateIDs = items.compactMap { $0["candidateID"] as? String }
        if plantIDs != frozenPlantIDs {
            issues.append("候选植物必须覆盖冻结的 20 种植物")
        }
        if candidateIDs.count != Set(candidateIDs).count {
            issues.append("candidateID 必须唯一")
        }

        let organDetailPlantIDs = Set(items.compactMap { item -> String? in
            guard
                item["status"] as? String == "shortlisted",
                let plantID = item["plantID"] as? String,
                let organPart = item["organPart"] as? String,
                Self.isOrganDetail(organPart)
            else { return nil }
            return plantID
        })
        if organDetailPlantIDs != frozenPlantIDs {
            let missing = frozenPlantIDs.subtracting(organDetailPlantIDs).sorted()
            issues.append("每种植物至少需要一张已初筛的器官细节图，缺少：\(missing.joined(separator: ", "))")
        }

        for item in items {
            let candidateID = item["candidateID"] as? String ?? "<missing>"
            let requiredStrings = ["plantID", "organPart", "sourcePageURL", "sourceTitle", "creator", "license", "status", "note"]
            for key in requiredStrings {
                guard
                    let value = item[key] as? String,
                    !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                else {
                    issues.append("\(candidateID) 缺少 \(key)")
                    continue
                }
            }
            guard let page = item["sourcePageURL"] as? String, page.hasPrefix("https://") else {
                issues.append("\(candidateID) 的 sourcePageURL 必须是 HTTPS")
                continue
            }
            let status = item["status"] as? String
            if status == "shortlisted", !item.keys.contains("originalFileURL") {
                issues.append("\(candidateID) 的 originalFileURL 必须显式登记")
            }
            if let originalFileURL = item["originalFileURL"] as? String,
                !originalFileURL.hasPrefix("https://")
            {
                issues.append("\(candidateID) 的 originalFileURL 必须是 HTTPS")
            }
            if let sha256 = item["sha256"] as? String,
                sha256.count != 64 || sha256.range(of: "^[0-9a-fA-F]{64}$", options: .regularExpression) == nil
            {
                issues.append("\(candidateID) 的 sha256 格式无效")
            }
            if let localPath = item["localPath"] as? String,
                !FileManager.default.fileExists(atPath: localPath)
            {
                issues.append("\(candidateID) 的 localPath 不存在：\(localPath)")
            }
        }

        if !issues.isEmpty {
            throw ValidationError.issues(issues)
        }
        print("Validated schema 1: \(items.count) network media candidates across \(plantIDs.count) plants; organ-detail coverage \(organDetailPlantIDs.count)/\(frozenPlantIDs.count)")
    }

    private static func isOrganDetail(_ organPart: String) -> Bool {
        let normalized = organPart.lowercased()
        guard !contextOnlyTokens.contains(where: normalized.contains) else { return false }
        return organDetailTokens.contains(where: normalized.contains)
    }
}

private enum ValidationError: Error, CustomStringConvertible {
    case missingInputPath
    case invalidSchema
    case issues([String])

    var description: String {
        switch self {
        case .missingInputPath:
            "missing input path"
        case .invalidSchema:
            "invalid knowledge media schema"
        case let .issues(issues):
            issues.joined(separator: "\n")
        }
    }
}
