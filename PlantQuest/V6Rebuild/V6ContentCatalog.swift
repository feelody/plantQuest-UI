import Foundation

/// Content is independent of user progress. A future downloader can satisfy
/// this interface without changing the catalog, garden or task executor.
nonisolated protocol V6ContentSource: Sendable {
    func data(named name: String) throws -> Data
}

nonisolated struct V6BundledContentSource: V6ContentSource {
    var bundle: Bundle = .main
    func data(named name: String) throws -> Data {
        guard let url = bundle.url(forResource: name, withExtension: "json")
                ?? bundle.url(forResource: name, withExtension: "json", subdirectory: "Resources/Content") else {
            throw V6ContentError.invalid("缺少内容文件：\(name)")
        }
        return try Data(contentsOf: url)
    }
}

nonisolated struct V6DirectoryContentSource: V6ContentSource {
    let directory: URL
    func data(named name: String) throws -> Data {
        try Data(contentsOf: directory.appendingPathComponent(name).appendingPathExtension("json"))
    }
}

nonisolated enum V6ContentError: Error, LocalizedError {
    case invalid(String)
    var errorDescription: String? { if case let .invalid(message) = self { message } else { nil } }
}

nonisolated struct V6ContentResource: Codable, Sendable, Equatable {
    let asset: String?
    let remoteURL: String?
    let symbol: String?
}

nonisolated struct V6PlantDefinition: Codable, Identifiable, Sendable, Equatable {
    enum Category: String, Codable { case tree, flower }
    struct Capabilities: Codable, Sendable, Equatable {
        let recognition: Bool
        let planting: Bool
        let twin: Bool
    }
    struct Trait: Codable, Sendable, Equatable { let title: String; let detail: String }
    struct TwinStage: Codable, Identifiable, Sendable, Equatable {
        let id: String
        let label: String
        let caption: String
        let title: String
        let artwork: V6ContentResource
        let overlay: V6ContentResource?
        let discoveredLabel: String?
        let discoveredTitle: String?
        var dimension: String? = nil
        var state: String? = nil
        var referenceOnly: Bool? = nil
        var sourceNodeID: String? = nil
        /// Contact point on the shared 360×400 stage canvas, in source pixels.
        var groundAnchor: [Double]? = nil
    }
    struct Garden: Codable, Sendable, Equatable {
        struct Footprint: Codable, Sendable, Equatable { let columns: Int; let rows: Int }
        struct Stage: Codable, Sendable, Equatable {
            let minimumGrowth: Int
            let artwork: V6ContentResource
            let rect: [Double]
        }
        let footprint: Footprint
        let groundCenter: [Double]
        let referenceCellWidth: Double
        let stages: [Stage]
        let demoMatureScale: Double
        let seedPrice: Int?
        let environmentArtworks: [String: V6ContentResource]?
        func stage(for growth: Int) -> Stage? { stages.last { $0.minimumGrowth <= growth } ?? stages.first }
    }
    let id: String
    let name: String
    let scientificName: String
    let category: Category
    let modelIDs: [String]
    let summary: String
    let habitat: String
    let season: String
    let observationTip: String
    let traits: [Trait]
    let capabilities: Capabilities
    let thumbnail: V6ContentResource
    let garden: Garden?
    let twinAssets: [String: V6ContentResource]
    let twinStages: [TwinStage]?
    var hasTwinTimeline: Bool { (twinStages?.count ?? 0) > 1 }
    var resources: [V6ContentResource] {
        var result = [thumbnail]
        result += garden?.stages.map(\.artwork) ?? []
        result += Array(twinAssets.values)
        if let artworks = garden?.environmentArtworks { result += Array(artworks.values) }
        for stage in twinStages ?? [] {
            result.append(stage.artwork)
            if let overlay = stage.overlay { result.append(overlay) }
        }
        return result
    }
}

