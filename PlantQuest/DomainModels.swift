import Foundation

enum QuestStage: String, Codable, CaseIterable {
    case briefing
    case locating
    case plantRecognition
    case investigating
    case reviewingEvidence
    case reasoning
    case spatialConclusion
    case conclusion
    case completed
}

enum QuestTemplate: String, Codable, CaseIterable, Hashable {
    case identityAndDamage
    case seasonalRevisit
    case lookalikeComparison

    var playbook: QuestTemplatePlaybook {
        switch self {
        case .identityAndDamage:
            QuestTemplatePlaybook(
                title: "身份推理",
                subtitle: "先认植物，再判断痕迹从哪里来",
                learningGoal: "把植物原有特征与后来形成的损伤分开。",
                steps: [
                    .init(title: "认宿主", symbol: "leaf.fill"),
                    .init(title: "找痕迹", symbol: "viewfinder"),
                    .init(title: "做对照", symbol: "square.on.square"),
                    .init(title: "验解释", symbol: "checkmark.seal.fill")
                ],
                feedbackRule: "每条线索只改变候选的可信度，不会直接公布答案。"
            )
        case .seasonalRevisit:
            QuestTemplatePlaybook(
                title: "季节变化",
                subtitle: "回到同一地点，比较植物随时间发生的变化",
                learningGoal: "用同种植物和环境方向作对照，解释物候差异。",
                steps: [
                    .init(title: "找同种", symbol: "tree.fill"),
                    .init(title: "记芽叶", symbol: "camera.macro"),
                    .init(title: "比方向", symbol: "location.north.fill"),
                    .init(title: "说变化", symbol: "calendar.badge.clock")
                ],
                feedbackRule: "先描述变化，再联系光照、温度与位置，避免倒推原因。"
            )
        case .lookalikeComparison:
            QuestTemplatePlaybook(
                title: "相似种辨认",
                subtitle: "看起来相似，不代表就是同一种植物",
                learningGoal: "学习用叶序、叶缘与叶脉逐项排除相似植物。",
                steps: [
                    .init(title: "设样本", symbol: "photo.on.rectangle.angled"),
                    .init(title: "逐项看", symbol: "list.bullet.clipboard"),
                    .init(title: "排差异", symbol: "xmark.circle"),
                    .init(title: "讲依据", symbol: "text.bubble.fill")
                ],
                feedbackRule: "颜色和大小只作提示，稳定的形态特征才进入证据链。"
            )
        }
    }
}

struct QuestTemplatePlaybook: Hashable {
    struct Step: Identifiable, Hashable {
        let title: String
        let symbol: String

        var id: String { title }
    }

    let title: String
    let subtitle: String
    let learningGoal: String
    let steps: [Step]
    let feedbackRule: String
}

enum InvestigationMode: String, Codable, CaseIterable {
    case demo
    case camera
    case augmentedReality
}

