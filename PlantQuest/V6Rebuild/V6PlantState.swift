import Foundation

nonisolated enum V6PlantPhotoScope: String, Codable, Sendable {
    case unknown, organDetail, branch, wholePlant
}

nonisolated struct V6PlantStateAnalysis: Codable, Equatable, Sendable {
    struct Finding: Codable, Equatable, Sendable {
        let label: String
        let probability: Double
        let present: Bool
    }
    let photoID: UUID
    let speciesID: String
    let modelVersion: String
    let scope: V6PlantPhotoScope
    let findings: [Finding]
    let abstainedLabels: [String]
    var suggestedFindings: [Finding]? = nil

    var visibleLabels: [String] { findings.filter(\.present).map(\.label) }
    var suggestedLabels: [String] { (suggestedFindings ?? []).filter(\.present).map(\.label) }
}

nonisolated struct V6PlantStateContract: Codable, Sendable {
    struct Threshold: Codable, Sendable {
        struct Directions: Codable, Sendable { let present: Bool; let absent: Bool }
        let productionEnabled: Bool
        let positive: Double?
        let negative: Double?
        let visibility: Double?
        var enabledDirections: Directions? = nil
        var candidateDirections: Directions? = nil
    }
    static let labelOrder = ["leaf.new_growth", "leaf.mature", "leaf.colored", "canopy.leafless", "flower.bud", "flower.open", "flower.spent", "fruit.developing", "fruit.mature", "seed.seedhead", "seed.dispersing", "color.green", "color.yellow_green", "color.yellow", "color.red_orange", "color.brown"]
    static let visibilityOrder = ["leaf", "canopy", "flower", "fruit", "seedhead", "shoot"]
    let version: String
    let modelVersion: String
    let labels: [String]
    let visibilityLabels: [String]
    let requiredVisibility: [String: String]
    let speciesLabels: [String: [String]]
    let thresholds: [String: Threshold]
    let stageMappings: [String: [String: String]]
    let enabledLabelsBySpecies: [String: [String]]
    var bySpecies: [String: [String: Threshold]]? = nil

    var isEnabled: Bool { enabledLabelsBySpecies.values.contains { !$0.isEmpty } }
    func canAnalyze(_ species: String) -> Bool {
        enabledLabelsBySpecies[species]?.isEmpty == false || bySpecies?[species]?.values.contains { $0.candidateDirections?.present == true } == true
    }
    var hasRunnableLabels: Bool { speciesLabels.keys.contains(where: canAnalyze) }

    func validate() throws {
        guard version == "plantquest-state-v1", !modelVersion.isEmpty,
              labels == Self.labelOrder, visibilityLabels == Self.visibilityOrder,
              Set(thresholds.keys) == Set(labels), Set(requiredVisibility.keys) == Set(labels) else {
            throw V6PlantStateError.invalidContract
        }
        for label in labels {
            guard let organ = requiredVisibility[label], visibilityLabels.contains(organ), let threshold = thresholds[label] else {
                throw V6PlantStateError.invalidContract
            }
            if threshold.productionEnabled {
                guard modelVersion != "not-installed", let positive = threshold.positive,
                      let negative = threshold.negative, let visibility = threshold.visibility,
                      [positive, negative, visibility].allSatisfy({ $0.isFinite && (0...1).contains($0) }),
                      negative < positive else { throw V6PlantStateError.invalidContract }
            }
        }
        guard Set(enabledLabelsBySpecies.keys).isSubset(of: Set(speciesLabels.keys)) else { throw V6PlantStateError.invalidContract }
        for (species, enabled) in enabledLabelsBySpecies {
            guard Set(enabled).count == enabled.count,
                  Set(enabled).isSubset(of: Set(speciesLabels[species, default: []])),
                  enabled.allSatisfy({ (bySpecies?[species]?[$0] ?? thresholds[$0])?.productionEnabled == true }) else { throw V6PlantStateError.invalidContract }
        }
        for (species, supported) in speciesLabels {
            guard !species.isEmpty, Set(supported).isSubset(of: Set(labels)), Set(supported).count == supported.count,
                  Set(stageMappings[species, default: [:]].keys).isSubset(of: Set(supported)) else {
                throw V6PlantStateError.invalidContract
            }
        }
        if let bySpecies {
            guard Set(bySpecies.keys).isSubset(of: Set(speciesLabels.keys)) else { throw V6PlantStateError.invalidContract }
            for (species, settings) in bySpecies {
                guard Set(settings.keys).isSubset(of: Set(labels)) else { throw V6PlantStateError.invalidContract }
                for (label, setting) in settings {
                    if setting.productionEnabled {
                        guard modelVersion != "not-installed", let directions = setting.enabledDirections,
                              directions.present || directions.absent else { throw V6PlantStateError.invalidContract }
                    } else if setting.enabledDirections?.present == true || setting.enabledDirections?.absent == true {
                        throw V6PlantStateError.invalidContract
                    }
                    let present = setting.enabledDirections?.present == true || setting.candidateDirections?.present == true
                    let absent = setting.enabledDirections?.absent == true
                    if present || absent {
                        guard speciesLabels[species, default: []].contains(label),
                              let visibility = setting.visibility, visibility.isFinite, (0...1).contains(visibility) else { throw V6PlantStateError.invalidContract }
                    }
                    if present { guard let value = setting.positive, value.isFinite, (0...1).contains(value) else { throw V6PlantStateError.invalidContract } }
                    if absent { guard let value = setting.negative, value.isFinite, (0...1).contains(value) else { throw V6PlantStateError.invalidContract } }
                    if let positive = setting.positive, let negative = setting.negative, negative >= positive { throw V6PlantStateError.invalidContract }
                }
            }
        }
    }

    func evaluate(photoID: UUID, speciesID: String, scope: V6PlantPhotoScope,
                  logits: [Double], visibilityLogits: [Double]) throws -> V6PlantStateAnalysis {
        try validate()
        guard logits.count == labels.count, visibilityLogits.count == visibilityLabels.count,
              (logits + visibilityLogits).allSatisfy(\.isFinite) else { throw V6PlantStateError.invalidOutput }
        let supported = Set(speciesLabels[speciesID, default: []])
        var findings: [V6PlantStateAnalysis.Finding] = []
        var suggestions: [V6PlantStateAnalysis.Finding] = []
        var abstained: [String] = []
        for (index, label) in labels.enumerated() where supported.contains(label) {
            guard let threshold = bySpecies?[speciesID]?[label] ?? thresholds[label] else { continue }
            let enabled = enabledLabelsBySpecies[speciesID, default: []].contains(label) && threshold.productionEnabled
            let presentAllowed = enabled && (threshold.enabledDirections?.present ?? true)
            let absentAllowed = enabled && (threshold.enabledDirections?.absent ?? true)
            let suggestAllowed = !presentAllowed && threshold.candidateDirections?.present == true
            guard presentAllowed || absentAllowed || suggestAllowed else { continue }
            guard label != "canopy.leafless" || scope == .wholePlant || scope == .branch,
                  let organ = requiredVisibility[label], let organIndex = visibilityLabels.firstIndex(of: organ),
                  let visibility = threshold.visibility, sigmoid(visibilityLogits[organIndex]) >= visibility else {
                abstained.append(label)
                continue
            }
            let probability = sigmoid(logits[index])
            if presentAllowed, let positive = threshold.positive, probability >= positive {
                findings.append(.init(label: label, probability: probability, present: true))
            } else if absentAllowed, let negative = threshold.negative, probability <= negative {
                findings.append(.init(label: label, probability: probability, present: false))
            } else {
                abstained.append(label)
                if suggestAllowed, scope != .unknown, let positive = threshold.positive, probability >= positive {
                    suggestions.append(.init(label: label, probability: probability, present: true))
                }
            }
        }
        return .init(photoID: photoID, speciesID: speciesID, modelVersion: modelVersion, scope: scope,
                     findings: findings, abstainedLabels: abstained, suggestedFindings: suggestions.isEmpty ? nil : suggestions)
    }

    private func sigmoid(_ value: Double) -> Double {
        value >= 0 ? 1 / (1 + exp(-value)) : exp(value) / (1 + exp(value))
    }
}