/// All stages share one scale and one ground point; different foliage bounds
/// must never recenter or resize the trunk when the selected stage changes.
nonisolated struct V6TwinStagePlacement {
    let scale: Double
    let groundX: Double
    let groundY: Double
    init(width: Double, height: Double, anchors: [[Double]]) {
        let points = anchors.isEmpty ? [[180.0,360.0]] : anchors
        let left = points.map { $0[0] }.max() ?? 180
        let right = points.map { 360 - $0[0] }.max() ?? 180
        let above = points.map { $0[1] }.max() ?? 360
        scale = max(0,min(width / max(1,2 * max(left,right)),height * 0.9 / max(1,above)))
        groundX = width / 2;groundY = height * 0.9
    }
    func origin(anchor: [Double]) -> (x: Double,y: Double) {
        (groundX - anchor[0] * scale,groundY - anchor[1] * scale)
    }
}

/// Fixed interaction templates; content supplies questions, organs and views.
nonisolated struct V6ObservationGuide: Codable, Sendable, Equatable {
    enum Template: String, Codable { case compareChange, presenceCheck, featureNoticing }
    let template: Template
    let question: String
    let captureTitle: String
    let captureHint: String
    let expressionPrompt: String
    let organs: [String]
    let outcomes: [String]
    let modelStageIDs: [String]
    let helpSteps: [String]
    var outcomeKinds: [String: String]? = nil

    static let free = Self(template: .featureNoticing, question: "看看它今天的样子", captureTitle: "拍下你想观察的部位",
                           captureHint: "先找到同一株植物，叶、花、果实、枝条或整株都可以。", expressionPrompt: "说说你看到的样子，没有变化或没看清也可以说",
                           organs: ["整株", "叶片", "花", "果实", "种子", "枝条", "芽", "树皮"],
                           outcomes: ["有新的发现", "没有明显变化", "这次没看清"], modelStageIDs: [], helpSteps: ["找一个你能看清的部位。", "说说它的颜色、形状或数量。"])

    static func legacy(target: String?) -> Self {
        let fruit = target == "fruit"
        return Self(template: fruit ? .presenceCheck : .compareChange,
                    question: fruit ? "枝条上的繁殖部位是什么样子？" : "叶色和上次有什么不同？",
                    captureTitle: fruit ? "拍下同一处枝条" : "拍下同一处叶片",
                    captureHint: "对照这株植物的旧照片，记录你在现场真正看到的样子。",
                    expressionPrompt: "描述一个你看见的特征，没有变化或没看清也可以说",
                    organs: fruit ? ["果实", "种子", "枝条"] : ["叶片", "叶片 · 叶缘", "叶片 · 叶脉"],
                    outcomes: fruit ? ["看见了", "观察过但没看见", "这次没看清"] : ["叶色有变化", "没有明显变化", "这次没看清"],
                    modelStageIDs: fruit ? ["fruit"] : ["green", "yellow"],
                    helpSteps: ["先指出你正在看的部位。", "留意颜色、形状或数量，说说真正看到的样子。"])
    }
}

/// Windows invite verification; they are not assertions about an individual.
nonisolated struct V6ObservationSchedule: Codable, Sendable, Equatable {
    struct Window: Codable, Sendable, Equatable {
        let id: String
        let city: String
        let startMonthDay: Int
        let endMonthDay: Int
        let suggestedStageID: String
        let sourceURLs: [String]
        var thermalRule: V6ThermalPhenologyRule? = nil
    }
    struct EvidenceFollowUp: Codable, Sendable, Equatable {
        let observedStageIDs: [String]
        let afterDays: Int
        let expiresAfterDays: Int
        var thermalRule: V6ThermalPhenologyRule? = nil
    }
    let windows: [Window]
    let evidenceFollowUp: EvidenceFollowUp?
    let quietDays: Int
}

nonisolated struct V6TaskReward: Codable, Sendable, Equatable {
    let points: Int
    let experience: Int
}