/// The observable traits used to identify the host plant before investigating
/// damage or seasonal change. These are deliberately limited to traits a
/// student can inspect without picking or touching the plant.
enum PlantRecognitionTrait: String, Codable, CaseIterable, Hashable, Identifiable {
    case leafShape
    case leafMargin
    case leafArrangement
    case leafVein
    case bark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .leafShape: "叶形"
        case .leafMargin: "叶缘"
        case .leafArrangement: "叶序"
        case .leafVein: "叶脉"
        case .bark: "树皮"
        }
    }

    var prompt: String {
        switch self {
        case .leafShape: "从轮廓看，哪一项最接近眼前的叶片？"
        case .leafMargin: "叶片边缘是怎样的？"
        case .leafArrangement: "沿着枝条观察，叶片怎样排列？"
        case .leafVein: "主脉和侧脉大致呈什么走向？"
        case .bark: "树皮表面有什么明显特征？"
        }
    }

    var symbol: String {
        switch self {
        case .leafShape: "leaf.fill"
        case .leafMargin: "scribble"
        case .leafArrangement: "point.3.connected.trianglepath.dotted"
        case .leafVein: "line.3.horizontal"
        case .bark: "square.3.layers.3d"
        }
    }

    var shortHint: String {
        switch self {
        case .leafShape: "先看外轮廓，不要被缺口带偏"
        case .leafMargin: "区分正常叶缘与后来形成的损伤"
        case .leafArrangement: "观察一整段枝条，不只看一片叶"
        case .leafVein: "从叶柄向叶尖追踪主脉"
        case .bark: "保持距离，用目测记录纹理"
        }
    }

    var learningNote: String {
        switch self {
        case .leafShape:
            "叶形是整片叶子的基本轮廓。先忽略虫咬和撕裂，才能把植物本来的形状与后来损伤分开。"
        case .leafMargin:
            "叶缘是植物稳定的识别特征之一。规则锯齿通常会沿整圈重复，偶发缺口则只出现在局部。"
        case .leafArrangement:
            "叶序要沿一段枝条判断。互生是一节一片交错出现，对生是一节两片相对生长。"
        case .leafVein:
            "叶脉像叶片的路网。主脉、侧脉从哪里分出，往往比颜色更能区分相似植物。"
        case .bark:
            "树皮会随树龄变化，应同时记录颜色、裂纹和脱落方式，不用单一颜色下结论。"
        }
    }

    func value(for plant: PlantProfile) -> String {
        switch self {
        case .leafShape: plant.leafShape
        case .leafMargin: plant.leafMargin
        case .leafArrangement: plant.leafArrangement
        case .leafVein: plant.leafVein
        case .bark: plant.bark
        }
    }
}

struct Evidence: Identifiable, Hashable, Codable {
    let id: String
    let title: String
    let instruction: String
    let finding: String
    let symbol: String
}

struct ConclusionEvidence: Hashable, Codable {
    let text: String
    let isSupporting: Bool
}

enum EvidenceRelation: String, Codable, CaseIterable, Hashable {
    case supports
    case conflicts
    case uncertain
}

enum SuspectDisposition: String, Codable, CaseIterable, Hashable {
    case retained
    case excluded
    case needsMoreEvidence
}

enum SeasonalChangeFinding: String, Codable, CaseIterable, Hashable {
    case budScalesOpening
    case directionalGrowth
    case noClearChange
}

enum TraitComparisonFinding: String, Codable, CaseIterable, Hashable {
    case clearlyDifferent
    case appearsSimilar
    case needsMoreObservation
}

struct EvidenceInference: Hashable, Codable {
    let evidenceID: String
    let suspectID: String
    let expectedRelation: EvidenceRelation
    let feedback: String
}

struct Suspect: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let subtitle: String
    let symbol: String
}

struct Quest: Identifiable, Hashable, Codable {
    let id: String
    let caseNumber: String
    let title: String
    let hook: String
    let template: QuestTemplate
    let symbol: String
    let briefing: String
    let location: String
    let duration: Int
    let evidence: [Evidence]
    let suspects: [Suspect]
    let inferences: [EvidenceInference]
    let reasoningPrompt: String
    let recommendedSuspectID: String
    let confidence: String
    let conclusionEvidence: [ConclusionEvidence]
    let hostCandidateIDs: [String]
    let recommendedHostPlantID: String?
    let plantIDs: [String]
    let completionAchievementID: String
}

struct PlantProfile: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let scientificName: String
    let summary: String
    let leafShape: String
    let leafMargin: String
    let leafArrangement: String
    let leafVein: String
    let leaf: String
    let bark: String
    let flowerFruit: String
    let season: String
    let habitat: String
    let comparison: String
    let observationTip: String
    let symbol: String
    let imageName: String
    let relatedQuestIDs: [String]
}

