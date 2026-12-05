import Foundation

nonisolated struct V6SpeciesLabel: Codable, Equatable {
    let speciesId: String
    let chineseName: String
    let scientificName: String
    let traitsToCheck: [String]
}

nonisolated struct V6RecognitionContract: Decodable {
    let version: String
    let labels: [V6SpeciesLabel]
    let confirmThreshold: Double
    let blockedSpeciesIds: [String]
    let minMargin: Double
    let maxEntropy: Double
    let candidateThreshold: Double
    let conflictThreshold: Double
    let photoEvidenceThreshold: Double
    let maxEvidenceRounds: Int
    let nonplantMaxPlantProbability: Double
    let notPlantCalibrated: Bool
    let organPixelThreshold: Double
    let supportedPixelClasses: [Int]
}

nonisolated struct V6RecognitionCandidate: Codable, Equatable {
    let species: V6SpeciesLabel
    let score: Double
}

nonisolated struct V6ConfirmedPlant: Codable, Equatable {
    let species: V6SpeciesLabel
    let score: Double
    let modelVersion: String
    let evidence: [String]
}

nonisolated enum V6PhotoQualityIssue: String, Error, Equatable {
    case invalidCrop, tooSmall, tooDark, tooBright, blurry, occluded

    var guidance: String {
        switch self {
        case .invalidCrop: "请重新框选画面中的植物。"
        case .tooSmall: "植物在画面中太小，请靠近一点再拍。"
        case .tooDark: "画面太暗，请移到明亮一些的位置。"
        case .tooBright: "画面过亮，请避开直射光再拍。"
        case .blurry: "轻点植物对焦，拿稳手机后再拍。"
        case .occluded: "离远一点，让整片叶子的边缘露出来，轻点叶片对焦后再拍。"
        }
    }
}

nonisolated struct V6PhotoPrediction {
    let photoID: UUID
    let scores: [Double]
    let plantProbability: Double
    let organConfidence: Double
    let hasLeaf: Bool
    let visibleFeatures: [String]
}

nonisolated enum V6RecognitionOutcome: Equatable {
    case confirmed(V6ConfirmedPlant)
    case needsEvidence(candidates: [V6RecognitionCandidate], prompt: String, asksDescription: Bool)
    case quality(V6PhotoQualityIssue, photoID: UUID)
    case notPlant
    case pending(candidates: [V6RecognitionCandidate])
}

/// Mirrors the V3 inference contract. Scores are already calibrated by the graph.
/// Observations typed by the child are archived, never treated as model evidence.
nonisolated enum V6RecognitionPolicy {
    static func evaluate(_ predictions: [V6PhotoPrediction], round: Int,
                         contract: V6RecognitionContract) -> V6RecognitionOutcome {
        let plantPhotos = predictions.filter { $0.plantProbability > contract.nonplantMaxPlantProbability }
        if contract.notPlantCalibrated, !predictions.isEmpty, plantPhotos.isEmpty { return .notPlant }
        let usable = plantPhotos.filter { $0.scores.count == contract.labels.count && !$0.scores.isEmpty }
        guard !usable.isEmpty else { return .pending(candidates: []) }
        let weights = usable.map { max(0.05, 0.9 * max(0.2, $0.organConfidence)) }
        let totalWeight = weights.reduce(0, +)
        var fused = contract.labels.indices.map { index in
            zip(usable, weights).reduce(0.0) { $0 + $1.0.scores[index] * $1.1 } / totalWeight
        }
        let strongTops = Set(usable.compactMap { prediction -> Int? in
            guard let index = prediction.scores.indices.max(by: { prediction.scores[$0] < prediction.scores[$1] }),
                  prediction.scores[index] >= contract.conflictThreshold else { return nil }
            return index
        })
        let conflicting = strongTops.count > 1 || plantPhotos.count != predictions.count
        if strongTops.count > 1 { fused = fused.map { $0 * 0.5 } }
        let ranked = fused.indices.sorted { fused[$0] > fused[$1] }
        let candidates = ranked.filter { fused[$0] >= contract.candidateThreshold }.prefix(5).map {
            V6RecognitionCandidate(species: contract.labels[$0], score: fused[$0])
        }
        guard let topIndex = ranked.first else { return .pending(candidates: []) }
        let top = contract.labels[topIndex]
        let evidencePhotos = usable.filter {
            $0.scores[topIndex] >= contract.photoEvidenceThreshold &&
            $0.scores[topIndex] == $0.scores.max()
        }
        let margin = fused[topIndex] - (ranked.count > 1 ? fused[ranked[1]] : 0)
        let sum = fused.reduce(0, +)
        let entropy = fused.count > 1 && sum > 0 ? fused.reduce(0.0) { value, score in
            let p = score / sum
            return p > 0 ? value - p * log(p) : value
        } / log(Double(fused.count)) : 0
        if !conflicting, fused[topIndex] >= contract.confirmThreshold,
           !contract.blockedSpeciesIds.contains(top.speciesId), !top.scientificName.isEmpty,
           margin >= contract.minMargin, entropy <= contract.maxEntropy, !evidencePhotos.isEmpty {
            var features = Array(Set(evidencePhotos.flatMap(\.visibleFeatures))).sorted()
            features.append("物种模型根据照片的整体外观作出判断，未核验具体叶形或花果特征")
            return .confirmed(.init(species: top, score: fused[topIndex], modelVersion: contract.version,
                                    evidence: features))
        }
        guard round < contract.maxEvidenceRounds, !candidates.isEmpty else { return .pending(candidates: candidates) }
        let asksDescription = round >= 2
        let prompt: String
        if asksDescription {
            let trait = top.traitsToCheck.isEmpty ? "植物的样子" : top.traitsToCheck[min(round, top.traitsToCheck.count - 1)]
            prompt = "看看\(trait)，用自己的话描述，再补一张照片。"
        } else if !usable.contains(where: \.hasLeaf) {
            prompt = "补拍一片完整叶子，让叶缘和叶脉留在画面里。"
        } else {
            prompt = "补拍整株植物，让枝干和叶片一起留在画面里。"
        }
        return .needsEvidence(candidates: candidates, prompt: prompt, asksDescription: asksDescription)
    }
}