nonisolated struct V6TaskDefinition: Codable, Identifiable, Sendable, Equatable {
    enum Template: String, Codable { case observation, environmentAdjustment }
    enum EnvironmentCondition: String, Codable { case wetSoil, insufficientLight }
    struct Trigger: Codable, Sendable, Equatable {
        let minimumGrowth: Int
        let demoMinimumGrowth: Int?
        let demoRequiresExploration: Bool?
        let requiresArchive: Bool
        var manualOnly: Bool? = nil
    }
    struct Letter: Codable, Sendable, Equatable {
        let title: String
        let body: String
        let action: String
        let signature: String
        let recoveryTitle: String?
        let recoveryBody: String?
    }
    let id: String
    let version: Int
    let speciesIDs: [String]
    let template: Template
    let target: String?
    let trigger: Trigger
    let letter: Letter
    let finding: String
    let knowledge: String
    let companionExplanation: String
    let realRevisitKnowledge: String
    let rewards: [String: V6TaskReward]
    let recoverySeconds: Double?
    let environmentCondition: EnvironmentCondition?
    var observation: V6ObservationGuide? = nil
    var schedule: V6ObservationSchedule? = nil
    var observationGuide: V6ObservationGuide { observation ?? .legacy(target: target) }
}

nonisolated struct V6PlantCatalogDocument: Codable, Sendable {
    let schemaVersion: Int
    let contentVersion: Int
    var plants: [V6PlantDefinition]
}
nonisolated struct V6TaskCatalogDocument: Codable, Sendable {
    let schemaVersion: Int
    let contentVersion: Int
    var tasks: [V6TaskDefinition]
}

