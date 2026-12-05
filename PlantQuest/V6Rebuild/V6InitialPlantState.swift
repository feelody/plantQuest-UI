import Foundation

struct V6InitialPlantState: Codable, Equatable {
    enum Source: String, Codable { case photoRecognition, seasonalEstimate, defaultPreset, manualCorrection, uncertain, previousObservation }
    struct Field: Codable, Equatable {
        var value: String?
        let suggestedValue: String?
        let suggestionSource: Source
        var source: Source
        init(value: String?, source: Source) {
            self.value = value; suggestedValue = value; suggestionSource = source; self.source = source
        }
        mutating func choose(_ value: String?) {
            self.value = value
            source = value == suggestedValue ? suggestionSource : .manualCorrection
        }
    }
    let id: UUID
    let speciesID: String
    var nickname: String
    var growth: Field
    var leaf: Field
    var reproductive: Field
    let photoIDs: [UUID]
    let photoStageIDs: [String]
    let seasonalStageIDs: [String]
    let modelVersion: String
    var confirmedAt: Date?
    /// Revisit snapshots retain the preview the student actually confirmed.
    var preferredStageID: String? = nil
    var previousPhotoID: UUID? = nil
    var confirmedByUser: Bool { confirmedAt != nil }

    static func draft(result: V6ConfirmedPlant, photos: [V6ObservationPhoto], plant: V6PlantDefinition?, seasonalIDs: [String]) -> Self {
        let stages = plant?.twinStages ?? []
        let mapping = V6PlantStateMapping.bundledContract()?.stageMappings[result.species.speciesId] ?? [:]
        let photoIDs = photos.flatMap { ($0.machineStageIDs ?? []) + ($0.stateAnalysis?.suggestedLabels.compactMap { mapping[$0] } ?? []) }
        func field(_ dimensions: Set<String>, defaultValue: String? = nil) -> Field {
            let choices = stages.filter { dimensions.contains($0.dimension ?? "") && $0.referenceOnly != true }
            if let value = choices.first(where: { photoIDs.contains($0.id) })?.id { return .init(value: value, source: .photoRecognition) }
            if let value = choices.first(where: { seasonalIDs.contains($0.id) })?.id { return .init(value: value, source: .seasonalEstimate) }
            if let defaultValue { return .init(value: defaultValue, source: .defaultPreset) }
            return .init(value: nil, source: .uncertain)
        }
        return .init(id: UUID(), speciesID: result.species.speciesId, nickname: "我的\(result.species.chineseName)",
                     growth: field(["growth"], defaultValue: "maturePlant"),
                     leaf: field(["leaf"], defaultValue: ["green", "unfolding", "shoot"].first { id in stages.contains { $0.id == id && $0.dimension == "leaf" } }),
                     reproductive: field(["flower", "reproductive", "seed"], defaultValue: "notSeen"),
                     photoIDs: photos.map(\.id), photoStageIDs: photoIDs, seasonalStageIDs: seasonalIDs, modelVersion: result.modelVersion, confirmedAt: nil)
    }

    enum PreviewField: String, Codable { case growth, leaf, reproductive }

    static func revisitDraft(archive: V6PlantArchive, photo: V6ObservationPhoto, previous: V6ObservationPhoto?, plant: V6PlantDefinition) -> Self {
        let baseline = previous.flatMap { archive.savedPlantState(for: $0, plant: plant) }
        let stages = (plant.twinStages ?? []).filter { $0.referenceOnly != true }
        let photoStages = photo.fieldStageIDs(plant: plant)
        func field(_ dimensions: Set<String>, previous: Field?, fallback: String?) -> Field {
            if let stage = stages.first(where: { dimensions.contains($0.dimension ?? "") && photoStages.contains($0.id) }) {
                return .init(value: stage.id, source: .photoRecognition)
            }
            if let previous { return .init(value: previous.value, source: .previousObservation) }
            return .init(value: fallback, source: fallback == nil ? .uncertain : .defaultPreset)
        }
        var state = Self(id: UUID(), speciesID: archive.recognition?.species.speciesId ?? plant.id, nickname: archive.nickname,
                     growth: field(["growth"], previous: baseline?.growth, fallback: "maturePlant"),
                     leaf: field(["leaf"], previous: baseline?.leaf, fallback: ["green", "unfolding", "shoot"].first { id in stages.contains { $0.id == id && $0.dimension == "leaf" } }),
                     reproductive: field(["flower", "reproductive", "seed"], previous: baseline?.reproductive, fallback: "notSeen"),
                     photoIDs: [photo.id], photoStageIDs: photoStages, seasonalStageIDs: [],
                     modelVersion: photo.stateAnalysis?.modelVersion ?? archive.recognition?.modelVersion ?? "user-observation", confirmedAt: nil)
        if photoStages.isEmpty { state.preferredStageID = baseline?.currentStageID(for: plant) }
        state.previousPhotoID = previous?.id
        return state
    }

