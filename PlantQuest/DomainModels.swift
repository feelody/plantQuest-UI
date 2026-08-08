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

struct QuestStoryArc: Hashable {
    let sender: String
    let role: String
    let dispatch: String
    let stakes: String
    let closing: String
}

enum ObservationLens: String, CaseIterable, Hashable, Identifiable, Codable {
    case outline
    case surface
    case context

    var id: String { rawValue }

    var title: String {
        switch self {
        case .outline: "轮廓"
        case .surface: "表面"
        case .context: "环境"
        }
    }

    var symbol: String {
        switch self {
        case .outline: "scribble.variable"
        case .surface: "viewfinder"
        case .context: "mountain.2.fill"
        }
    }

    var purpose: String {
        switch self {
        case .outline: "追踪边缘、形状与排列"
        case .surface: "查看纹理、叶脉与附着物"
        case .context: "比较方向、高度与周围条件"
        }
    }
}

struct EvidenceFieldMission: Hashable {
    let actTitle: String
    let markerTitle: String
    let storyBeat: String
    let focusPrompt: String
    let knowledgeReveal: String
    let recommendedLens: ObservationLens
}

extension QuestTemplate {
    var storyArc: QuestStoryArc {
        switch self {
        case .identityAndDamage:
            QuestStoryArc(
                sender: "校园园艺师 · 周老师",
                role: "痕迹调查员",
                dispatch: "林荫道的叶片接连出现缺口。先别猜是谁干的，植物身份和损伤方式都需要重新核对。",
                stakes: "如果把植物原有叶形当成咬痕，整条证据链都会走错方向。",
                closing: "用宿主身份、痕迹和环境拼出最合理的解释。"
            )
        case .seasonalRevisit:
            QuestStoryArc(
                sender: "校园物候记录组",
                role: "季节记录员",
                dispatch: "同一路段的植物没有同时进入春天。记录册需要一位调查员找出真正发生变化的位置。",
                stakes: "只看一株植物无法区分物种差异与环境影响，必须留下同种对照。",
                closing: "让时间、方向和同种植物共同说明季节变化。"
            )
        case .lookalikeComparison:
            QuestStoryArc(
                sender: "植物社标本室",
                role: "身份核验员",
                dispatch: "两张植物标签在整理时混到了一起。颜色和大小都不可靠，只能从稳定特征重新核验。",
                stakes: "一次只比较一个特征，才能知道究竟是哪项差异排除了候选。",
                closing: "用四枚身份印记把两种相似植物分开。"
            )
        }
    }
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

extension Quest {
    func fieldMission(at index: Int) -> EvidenceFieldMission {
        let safeIndex = min(max(index, 0), max(evidence.count - 1, 0))

        switch template {
        case .identityAndDamage:
            let missions = [
                EvidenceFieldMission(
                    actTitle: "第一幕 · 消失的边缘",
                    markerTitle: "轮廓钉",
                    storyBeat: "先找到缺口从完整叶缘断开的地方。",
                    focusPrompt: "把观察钉落在缺口边界，而不是叶片中央。",
                    knowledgeReveal: "规则重复的边缘多是植物本身特征；只在局部中断，才更像后来形成的损伤。",
                    recommendedLens: .outline
                ),
                EvidenceFieldMission(
                    actTitle: "第二幕 · 叶背没有说的话",
                    markerTitle: "背面钉",
                    storyBeat: "翻转视角，寻找取食者可能留下的附着物。",
                    focusPrompt: "对准叶脉交界或叶柄附近，记录看见与没看见的内容。",
                    knowledgeReveal: "没有发现虫卵或虫粪只能削弱某个解释，不能证明它绝对没有来过。",
                    recommendedLens: .surface
                ),
                EvidenceFieldMission(
                    actTitle: "第三幕 · 地面的证词",
                    markerTitle: "环境钉",
                    storyBeat: "把叶片高度、阴影与地面干湿放在同一幅画面里。",
                    focusPrompt: "在受损叶片和地面之间选择能说明位置关系的点。",
                    knowledgeReveal: "环境线索说明什么生物更可能活动，却不能单独确定是谁留下痕迹。",
                    recommendedLens: .context
                ),
                EvidenceFieldMission(
                    actTitle: "第四幕 · 完整叶的反证",
                    markerTitle: "对照钉",
                    storyBeat: "同一株植物上，一片完整叶正在等你比较。",
                    focusPrompt: "在相对完整的叶缘放钉，保持与受损叶相似的观察距离。",
                    knowledgeReveal: "同株对照能排除天然叶形，但仍要结合其他证据判断损伤来源。",
                    recommendedLens: .outline
                )
            ]
            return missions[min(safeIndex, missions.count - 1)]

        case .seasonalRevisit:
            let missions = [
                EvidenceFieldMission(
                    actTitle: "第一幕 · 芽的坐标",
                    markerTitle: "芽位钉",
                    storyBeat: "先确认变化发生在枝条的哪个位置。",
                    focusPrompt: "把钉放在一组新芽旁，并保留枝条方向。",
                    knowledgeReveal: "顶芽、侧芽和它们的分布位置，是描述物候变化的第一层证据。",
                    recommendedLens: .context
                ),
                EvidenceFieldMission(
                    actTitle: "第二幕 · 醒来的芽鳞",
                    markerTitle: "物候钉",
                    storyBeat: "靠近但不触碰，判断芽是否真正开始展开。",
                    focusPrompt: "让芽鳞交界保持清楚，观察是紧闭、松动还是张开。",
                    knowledgeReveal: "芽鳞张开能确认萌动阶段，但不能单独解释为什么提前。",
                    recommendedLens: .surface
                ),
                EvidenceFieldMission(
                    actTitle: "第三幕 · 阳光的方向",
                    markerTitle: "方向钉",
                    storyBeat: "植物没有时钟，却会记录光照和温度。",
                    focusPrompt: "选择能同时看见枝条朝向与遮挡物的位置。",
                    knowledgeReveal: "方向只有与遮阴、日照时长一起记录，才可能解释生长差异。",
                    recommendedLens: .context
                ),
                EvidenceFieldMission(
                    actTitle: "第四幕 · 同种的另一种春天",
                    markerTitle: "对照钉",
                    storyBeat: "找到附近同种植物，让它成为时间对照。",
                    focusPrompt: "在对照植株相同部位放钉，避免拿不同结构比较。",
                    knowledgeReveal: "同种、相近大小而环境不同的植物，能帮助排除物种本身的影响。",
                    recommendedLens: .surface
                )
            ]
            return missions[min(safeIndex, missions.count - 1)]

        case .lookalikeComparison:
            let missions = [
                EvidenceFieldMission(
                    actTitle: "第一幕 · 枝条上的座次",
                    markerTitle: "叶序钉",
                    storyBeat: "别只盯着一片叶，身份线索藏在整段枝条上。",
                    focusPrompt: "把钉落在相邻两节之间，观察叶片如何排列。",
                    knowledgeReveal: "互生、对生或轮生通常比单片叶的颜色更稳定。",
                    recommendedLens: .context
                ),
                EvidenceFieldMission(
                    actTitle: "第二幕 · 边缘的暗号",
                    markerTitle: "叶缘钉",
                    storyBeat: "逆光会让细小锯齿从绿色背景中显出来。",
                    focusPrompt: "对准一段完整叶缘，避免把破损当成正常锯齿。",
                    knowledgeReveal: "连续重复的锯齿属于形态特征，零散断口更可能是损伤。",
                    recommendedLens: .outline
                ),
                EvidenceFieldMission(
                    actTitle: "第三幕 · 叶片的路网",
                    markerTitle: "叶脉钉",
                    storyBeat: "从叶柄出发，追踪主脉与第一组侧脉。",
                    focusPrompt: "把钉放在叶脉分叉处，而不是颜色最亮的位置。",
                    knowledgeReveal: "三出脉、羽状脉等走向不易受光线影响，是可靠的身份印记。",
                    recommendedLens: .surface
                ),
                EvidenceFieldMission(
                    actTitle: "第四幕 · 最后一层伪装",
                    markerTitle: "质感钉",
                    storyBeat: "厚度、光泽和卷曲程度会拆穿最后的相似。",
                    focusPrompt: "选择能同时看到反光与叶缘卷曲的位置，不要采摘。",
                    knowledgeReveal: "质感适合与叶序、叶脉交叉验证，不应独自承担物种判断。",
                    recommendedLens: .surface
                )
            ]
            return missions[min(safeIndex, missions.count - 1)]
        }
    }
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

enum PlantObservationSource: String, Codable, CaseIterable {
    case camera
    case photoLibrary
    case augmentedReality
    case notesOnly