struct QuestSession: Equatable, Codable {
    let questID: String
    var stage: QuestStage = .briefing
    var evidenceIndex = 0
    var collectedEvidenceIDs: Set<String> = []
    var evidencePhotoPaths: [String: String] = [:]
    var evidenceObservations: [String: String] = [:]
    var plantRecognitionPhotoPath: String?
    var plantTraitObservations: [String: String] = [:]
    var plantRecognitionCompleted = false
    var selectedSuspectID: String?
    var evidenceJudgements: [String: EvidenceRelation] = [:]
    var suspectDispositions: [String: SuspectDisposition] = [:]
    var reviewedComparisonKeys: Set<String> = []
    var comparisonOpacity = 0.55
    var isTemplateWorkbenchCompleted = false
    var investigationMode: InvestigationMode?
    var selectedHostPlantID: String?
    var excludedHostPlantIDs: Set<String>?
    var startedAt: Date?
    var completedAt: Date?
    var awardedExperience: Int?
    var seasonalChangeFinding: SeasonalChangeFinding?
    var traitComparisonFindings: [String: TraitComparisonFinding]?

    private enum CodingKeys: String, CodingKey {
        case questID
        case stage
        case evidenceIndex
        case collectedEvidenceIDs
        case evidencePhotoPaths
        case evidenceObservations
        case plantRecognitionPhotoPath
        case plantTraitObservations
        case plantRecognitionCompleted
        case selectedSuspectID
        case evidenceJudgements
        case suspectDispositions
        case reviewedComparisonKeys
        case comparisonOpacity
        case isTemplateWorkbenchCompleted
        case investigationMode
        case selectedHostPlantID
        case excludedHostPlantIDs
        case startedAt
        case completedAt
        case awardedExperience
        case seasonalChangeFinding
        case traitComparisonFindings
    }

    init(questID: String) {
        self.questID = questID
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        questID = try container.decode(String.self, forKey: .questID)
        stage = try container.decodeIfPresent(QuestStage.self, forKey: .stage) ?? .briefing
        evidenceIndex = try container.decodeIfPresent(Int.self, forKey: .evidenceIndex) ?? 0
        collectedEvidenceIDs = try container.decodeIfPresent(
            Set<String>.self,
            forKey: .collectedEvidenceIDs
        ) ?? []
        evidencePhotoPaths = try container.decodeIfPresent(
            [String: String].self,
            forKey: .evidencePhotoPaths
        ) ?? [:]
        evidenceObservations = try container.decodeIfPresent(
            [String: String].self,
            forKey: .evidenceObservations
        ) ?? [:]
        plantRecognitionPhotoPath = try container.decodeIfPresent(
            String.self,
            forKey: .plantRecognitionPhotoPath
        )
        plantTraitObservations = try container.decodeIfPresent(
            [String: String].self,
            forKey: .plantTraitObservations
        ) ?? [:]
        plantRecognitionCompleted = try container.decodeIfPresent(
            Bool.self,
            forKey: .plantRecognitionCompleted
        ) ?? false
        selectedSuspectID = try container.decodeIfPresent(
            String.self,
            forKey: .selectedSuspectID
        )
        evidenceJudgements = try container.decodeIfPresent(
            [String: EvidenceRelation].self,
            forKey: .evidenceJudgements
        ) ?? [:]
        suspectDispositions = try container.decodeIfPresent(
            [String: SuspectDisposition].self,
            forKey: .suspectDispositions
        ) ?? [:]
        reviewedComparisonKeys = try container.decodeIfPresent(
            Set<String>.self,
            forKey: .reviewedComparisonKeys
        ) ?? []
        comparisonOpacity = try container.decodeIfPresent(
            Double.self,
            forKey: .comparisonOpacity
        ) ?? 0.55
        isTemplateWorkbenchCompleted = try container.decodeIfPresent(
            Bool.self,
            forKey: .isTemplateWorkbenchCompleted
        ) ?? false
        investigationMode = try container.decodeIfPresent(
            InvestigationMode.self,
            forKey: .investigationMode
        )
        selectedHostPlantID = try container.decodeIfPresent(
            String.self,
            forKey: .selectedHostPlantID
        )
        excludedHostPlantIDs = try container.decodeIfPresent(
            Set<String>.self,
            forKey: .excludedHostPlantIDs
        )
        startedAt = try container.decodeIfPresent(Date.self, forKey: .startedAt)
        completedAt = try container.decodeIfPresent(Date.self, forKey: .completedAt)
        awardedExperience = try container.decodeIfPresent(Int.self, forKey: .awardedExperience)
        seasonalChangeFinding = try container.decodeIfPresent(
            SeasonalChangeFinding.self,
            forKey: .seasonalChangeFinding
        )
        traitComparisonFindings = try container.decodeIfPresent(
            [String: TraitComparisonFinding].self,
            forKey: .traitComparisonFindings
        )
    }