    func currentStageID(for plant: V6PlantDefinition) -> String? {
        let selected = stageIDs(for: plant)
        if let preferredStageID, selected.contains(preferredStageID) { return preferredStageID }
        return revisitPreviewStageID(for: plant, focusing: .reproductive)
    }

    func revisitPreviewStageID(for plant: V6PlantDefinition, focusing field: PreviewField) -> String? {
        let selected = stageIDs(for: plant)
        if let id = previewStageID(for: plant, focusing: field), selected.contains(id) { return id }
        if let preferredStageID, selected.contains(preferredStageID) { return preferredStageID }
        return fields.compactMap(\.value).first { selected.contains($0) }
    }

    func summary(for plant: V6PlantDefinition) -> String {
        zip(["生长阶段", "叶片状态", "花果状态"], fields).map { title, field in
            title + "：" + Self.label(for: field.value, plant: plant)
        }.joined(separator: "；") + "。"
    }

    static func label(for value: String?, plant: V6PlantDefinition) -> String {
        if value == "maturePlant" { return "成株" }
        if value == "notSeen" { return "未见花果" }
        return plant.twinStages?.first { $0.id == value }?.label ?? "暂不确定"
    }
    func previewStageID(for plant: V6PlantDefinition, focusing field: PreviewField) -> String? {
        guard fields.contains(where: { $0.value != nil }) else { return nil }
        let stages = (plant.twinStages ?? []).filter { $0.referenceOnly != true }
        func known(_ value: String?) -> String? { stages.first { $0.id == value }?.id }
        let matureBase = known(leaf.value) ?? stages.first { $0.dimension == "leaf" }?.id
            ?? stages.first { $0.dimension != "growth" }?.id
        switch field {
        case .growth:
            if growth.value == "maturePlant" { return known(reproductive.value) ?? matureBase }
            return known(growth.value) ?? known(leaf.value) ?? known(reproductive.value)
        case .leaf: return known(leaf.value) ?? known(reproductive.value) ?? matureBase
        case .reproductive:
            return known(reproductive.value) ?? known(leaf.value) ?? matureBase ?? known(growth.value)
        }
    }

    func isValid(for plant: V6PlantDefinition?) -> Bool {
        let stages = plant?.twinStages ?? []
        let dimensions: [Set<String>] = [["growth"], ["leaf"], ["flower", "reproductive", "seed"]]
        let extras: [Set<String>] = [["maturePlant"], [], ["notSeen"]]
        guard let confirmedAt, confirmedAt.timeIntervalSinceReferenceDate.isFinite else { return false }
        return zip(fields.indices, fields).allSatisfy { index, field in
            guard let value = field.value else { return true }
            return extras[index].contains(value) || stages.contains {
                $0.id == value && dimensions[index].contains($0.dimension ?? "") && $0.referenceOnly != true
            }
        }
    }

    var fields: [Field] { [growth, leaf, reproductive] }
    func stageIDs(for plant: V6PlantDefinition) -> Set<String> {
        Set(fields.compactMap(\.value)).intersection((plant.twinStages ?? []).filter { $0.referenceOnly != true }.map(\.id))
    }
}

extension V6PlantArchive {
    /// The old photograph always uses its own saved state, never today's forecast.
    func savedPlantState(for photo: V6ObservationPhoto, plant: V6PlantDefinition) -> V6InitialPlantState? {
        if let state = photo.confirmedState, state.isValid(for: plant) { return state }
        if let initial = initialStateHistory?.last(where: { $0.confirmedByUser && $0.photoIDs.contains(photo.id) }) { return initial }
        let ids = photo.fieldStageIDs(plant: plant)
        guard !ids.isEmpty else { return nil }
        func field(_ dimensions: Set<String>) -> V6InitialPlantState.Field {
            let id = ids.first { id in plant.twinStages?.contains { $0.id == id && dimensions.contains($0.dimension ?? "") } == true }
            return .init(value: id, source: id == photo.observedStageID ? .manualCorrection : .photoRecognition)
        }
        return .init(id: photo.id, speciesID: recognition?.species.speciesId ?? plant.id, nickname: nickname,
                     growth: field(["growth"]), leaf: field(["leaf"]), reproductive: field(["flower", "reproductive", "seed"]),
                     photoIDs: [photo.id], photoStageIDs: ids, seasonalStageIDs: [], modelVersion: photo.stateAnalysis?.modelVersion ?? "legacy-observation", confirmedAt: photo.capturedAt)
    }
}