    var title: String {
        switch self {
        case .camera: "相机观察"
        case .photoLibrary: "相册照片"
        case .augmentedReality: "AR 空间观察"
        case .notesOnly: "现场笔记"
        }
    }

    var symbol: String {
        switch self {
        case .camera: "camera.fill"
        case .photoLibrary: "photo.on.rectangle.angled"
        case .augmentedReality: "arkit"
        case .notesOnly: "square.and.pencil"
        }
    }
}

enum ObservationSeason: String, Codable, CaseIterable, Identifiable {
    case spring
    case summer
    case autumn
    case winter

    var id: String { rawValue }

    init(date: Date, calendar: Calendar = .current) {
        switch calendar.component(.month, from: date) {
        case 3...5: self = .spring
        case 6...8: self = .summer
        case 9...11: self = .autumn
        default: self = .winter
        }
    }

    var title: String {
        switch self {
        case .spring: "春"
        case .summer: "夏"
        case .autumn: "秋"
        case .winter: "冬"
        }
    }

    var fullTitle: String { "\(title)季" }

    var symbol: String {
        switch self {
        case .spring: "leaf.fill"
        case .summer: "sun.max.fill"
        case .autumn: "wind"
        case .winter: "snowflake"
        }
    }
}

enum PlantPhenologyCategory: String, Codable, CaseIterable {
    case foliage
    case flowerAndFruit