    mutating func begin() {
        startedAt = startedAt ?? .now
        stage = .locating
    }

    mutating func enterPlantRecognition(mode: InvestigationMode? = nil) {
        if let mode {
            investigationMode = mode
        }
        stage = .plantRecognition
    }

    mutating func recordPlantTrait(
        _ trait: PlantRecognitionTrait,
        observation: String
    ) {
        plantTraitObservations[trait.rawValue] = observation
        plantRecognitionCompleted = false
    }

    func plantObservation(for trait: PlantRecognitionTrait) -> String? {
        plantTraitObservations[trait.rawValue]
    }

    func isPlantRecognitionReady(
        requiredTraits: [PlantRecognitionTrait] = [
            .leafShape,
            .leafMargin,
            .leafArrangement,
            .leafVein
        ]
    ) -> Bool {
        requiredTraits.allSatisfy { plantTraitObservations[$0.rawValue] != nil }
            && selectedHostPlantID != nil
    }

    mutating func finishPlantRecognition() {
        guard isPlantRecognitionReady() else { return }
        plantRecognitionCompleted = true
        stage = .investigating
    }

    mutating func enterInvestigation(mode: InvestigationMode? = nil) {
        if let mode {
            investigationMode = mode
        }
        stage = .investigating
    }

    mutating func collect(
        _ evidence: Evidence,
        photoPath: String? = nil,
        totalEvidence: Int
    ) {
        collectedEvidenceIDs.insert(evidence.id)
        if let photoPath {
            evidencePhotoPaths[evidence.id] = photoPath
        }
        if evidenceIndex + 1 < totalEvidence {
            evidenceIndex += 1
        } else {
            stage = .reviewingEvidence
        }
    }

    mutating func recordEvidenceObservation(
        evidenceID: String,
        observation: String
    ) {
        evidenceObservations[evidenceID] = observation
    }

    func evidenceObservation(for evidenceID: String) -> String? {
        evidenceObservations[evidenceID]
    }

    mutating func beginReasoning() {
        stage = .reasoning
    }

    mutating func selectSuspect(_ suspect: Suspect) {
        selectedSuspectID = suspect.id
    }

    mutating func assess(
        evidenceID: String,
        suspectID: String,
        as relation: EvidenceRelation
    ) {
        evidenceJudgements[Self.judgementKey(evidenceID: evidenceID, suspectID: suspectID)] = relation
    }

    func assessment(evidenceID: String, suspectID: String) -> EvidenceRelation? {
        evidenceJudgements[Self.judgementKey(evidenceID: evidenceID, suspectID: suspectID)]
    }

    mutating func setDisposition(
        _ disposition: SuspectDisposition,
        for suspectID: String
    ) {
        suspectDispositions[suspectID] = disposition
        if disposition == .retained {
            selectedSuspectID = suspectID
        }
    }

    func disposition(for suspectID: String) -> SuspectDisposition {
        suspectDispositions[suspectID] ?? .needsMoreEvidence
    }

    func assessedEvidenceCount(for suspectID: String, evidenceIDs: [String]) -> Int {
        evidenceIDs.filter {
            assessment(evidenceID: $0, suspectID: suspectID) != nil
        }.count
    }

