import Foundation

@main
struct RecognitionPolicyChecks {
    static func main() throws {
        let contractURL = URL(fileURLWithPath: CommandLine.arguments[1])
        let contract = try JSONDecoder().decode(V6RecognitionContract.self, from: Data(contentsOf: contractURL))
        func prediction(_ speciesID: String, score: Double = 0.99, plant: Double = 1) -> V6PhotoPrediction {
            let index = contract.labels.firstIndex { $0.speciesId == speciesID }!
            var scores = [Double](repeating: (1 - score) / Double(contract.labels.count - 1), count: contract.labels.count)
            scores[index] = score
            return .init(photoID: UUID(), scores: scores, plantProbability: plant, organConfidence: 0.9,
                         hasLeaf: true, visibleFeatures: ["叶片区域"])
        }
        let ginkgo = prediction("ginkgo_biloba")
        guard case .confirmed(let confirmed) = V6RecognitionPolicy.evaluate([ginkgo], round: 0, contract: contract) else {
            fatalError("Calibrated ginkgo must confirm")
        }
        precondition(confirmed.species.speciesId == "ginkgo_biloba")
        let weak = prediction("ginkgo_biloba", score: 0.90)
        guard case .needsEvidence = V6RecognitionPolicy.evaluate([weak], round: 0, contract: contract) else {
            fatalError("Below 0.905 needs evidence")
        }
        guard case .pending = V6RecognitionPolicy.evaluate([weak], round: 3, contract: contract) else {
            fatalError("Exhausted evidence must remain pending")
        }
        guard case .needsEvidence = V6RecognitionPolicy.evaluate([prediction("rosa_chinensis")], round: 0, contract: contract) else {
            fatalError("Blocked rose must not confirm")
        }
        guard case .needsEvidence = V6RecognitionPolicy.evaluate([ginkgo, prediction("cinnamomum_camphora")], round: 1, contract: contract) else {
            fatalError("Strong contradictory photos must not confirm")
        }
        let nonplant = prediction("ginkgo_biloba", plant: 0.01)
        precondition(V6RecognitionPolicy.evaluate([nonplant], round: 0, contract: contract) == .notPlant)
        guard case .needsEvidence = V6RecognitionPolicy.evaluate([ginkgo, nonplant], round: 1, contract: contract) else {
            fatalError("Mixed nonplant evidence must not confirm")
        }
        guard case .confirmed = V6RecognitionPolicy.evaluate([ginkgo, prediction("ginkgo_biloba")], round: 1, contract: contract) else {
            fatalError("Consistent supporting photos should confirm")
        }
        for id in ["prunus_serrulata", "acer_palmatum", "acer_buergerianum"] {
            guard case .confirmed(let result) = V6RecognitionPolicy.evaluate([prediction(id)], round: 0, contract: contract),
                  result.species.speciesId == id else { fatalError("Supported taxon must retain precise identity: \(id)") }
            guard case .needsEvidence = V6RecognitionPolicy.evaluate([prediction(id, score: 0.90)], round: 0, contract: contract) else {
                fatalError("Mapping must not lower confirmation threshold: \(id)")
            }
        }
        print("14 recognition policy checks passed")
    }
}