    var title: String {
        switch self {
        case .foliage: "芽与叶"
        case .flowerAndFruit: "花与果"
        }
    }
}

enum PlantPhenologyMarker: String, Codable, CaseIterable, Identifiable {
    case swellingBud
    case newLeaf
    case matureLeaf
    case changingLeaf
    case sparseOrFallenLeaf
    case flowerBud
    case flowering
    case fruiting

    var id: String { rawValue }

    var category: PlantPhenologyCategory {
        switch self {
        case .swellingBud, .newLeaf, .matureLeaf, .changingLeaf, .sparseOrFallenLeaf:
            .foliage
        case .flowerBud, .flowering, .fruiting:
            .flowerAndFruit
        }
    }

    var title: String {
        switch self {
        case .swellingBud: "芽膨大"
        case .newLeaf: "嫩叶"
        case .matureLeaf: "叶片展开"
        case .changingLeaf: "叶色变化"
        case .sparseOrFallenLeaf: "稀疏或落叶"
        case .flowerBud: "花蕾"
        case .flowering: "开花"
        case .fruiting: "结果"
        }
    }

    var symbol: String {
        switch self {
        case .swellingBud: "drop.fill"
        case .newLeaf: "leaf.fill"
        case .matureLeaf: "camera.macro"
        case .changingLeaf: "paintpalette.fill"
        case .sparseOrFallenLeaf: "wind"
        case .flowerBud: "circle.hexagongrid.fill"
        case .flowering: "camera.macro"
        case .fruiting: "circle.grid.cross.fill"
        }
    }

    /// Bud observations are only offered when the plant has a visible,
    /// seasonally meaningful bud/flower cycle. Evergreen foliage should not
    /// force a learner to claim a bud they cannot see.
    func isApplicable(to plant: PlantProfile?) -> Bool {
        guard let plant else { return true }
        switch self {
        case .swellingBud, .flowerBud:
            let plantsWithSeasonalBudStages: Set<String> = [
                "chinese-elm",
                "plane-tree",
                "ginkgo",
                "magnolia",
                "cherry",
                "weeping-willow",
                "goldenrain-tree",
                "purpleleaf-plum",
                "japanese-maple",
                "deodar-cedar",
                "dawn-redwood",
                "chinese-flowering-crabapple",
                "crape-myrtle"
            ]
            return plantsWithSeasonalBudStages.contains(plant.id)
        case .newLeaf, .matureLeaf, .changingLeaf, .sparseOrFallenLeaf,
             .flowering, .fruiting:
            return true
        }
    }
}

enum PlantObservationFinding: String, Codable, CaseIterable, Identifiable {
    case noVisibleChange
    case leafDamage
    case discoloration
    case spots
    case attachedMaterial
    case branchDamage

    var id: String { rawValue }

    var title: String {
        switch self {
        case .noVisibleChange: "状态稳定"
        case .leafDamage: "叶片有缺损"
        case .discoloration: "颜色有变化"
        case .spots: "出现斑点"
        case .attachedMaterial: "发现附着物"
        case .branchDamage: "枝条有折损"
        }
    }

    var symbol: String {
        switch self {
        case .noVisibleChange: "checkmark.circle.fill"
        case .leafDamage: "leaf.arrow.triangle.circlepath"
        case .discoloration: "paintpalette.fill"
        case .spots: "circle.grid.3x3.fill"
        case .attachedMaterial: "magnifyingglass"
        case .branchDamage: "bolt.fill"
        }
    }
}

struct PlantSubject: Identifiable, Codable, Equatable {
    let id: String
    var plantID: String?
    var nickname: String
    var locationName: String
    var referencePhotoPath: String?
    let createdAt: Date
    var updatedAt: Date
}

struct PlantObservationRecord: Identifiable, Codable, Equatable {
    let id: String
    let createdAt: Date
    let source: PlantObservationSource
    let hypothesisPlantID: String?
    let traitObservations: [String: String]
    let note: String
    let locationName: String
    let photoPath: String?
    let observationLens: ObservationLens?
    let revisitOfID: String?
    let seriesID: String?
    let phenologyMarkers: [PlantPhenologyMarker]?
    let subjectID: String?
    let findings: [PlantObservationFinding]?
    /// A selected candidate is only a working hypothesis until the learner
    /// has supplied enough visual evidence to confirm it.
    let identityConfirmed: Bool

