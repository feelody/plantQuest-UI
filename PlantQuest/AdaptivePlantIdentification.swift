import Foundation

/// Chooses the next useful field observation from the differences between the
/// current campus-plant candidates. Photo capture preserves the scene; this
/// engine deliberately reasons only from observations entered by the student.
struct AdaptivePlantIdentification {
    struct CandidateMatch: Identifiable, Equatable {
        let plant: PlantProfile
        let matchingTraits: Int
        let conflictingTraits: Int

        var id: String { plant.id }
    }

    let candidates: [PlantProfile]
    let observations: [String: String]
    let selectedPlantID: String?

    private static let observationPriority: [PlantRecognitionTrait: Int] = [
        .leafShape: 50,
        .leafArrangement: 44,
        .leafMargin: 40,
        .leafVein: 32,
        .bark: 22
    ]

    var observedTraits: [PlantRecognitionTrait] {
        PlantRecognitionTrait.allCases.filter {
            observations[$0.rawValue] != nil
        }
    }

    var viableCandidates: [PlantProfile] {
        let exactMatches = candidates.filter { plant in
            observedTraits.allSatisfy { trait in
                observations[trait.rawValue] == trait.value(for: plant)
            }
        }
        return exactMatches.isEmpty ? rankedCandidates.map(\.plant) : exactMatches
    }

    var rankedCandidates: [CandidateMatch] {
        candidates
            .map { plant in
                var matches = 0
                var conflicts = 0
                for trait in observedTraits {
                    if observations[trait.rawValue] == trait.value(for: plant) {
                        matches += 1
                    } else {
                        conflicts += 1
                    }
                }
                return CandidateMatch(
                    plant: plant,
                    matchingTraits: matches,
                    conflictingTraits: conflicts
                )
            }
            .sorted { lhs, rhs in
                if lhs.conflictingTraits != rhs.conflictingTraits {
                    return lhs.conflictingTraits < rhs.conflictingTraits
                }
                if lhs.matchingTraits != rhs.matchingTraits {
                    return lhs.matchingTraits > rhs.matchingTraits
                }
                if lhs.plant.id == selectedPlantID { return true }
                if rhs.plant.id == selectedPlantID { return false }
                return lhs.plant.name.localizedStandardCompare(rhs.plant.name) == .orderedAscending
            }
    }

    var nextTrait: PlantRecognitionTrait? {
        let unobserved = PlantRecognitionTrait.allCases.filter {
            observations[$0.rawValue] == nil
        }
        guard !unobserved.isEmpty else { return nil }

        let comparisonPool = viableCandidates.count > 1 ? viableCandidates : candidates
        return unobserved.max { lhs, rhs in
            nextTraitScore(lhs, in: comparisonPool) < nextTraitScore(rhs, in: comparisonPool)
        }
    }

    var selectedMatch: CandidateMatch? {
        guard let selectedPlantID else { return nil }
        return rankedCandidates.first { $0.plant.id == selectedPlantID }
    }

    var canConfirmSelection: Bool {
        guard
            let selectedMatch,
            !observedTraits.isEmpty,
            selectedMatch.conflictingTraits == 0
        else {
            return false
        }

        let selectedIsOnlyExactMatch = viableCandidates.count == 1
            && viableCandidates.first?.id == selectedMatch.plant.id
        if selectedIsOnlyExactMatch {
            return true
        }

        guard let runnerUp = rankedCandidates.first(where: { $0.plant.id != selectedMatch.plant.id }) else {
            return true
        }
        return observedTraits.count >= 2
            && selectedMatch.matchingTraits > runnerUp.matchingTraits
            && selectedMatch.conflictingTraits < runnerUp.conflictingTraits
    }

    var statusText: String {
        if observedTraits.isEmpty {
            return "先留一个假设，再找最能区分它们的特征"
        }
        if canConfirmSelection, let selectedMatch {
            return "现有观察支持确认\(selectedMatch.plant.name)"
        }
        if let selectedMatch, selectedMatch.conflictingTraits > 0 {
            return "当前观察与\(selectedMatch.plant.name)有冲突，可以更换假设"
        }
        if viableCandidates.count > 1 {
            return "还剩 \(viableCandidates.count) 个可能，继续看一个关键特征"
        }
        return "现场信息还不够，继续观察或更换假设"
    }

    func options(for trait: PlantRecognitionTrait) -> [String] {
        let source = viableCandidates.count > 1 ? viableCandidates : candidates
        var values: [String] = []
        for plant in source {
            let value = trait.value(for: plant)
            if !values.contains(value) {
                values.append(value)
            }
        }
        return values
    }

    func match(for plant: PlantProfile) -> CandidateMatch {
        rankedCandidates.first { $0.plant.id == plant.id }
            ?? CandidateMatch(plant: plant, matchingTraits: 0, conflictingTraits: 0)
    }

    func conflictingTraits(for plant: PlantProfile) -> [PlantRecognitionTrait] {
        observedTraits.filter { trait in
            observations[trait.rawValue] != trait.value(for: plant)
        }
    }

    private func nextTraitScore(
        _ trait: PlantRecognitionTrait,
        in pool: [PlantProfile]
    ) -> Int {
        let groups = Dictionary(grouping: pool) { trait.value(for: $0) }
        let separation = groups.values.reduce(0) { score, group in
            score + group.count * (pool.count - group.count)
        }
        return separation * 100 + (Self.observationPriority[trait] ?? 0)
    }
}
