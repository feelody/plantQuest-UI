import Foundation

/// A fixed teaching fixture, sharing the real recognizer's request/result API.
/// No model inference, camera access or claimed model scores in the example UI.
nonisolated struct V6ExampleRecognizer: V6PlantRecognizing {
    var leafPhotoWasRetaken = false
    static let species = V6SpeciesLabel(speciesId: "ginkgo_biloba", chineseName: "银杏",
                                        scientificName: "Ginkgo biloba", traitsToCheck: [])
    func recognize(photos: [V6RecognitionInput], evidenceRound: Int) async throws -> V6RecognitionOutcome {
        try await Task.sleep(for: .milliseconds(350))
        if evidenceRound == 0 {
            return .needsEvidence(candidates: [], prompt: "叶子是辨认植物的重要线索。拍清叶子的形状、边缘和叶脉，再结合整株照片，能帮助我们分辨它是哪种植物。", asksDescription: false)
        }
        guard leafPhotoWasRetaken else {
            guard let leaf = photos.last else { return .pending(candidates: []) }
            return .quality(.blurry, photoID: leaf.photoID)
        }
        return .confirmed(.init(species: Self.species, score: 1, modelVersion: "example-fixture-v1",
                                evidence: ["结合整株与叶片照片判断整体外观", "具体叶形、叶脉不作为模型已核验的证据"]))
    }
}