    private enum CodingKeys: String, CodingKey {
        case id, createdAt, source, hypothesisPlantID, traitObservations, note
        case locationName, photoPath, observationLens, revisitOfID, seriesID
        case phenologyMarkers, subjectID, findings, identityConfirmed
    }

    init(
        id: String = UUID().uuidString,
        createdAt: Date = .now,
        source: PlantObservationSource,
        hypothesisPlantID: String?,
        traitObservations: [String: String],
        note: String,
        locationName: String,
        photoPath: String?,
        observationLens: ObservationLens? = nil,
        revisitOfID: String? = nil,
        seriesID: String? = nil,
        phenologyMarkers: [PlantPhenologyMarker]? = nil,
        subjectID: String? = nil,
        findings: [PlantObservationFinding]? = nil,
        identityConfirmed: Bool = false
    ) {
        self.id = id
        self.createdAt = createdAt
        self.source = source
        self.hypothesisPlantID = hypothesisPlantID
        self.traitObservations = traitObservations
        self.note = note
        self.locationName = locationName
        self.photoPath = photoPath
        self.observationLens = observationLens
        self.revisitOfID = revisitOfID
        self.seriesID = seriesID
        self.phenologyMarkers = phenologyMarkers
        self.subjectID = subjectID
        self.findings = findings
        self.identityConfirmed = identityConfirmed
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        source = try container.decode(PlantObservationSource.self, forKey: .source)
        hypothesisPlantID = try container.decodeIfPresent(String.self, forKey: .hypothesisPlantID)
        traitObservations = try container.decodeIfPresent(
            [String: String].self,
            forKey: .traitObservations
        ) ?? [:]
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        locationName = try container.decodeIfPresent(String.self, forKey: .locationName) ?? ""
        photoPath = try container.decodeIfPresent(String.self, forKey: .photoPath)
        observationLens = try container.decodeIfPresent(ObservationLens.self, forKey: .observationLens)
        revisitOfID = try container.decodeIfPresent(String.self, forKey: .revisitOfID)
        seriesID = try container.decodeIfPresent(String.self, forKey: .seriesID)
        phenologyMarkers = try container.decodeIfPresent(
            [PlantPhenologyMarker].self,
            forKey: .phenologyMarkers
        )
        subjectID = try container.decodeIfPresent(String.self, forKey: .subjectID)
        findings = try container.decodeIfPresent(
            [PlantObservationFinding].self,
            forKey: .findings
        )
        identityConfirmed = try container.decodeIfPresent(
            Bool.self,
            forKey: .identityConfirmed
        ) ?? false
    }

    var season: ObservationSeason {
        ObservationSeason(date: createdAt)
    }

    var recordedPhenologyMarkers: [PlantPhenologyMarker] {
        phenologyMarkers ?? []
    }

    var recordedFindings: [PlantObservationFinding] {
        findings ?? []
    }

    /// Rehydrates records written before identity confirmation was persisted.
    /// Older completed discoveries are still considered confirmed so adding
    /// progressive codex unlocks does not hide knowledge the learner already earned.
    func confirmingIdentity() -> PlantObservationRecord {
        guard !identityConfirmed else { return self }
        return PlantObservationRecord(
            id: id,
            createdAt: createdAt,
            source: source,
            hypothesisPlantID: hypothesisPlantID,
            traitObservations: traitObservations,
            note: note,
            locationName: locationName,
            photoPath: photoPath,
            observationLens: observationLens,
            revisitOfID: revisitOfID,
            seriesID: seriesID,
            phenologyMarkers: phenologyMarkers,
            subjectID: subjectID,
            findings: findings,
            identityConfirmed: true
        )
    }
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
    var usesPresetMedia = false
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
        case usesPresetMedia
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
        usesPresetMedia = try container.decodeIfPresent(
            Bool.self,
            forKey: .usesPresetMedia
        ) ?? false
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
        candidates: [PlantProfile] = SampleContent.plants
    ) -> Bool {
        AdaptivePlantIdentification(
            candidates: candidates,
            observations: plantTraitObservations,
            selectedPlantID: selectedHostPlantID
        )
        .canConfirmSelection
    }

    mutating func finishPlantRecognition(
        candidates: [PlantProfile] = SampleContent.plants
    ) {
        guard isPlantRecognitionReady(candidates: candidates) else { return }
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