nonisolated final class V6ContentCatalog: Sendable {
    let plants: [V6PlantDefinition]
    let tasks: [V6TaskDefinition]
    let plantVersion: Int
    let taskVersion: Int
    let loadError: String?

    static let shared = load(source: V6BundledContentSource())

    static func load(source: any V6ContentSource) -> V6ContentCatalog {
        do { return try V6ContentCatalog(source: source) }
        catch { return V6ContentCatalog(error: error.localizedDescription) }
    }

    private init(error: String) {
        plants = []; tasks = []; plantVersion = 0; taskVersion = 0; loadError = error
    }

    init(source: any V6ContentSource, fallback: (any V6ContentSource)? = nil,
         assetExists: ((String) -> Bool)? = nil) throws {
        let loaded: (V6PlantCatalogDocument, V6TaskCatalogDocument)
        do { loaded = try Self.read(source, assetExists: assetExists) }
        catch {
            guard let fallback else { throw error }
            loaded = try Self.read(fallback, assetExists: assetExists)
        }
        plants = loaded.0.plants; tasks = loaded.1.tasks
        plantVersion = loaded.0.contentVersion; taskVersion = loaded.1.contentVersion
        loadError = nil
    }

    func plant(_ id: String) -> V6PlantDefinition? {
        plants.first { $0.id == id || $0.modelIDs.contains(id) }
    }
    func task(_ id: String) -> V6TaskDefinition? { tasks.first { $0.id == id } }
    func observationTask(speciesID: String, target: String = "leafColor") -> V6TaskDefinition? {
        tasks.first { $0.template == .observation && $0.speciesIDs.contains(plant(speciesID)?.id ?? speciesID) && $0.target == target }
    }

    private static func read(_ source: any V6ContentSource, assetExists: ((String) -> Bool)?) throws
        -> (V6PlantCatalogDocument, V6TaskCatalogDocument) {
        let decoder = JSONDecoder()
        let plants = try decoder.decode(V6PlantCatalogDocument.self, from: source.data(named: "v6-plants"))
        let tasks = try decoder.decode(V6TaskCatalogDocument.self, from: source.data(named: "v6-tasks"))
        try validate(plants, tasks, assetExists: assetExists)
        return (plants, tasks)
    }

    static func validate(_ plants: V6PlantCatalogDocument, _ tasks: V6TaskCatalogDocument,
                         assetExists: ((String) -> Bool)? = nil) throws {
        func check(_ condition: Bool, _ message: String) throws {
            if !condition { throw V6ContentError.invalid(message) }
        }
        try check(plants.schemaVersion == 1 && tasks.schemaVersion == 1, "内容格式版本不受支持")
        try check(plants.contentVersion > 0 && tasks.contentVersion > 0, "内容版本无效")
        let ids = plants.plants.map(\.id)
        try check(!ids.isEmpty && Set(ids).count == ids.count && !ids.contains(""), "物种 ID 为空或重复")
        for plant in plants.plants {
            try check(plant.modelIDs.allSatisfy { !Set(ids.filter { $0 != plant.id }).contains($0) }, "识别映射与物种 ID 冲突：\(plant.id)")
        }
        let modelIDs = plants.plants.flatMap(\.modelIDs)
        try check(Set(modelIDs).count == modelIDs.count, "识别物种映射重复")
        try check(Set(tasks.tasks.map(\.id)).count == tasks.tasks.count, "任务 ID 重复")
        for plant in plants.plants {
            try check(!plant.name.isEmpty, "物种名称为空：\(plant.id)")
            try check(!plant.capabilities.recognition || !plant.modelIDs.isEmpty, "识别能力缺少模型映射：\(plant.id)")
            try check(!plant.capabilities.twin || plant.twinAssets["overview"] != nil, "分身缺少素材：\(plant.id)")
            try check(!plant.capabilities.planting || plant.garden != nil, "种植缺少占格和素材：\(plant.id)")
            if let stages = plant.twinStages {
                try check(plant.capabilities.twin && !stages.isEmpty
                          && Set(stages.map(\.id)).count == stages.count, "分身阶段无效：\(plant.id)")
                try check(stages.allSatisfy { !$0.id.isEmpty && !$0.label.isEmpty
                    && !$0.caption.isEmpty && !$0.title.isEmpty }, "分身阶段文案为空：\(plant.id)")
                try check(stages.allSatisfy { stage in
                    stage.dimension == nil || ["growth", "leaf", "flower", "reproductive"].contains(stage.dimension!)
                }, "分身状态维度无效：\(plant.id)")
                try check(stages.allSatisfy { stage in
                    guard let anchor = stage.groundAnchor else { return true }
                    return anchor.count == 2 && anchor.allSatisfy(\.isFinite) && (0...360).contains(anchor[0]) && (0...400).contains(anchor[1])
                }, "分身接地点无效：\(plant.id)")
            }
            if let garden = plant.garden {
                try check((1...17).contains(garden.footprint.columns) && (1...17).contains(garden.footprint.rows), "占格无效：\(plant.id)")
                try check(garden.groundCenter.count == 2 && garden.groundCenter.allSatisfy(\.isFinite) && garden.referenceCellWidth.isFinite && garden.referenceCellWidth > 0 && garden.demoMatureScale.isFinite && garden.demoMatureScale > 0, "落点无效：\(plant.id)")
                try check(garden.stages.map(\.minimumGrowth) == [0,15,40,80], "成长阶段无效：\(plant.id)")
                for stage in garden.stages {
                    try check(stage.rect.count == 4 && stage.rect.allSatisfy(\.isFinite) && stage.rect[2] > 0 && stage.rect[3] > 0, "绘制尺寸无效：\(plant.id)")
                }
            }
            for resource in plant.resources {
                try check(resource.asset?.isEmpty == false || resource.symbol?.isEmpty == false || resource.remoteURL?.hasPrefix("https://") == true, "资源引用无效：\(plant.id)")
                if let asset = resource.asset, let assetExists {
                    try check(assetExists(asset), "缺少素材：\(asset)")
                }
            }
        }
        for task in tasks.tasks {
            try check(!task.id.isEmpty && task.version > 0 && !task.speciesIDs.isEmpty && task.speciesIDs.allSatisfy(Set(ids).contains), "任务物种引用无效：\(task.id)")
            try check((0...100).contains(task.trigger.minimumGrowth) && (0...100).contains(task.trigger.demoMinimumGrowth ?? task.trigger.minimumGrowth), "任务触发条件无效：\(task.id)")
            let actions: Set<String> = task.template == .observation ? ["observation", "realRevisit"] : ["adjustment"]
            try check(Set(task.rewards.keys).isSubset(of: actions), "任务奖励动作不受支持：\(task.id)")
            try check(task.rewards.values.allSatisfy { $0.points >= 0 && $0.experience >= 0 }, "任务奖励无效：\(task.id)")
            if task.template == .observation {
                try check(["leafColor","fruit","flower","newLeaf","seedhead"].contains(task.target ?? "") && task.rewards["realRevisit"] != nil, "观察任务动作无效：\(task.id)")
                if let guide = task.observation {
                    try check(!guide.question.isEmpty && !guide.captureTitle.isEmpty && !guide.captureHint.isEmpty
                              && !guide.expressionPrompt.isEmpty && !guide.organs.isEmpty
                              && Set(guide.organs).count == guide.organs.count && guide.organs.allSatisfy { !$0.isEmpty }
                              && !guide.outcomes.isEmpty && Set(guide.outcomes).count == guide.outcomes.count
                              && guide.outcomes.allSatisfy { !$0.isEmpty } && !guide.helpSteps.isEmpty,
                              "观察引导不完整：\(task.id)")
                    if let kinds = guide.outcomeKinds {
                        try check(Set(kinds.keys) == Set(guide.outcomes) && kinds.values.allSatisfy { ["present", "notSeen", "uncertain"].contains($0) }, "观察结果含义无效：\(task.id)")
                    }
                    for species in plants.plants where task.speciesIDs.contains(species.id) {
                        let stages = Set((species.twinStages ?? []).map(\.id))
                        try check(Set(guide.modelStageIDs).isSubset(of: stages), "观察阶段不存在：\(task.id)")
                    }
                }
                if let schedule = task.schedule {
                    try check(Set(schedule.windows.map { "\($0.city):\($0.id)" }).count == schedule.windows.count, "城市节律窗口重复：\(task.id)")
                    try check((1...30).contains(schedule.quietDays), "观察冷却无效：\(task.id)")
                    if let followUp = schedule.evidenceFollowUp {
                        try check(!followUp.observedStageIDs.isEmpty && followUp.afterDays >= schedule.quietDays
                                  && followUp.expiresAfterDays > followUp.afterDays && followUp.expiresAfterDays <= 90,
                                  "现场核对周期无效：\(task.id)")
                    }
                    for species in plants.plants where task.speciesIDs.contains(species.id) {
                        let ids = Set((species.twinStages ?? []).map(\.id))
                        try check(Set(schedule.evidenceFollowUp?.observedStageIDs ?? []).isSubset(of: ids), "现场阶段引用无效：\(task.id)")
                        for window in schedule.windows {
                            func validDay(_ value: Int) -> Bool {
                                var calendar = Calendar(identifier: .gregorian)
                                calendar.timeZone = TimeZone(secondsFromGMT: 0)!
                                guard let date = calendar.date(from: DateComponents(year: 2025, month: value / 100, day: value % 100)) else { return false }
                                return calendar.component(.month, from: date) * 100 + calendar.component(.day, from: date) == value
                            }
                            try check(!window.id.isEmpty && ["杭州市", "上海市"].contains(window.city)
                                      && validDay(window.startMonthDay) && validDay(window.endMonthDay)
                                      && ids.contains(window.suggestedStageID) && !window.sourceURLs.isEmpty
                                      && window.sourceURLs.allSatisfy { $0.hasPrefix("https://") }, "城市节律窗口无效：\(task.id)")
                        }
                    }
                }
            } else {
                try check(task.environmentCondition != nil && task.rewards["adjustment"] != nil && (task.recoverySeconds ?? 0).isFinite && (task.recoverySeconds ?? 0) > 0, "环境任务规则无效：\(task.id)")
            }
        }
    }
}