nonisolated enum V6PlantStateError: Error {
    case invalidContract, invalidOutput
}

/// Maps visible findings to existing artwork, without reducing the archived
/// multi-label observation to a single irreversible life-cycle state.
nonisolated enum V6PlantStateMapping {
    static func stages(_ analysis: V6PlantStateAnalysis, plant: V6PlantDefinition,
                       contract: V6PlantStateContract) -> [String] {
        guard plant.modelIDs.contains(analysis.speciesID) else { return [] }
        let mappings = contract.stageMappings[analysis.speciesID, default: [:]]
        var result: [String] = []
        for finding in analysis.findings.filter(\.present).sorted(by: { $0.probability > $1.probability }) {
            if let id = mappings[finding.label], !result.contains(id),
               plant.twinStages?.contains(where: { $0.id == id && $0.referenceOnly != true }) == true {
                result.append(id)
            }
        }
        return result
    }

    static func bundledContract() -> V6PlantStateContract? {
        guard let url = Bundle.main.url(forResource: "plant-state-contract", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let contract = try? JSONDecoder().decode(V6PlantStateContract.self, from: data),
              (try? contract.validate()) != nil else { return nil }
        return contract
    }
}

nonisolated enum V6PlantStateText {
    static let names = ["leaf.new_growth": "可见新梢或新叶", "leaf.mature": "可见成熟叶片", "leaf.colored": "可见转色叶片",
        "canopy.leafless": "所拍树冠或枝条无叶", "flower.bud": "可见花苞", "flower.open": "可见开放的花",
        "flower.spent": "可见花后残花", "fruit.developing": "可见发育中的果实", "fruit.mature": "可见成熟果实",
        "seed.seedhead": "可见白色种子头", "seed.dispersing": "可见种子正在散落", "color.green": "叶片呈绿色",
        "color.yellow_green": "叶片呈黄绿色", "color.yellow": "叶片呈黄色", "color.red_orange": "叶片呈红橙色", "color.brown": "叶片呈褐色"]
    static func suggestionSummary(_ photos: [V6PlantStateAnalysis]) -> String {
        let labels = Set(photos.flatMap(\.suggestedLabels)).subtracting(photos.flatMap(\.visibleLabels)).sorted()
        return labels.compactMap { names[$0] }.joined(separator: "、")
    }
    static func summary(_ photos: [V6PlantStateAnalysis]) -> String {
        let labels = Set(photos.flatMap(\.visibleLabels)).sorted()
        return labels.compactMap { names[$0] }.joined(separator: "、")
    }
}

/// Comparison describes the two photographed views, never the entire plant.
/// Unknown labels and changes of model version cannot imply disappearance.
nonisolated struct V6PlantStateComparison: Codable, Equatable, Sendable {
    let previousPhotoID: UUID
    let addedLabels: [String]
    let noLongerVisibleLabels: [String]

    static func compare(previous: V6PlantStateAnalysis, current: V6PlantStateAnalysis) -> Self? {
        guard previous.speciesID == current.speciesID, previous.modelVersion == current.modelVersion else { return nil }
        let older = Dictionary(previous.findings.map { ($0.label, $0.present) }, uniquingKeysWith: { _, new in new })
        var added: [String] = [], removed: [String] = []
        for finding in current.findings {
            guard let before = older[finding.label], before != finding.present else { continue }
            if finding.present { added.append(finding.label) }
            else { removed.append(finding.label) }
        }
        guard !added.isEmpty || !removed.isEmpty else { return nil }
        return .init(previousPhotoID: previous.photoID, addedLabels: added.sorted(), noLongerVisibleLabels: removed.sorted())
    }

    var summary: String {
        var parts: [String] = []
        let added = addedLabels.compactMap { V6PlantStateText.names[$0] }.joined(separator: "、")
        let removed = noLongerVisibleLabels.compactMap { V6PlantStateText.names[$0] }.joined(separator: "、")
        if !added.isEmpty { parts.append("本次照片新看到 · " + added) }
        if !removed.isEmpty { parts.append("上次照片中的这些现象，本次未见 · " + removed) }
        return parts.joined(separator: "\n")
    }
}