    mutating func toggleComparisonReview(_ key: String) {
        if reviewedComparisonKeys.contains(key) {
            reviewedComparisonKeys.remove(key)
        } else {
            reviewedComparisonKeys.insert(key)
        }
        isTemplateWorkbenchCompleted = false
    }

    mutating func updateComparisonOpacity(_ opacity: Double) {
        comparisonOpacity = min(max(opacity, 0.15), 0.90)
        isTemplateWorkbenchCompleted = false
    }

    mutating func selectSeasonalChange(_ finding: SeasonalChangeFinding) {
        seasonalChangeFinding = finding
        isTemplateWorkbenchCompleted = false
    }

    mutating func recordTraitComparison(
        _ finding: TraitComparisonFinding,
        for evidenceID: String
    ) {
        var findings = traitComparisonFindings ?? [:]
        findings[evidenceID] = finding
        traitComparisonFindings = findings
        reviewedComparisonKeys.insert(evidenceID)
        isTemplateWorkbenchCompleted = false
    }

    mutating func completeTemplateWorkbench() {
        isTemplateWorkbenchCompleted = true
    }

    mutating func selectHostPlant(_ plantID: String) {
        selectedHostPlantID = plantID
        excludedHostPlantIDs?.remove(plantID)
        isTemplateWorkbenchCompleted = false
    }

    mutating func toggleHostPlantExclusion(_ plantID: String) {
        var excluded = excludedHostPlantIDs ?? []
        if excluded.contains(plantID) {
            excluded.remove(plantID)
        } else {
            excluded.insert(plantID)
            if selectedHostPlantID == plantID {
                selectedHostPlantID = nil
            }
        }
        excludedHostPlantIDs = excluded
        isTemplateWorkbenchCompleted = false
    }

    func isHostPlantExcluded(_ plantID: String) -> Bool {
        excludedHostPlantIDs?.contains(plantID) == true
    }

    func isHostIdentificationReady(candidateIDs: [String]) -> Bool {
        guard let selectedHostPlantID, candidateIDs.contains(selectedHostPlantID) else {
            return false
        }
        let alternatives = Set(candidateIDs).subtracting([selectedHostPlantID])
        return alternatives.isSubset(of: excludedHostPlantIDs ?? [])
    }

    mutating func conclude() {
        guard
            let selectedSuspectID,
            disposition(for: selectedSuspectID) == .retained
        else { return }
        stage = .spatialConclusion
    }

    mutating func finishSpatialConclusion() {
        guard stage == .spatialConclusion else { return }
        stage = .conclusion
    }

    @discardableResult
    mutating func returnToPreviousStage() -> Bool {
        let previousStage: QuestStage?
        switch stage {
        case .briefing, .completed:
            previousStage = nil
        case .locating:
            previousStage = .briefing
        case .plantRecognition:
            previousStage = .locating
        case .investigating:
            previousStage = .plantRecognition
        case .reviewingEvidence:
            previousStage = .investigating
        case .reasoning:
            previousStage = .reviewingEvidence
        case .spatialConclusion:
            previousStage = .reasoning
        case .conclusion:
            previousStage = .spatialConclusion
        }

        guard let previousStage else { return false }
        stage = previousStage
        return true
    }

    mutating func complete() {
        stage = .completed
        completedAt = .now
    }

    private static func judgementKey(evidenceID: String, suspectID: String) -> String {
        "\(evidenceID)::\(suspectID)"
    }
}

enum JournalArchive {
    static func photoPath(
        questID: String,
        evidenceID: String,
        session: QuestSession?,
        legacyPhotoPaths: [String: String]
    ) -> String? {
        session?.evidencePhotoPaths[evidenceID]
            ?? legacyPhotoPaths["\(questID)::\(evidenceID)"]
            ?? legacyPhotoPaths[evidenceID]
    }
}
