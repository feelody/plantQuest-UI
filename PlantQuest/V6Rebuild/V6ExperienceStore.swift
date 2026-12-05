import Combine
import CoreGraphics
import Foundation
 #if canImport(UIKit)
import UIKit
#endif

enum V6ExperienceMode: String, CaseIterable, Identifiable {
    case formal
    case demo
    case demoTwo
    case competition

    var id: String { rawValue }
    var title: String {
        return switch self {
        case .formal: "正式花园"
        case .demo: "演示 1 · 认识植物"
        case .demoTwo: "演示 2 · 商店与花园"
        case .competition: "比赛演示"
        }
    }
    var isDemo: Bool { self == .demo || self == .demoTwo }
    var persistsProgress: Bool { self == .formal || self == .competition }
}

struct V6GardenCell: Codable, Hashable, Identifiable {
    let column: Int
    let row: Int

    var id: String { "\(column)-\(row)" }
}

enum V6GardenGround: String, CaseIterable, Identifiable {
    case grass, soil, path

    // Soil is rendered as a ground type, but is created only by the dig tool.
    static let pavingOptions: [Self] = [.path, .grass]

    var id: Self { self }
    var title: String {
        return switch self {
        case .grass: "草地"
        case .soil: "耕地"
        case .path: "小路"
        }
    }

    var imageName: String {
        return switch self {
        case .grass: "GardenGroundGrass"
        case .soil: "GardenGroundSoilEdge"
        case .path: "GardenGroundPath"
        }
    }
}

struct V6BadgeWallPlacement: Codable, Equatable, Identifiable {
    let badgeID: String
    var x: Double
    var y: Double

    var id: String { badgeID }

    init(badgeID: String, x: Double, y: Double) {
        self.badgeID = badgeID
        self.x = min(0.88, max(0.12, x))
        self.y = min(0.80, max(0.25, y))
    }
}

/// Stable strings keep pre-catalog JSON snapshots and inventory keys readable.
/// New plants can be added to the catalog without extending a Swift enum.
nonisolated struct V6GardenObjectKind: RawRepresentable, Codable, Hashable, CaseIterable, Identifiable, Sendable {
    let rawValue: String
    init?(rawValue: String) {
        guard !rawValue.isEmpty else { return nil }
        self.rawValue = rawValue
    }
    private init(_ id: String) { rawValue = id }
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        rawValue = try container.decode(String.self)
        guard !rawValue.isEmpty else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "Empty garden item ID") }
    }
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
    static let ginkgo = Self("ginkgo")
    static let cherry = Self("cherry")
    static let maple = Self("maple")
    static let hydrangea = Self("hydrangea")
    static let sunflower = Self("sunflower")
    static let dandelion = Self("dandelion")
    static let rose = Self("rose")
    static let camphor = Self("camphor")
    static let bench = Self("bench")
    static let flowerbox = Self("flowerbox")
    static let lamp = Self("lamp")
    static let stool = Self("stool")
    static let observationDesk = Self("observationDesk")
    static let birdBath = Self("birdBath")
    static let toolRack = Self("toolRack")
    static let sign = Self("sign")
    static let trellis = Self("trellis")
    static let fountain = Self("fountain")
    static let swing = Self("swing")
    static let well = Self("well")
    static let birdStation = Self("birdStation")
    static let ordinaryFurniture: [Self] = [.bench, .flowerbox, .lamp, .stool, .observationDesk, .birdBath, .toolRack, .sign, .trellis, .fountain, .swing, .well, .birdStation]
    static var furniture: [Self] { ordinaryFurniture + (V6HarvestCatalog.shared?.furniture.map(\.kind) ?? []) }
    var merchantFurniture: V6HarvestCatalog.Furniture? { V6HarvestCatalog.shared?.item(rawValue) }
    static var allCases: [Self] {
        V6ContentCatalog.shared.plants.filter { $0.capabilities.planting }.compactMap { Self(rawValue: $0.id) } + furniture
    }
    var definition: V6PlantDefinition? { V6ContentCatalog.shared.plant(rawValue) }
    var id: String { rawValue }
    var isPlant: Bool { definition != nil }
    var isKnown: Bool { definition != nil || Self.furniture.contains(self) }
    var canPlant: Bool { definition?.capabilities.planting == true }
    var canViewTwin: Bool { definition?.capabilities.twin == true }
    var title: String {
        if let definition { return definition.name }
        if let item = merchantFurniture { return item.title }
        return switch self {
        case .bench: "花台长椅"
        case .flowerbox: "木质花箱"
        case .lamp: "叶灯"
        case .stool: "花园圆凳"
        case .observationDesk: "植物观察桌"
        case .birdBath: "小鸟饮水台"
        case .toolRack: "园艺工具架"
        case .sign: "植物指示牌"
        case .trellis: "开花藤架"
        case .fountain: "小喷泉"
        case .swing: "花园秋千"
        case .well: "小石井"
        case .birdStation: "小鸟驿站"
        default: rawValue
        }
    }
    var artworkName: String {
        return switch self {
        case .bench: "Bench"
        case .flowerbox: "Flowerbox"
        case .lamp: "LeafLamp"
        case .stool: "Stool"
        case .observationDesk: "ObservationDesk"
        case .birdBath: "BirdBath"
        case .toolRack: "ToolRack"
        case .sign: "Sign"
        case .trellis: "Trellis"
        case .fountain: "Fountain"
        case .swing: "Swing"
        case .well: "Well"
        case .birdStation: "BirdStation"
        default: rawValue
        }
    }
    func imageName(for growth: Int = 0) -> String {
        if let definition { return definition.garden?.stage(for: growth)?.artwork.asset ?? definition.thumbnail.asset ?? "" }
        if let item = merchantFurniture { return item.asset }
        return "GardenFurniture\(artworkName)"
    }
    var footprint: (columns: Int, rows: Int) {
        if let garden = definition?.garden { return (garden.footprint.columns, garden.footprint.rows) }
        if let item = merchantFurniture { return (item.columns, item.rows) }
        switch self {
        case .bench, .flowerbox, .observationDesk, .toolRack, .trellis, .well: return (3,3)
        case .lamp, .birdBath, .birdStation: return (2,2)
        case .fountain, .swing: return (4,4)
        default: return (1,1)
        }
    }
    var shopCost: Int? {
        if let definition { return definition.garden?.seedPrice }
        switch self {
        case .bench: return 90
        case .flowerbox: return 70
        case .lamp: return 65
        case .observationDesk: return 85
        case .stool: return 45
        case .birdBath: return 75
        default: return nil
        }
    }
    var pointCost: Int { shopCost ?? .max }
}

struct V6GardenObject: Codable, Identifiable, Equatable {
    let id: UUID
    let kind: V6GardenObjectKind
    var anchor: V6GardenCell
    var facesRight: Bool
    var growth: Int
    var lastCareAt: Date?
    var lastHarvestAt: Date?
    var harvestBatch: V6HarvestBatch?
    var plantedAt: Date?
    var growthUpdatedAt: Date?
    var preciseGrowth: Double?
    var growthPausedAt: Date?
    var growthPausedDuration: TimeInterval?
    var careDay: Date?
    var careCount: Int?
    var demoWaterCount: Int?
    var demoFertilizerCount: Int?
    // Page 5 uses authored scene sprites, independently of the occupied cells.
    var sceneArtwork: String?

    var isEnvironmentArtwork: Bool {
        guard let sceneArtwork else { return false }
        return kind.definition?.garden?.environmentArtworks?.values.contains { $0.asset == sceneArtwork } == true
    }

    /// Furniture always uses Page 6, including previously saved scene overrides.
    var artworkAsset: String {
        if let item = kind.merchantFurniture { return item.asset + (facesRight ? "Right" : "") }
        switch sceneArtwork {
        case "V6DemoCherry", "V6DemoCherrySmall": return "V6DemoCherryHD"
        case "V6DemoHydrangea": return "V6DemoHydrangeaHD"
        case "V6DemoRose": return "V6DemoRoseHD"
        default: return kind.isPlant ? (sceneArtwork ?? kind.imageName(for: growth)) : kind.imageName(for: growth)
        }
    }

    init(id: UUID = UUID(), kind: V6GardenObjectKind, anchor: V6GardenCell,
         facesRight: Bool = false, growth: Int = 0, lastCareAt: Date? = nil,
         lastHarvestAt: Date? = nil) {
        self.id = id
        self.kind = kind
        self.anchor = anchor
        self.facesRight = facesRight
        self.growth = growth
        self.lastCareAt = lastCareAt
        self.lastHarvestAt = lastHarvestAt
        plantedAt = .now
        growthUpdatedAt = .now
    }

    var occupiedCells: Set<V6GardenCell> {
        let size = footprint
        return Set((0..<size.columns).flatMap { column in
            (0..<size.rows).map { row in
                V6GardenCell(column: anchor.column + column, row: anchor.row + row)
            }
        })
    }

    var footprint: (columns: Int, rows: Int) {
        let base = kind.footprint
        return kind.merchantFurniture != nil && facesRight ? (base.rows, base.columns) : base
    }

    var mirrorsArtwork: Bool { facesRight && kind.merchantFurniture == nil }

    func nextCareAt(at now: Date = .now) -> Date? {
        V6ProgressionPolicy.nextCareAt(count: careCount, lastCareAt: lastCareAt, now: now)
    }

    func careState(at now: Date = .now) -> V6PlantCareState {
        if let next = nextCareAt(at: now), now < next { return .cooldown }
        if growth >= 100 { return .mature }
        if now.timeIntervalSince(lastCareAt ?? plantedAt ?? now) - (growthPausedDuration ?? 0) >= V6ProgressionPolicy.pauseAfter { return .paused }
        return .growing
    }

    mutating func advanceGrowth(to now: Date, pausesWithoutCare: Bool = true) {
        guard kind.isPlant, growthPausedAt == nil else { return }
        let checkpoint = growthUpdatedAt ?? now
        guard now >= checkpoint else { return }
        if plantedAt == nil { plantedAt = checkpoint }
        let stop = (lastCareAt ?? plantedAt ?? checkpoint).addingTimeInterval(V6ProgressionPolicy.pauseAfter + (growthPausedDuration ?? 0))
        let elapsed = max(0, (pausesWithoutCare ? min(now, stop) : now).timeIntervalSince(checkpoint))
        let precise = min(100, (preciseGrowth ?? Double(growth)) + elapsed * 100 / V6ProgressionPolicy.growthDuration(for: kind))
        growth = Int(precise)
        preciseGrowth = precise
        growthUpdatedAt = now
    }

    mutating func resumeGrowth(at now: Date) {
        // Older retrieved plants have no pause timestamp. Their last checkpoint
        // is the safest boundary: never invent growth while they were in a bag.
        let pausedAt = growthPausedAt ?? growthUpdatedAt ?? now
        growthPausedDuration = (growthPausedDuration ?? 0) + max(0, now.timeIntervalSince(pausedAt))
        growthPausedAt = nil
        growthUpdatedAt = now
    }
}

enum V6PhotoOrigin: String, Codable {
    case example
    case camera
    case library
}

struct V6CropRect: Codable, Equatable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double

    init(_ rect: CGRect) {
        x = rect.minX
        y = rect.minY
        width = rect.width
        height = rect.height
    }

    var cgRect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}

struct V6ObservationPhoto: Codable, Identifiable {
    let id: UUID
    let origin: V6PhotoOrigin
    var imagePath: String
    let cropRect: V6CropRect?
    let capturedAt: Date
    var isRevisit: Bool?
    var observationNote: String?
    var observedChange: String?
    var learningNote: String?
    var recognitionGroupID: UUID?
    var evidenceRound: Int?
    var respondingToLetterID: UUID?
    var markedPoint: V6ObservationPoint?
    var observationOrgan: String?
    var observedStageID: String?
    var stateAnalysis: V6PlantStateAnalysis?
    var machineStageIDs: [String]?
    var stateComparison: V6PlantStateComparison?
    var confirmedState: V6InitialPlantState?

    /// Manual confirmation overrides the same dimension, retaining other
    /// simultaneous observations and the original model output for audit.
    func fieldStageIDs(plant: V6PlantDefinition) -> [String] {
        if let confirmedState, confirmedState.isValid(for: plant) {
            let ids = confirmedState.stageIDs(for: plant)
            let current = confirmedState.currentStageID(for: plant)
            return [current].compactMap { $0 } + ids.filter { $0 != current }.sorted()
        }
        let validAnalysis = stateAnalysis?.photoID == id && stateAnalysis.map { plant.modelIDs.contains($0.speciesID) } == true && origin == .camera
        let mapped = (validAnalysis ? machineStageIDs ?? [] : []).filter { id in
            plant.twinStages?.contains(where: { $0.id == id && $0.referenceOnly != true }) == true
        }
        guard let observedStageID,
              let manual = plant.twinStages?.first(where: { $0.id == observedStageID && $0.referenceOnly != true }) else { return mapped }
        return [observedStageID] + mapped.filter { id in
            plant.twinStages?.first(where: { $0.id == id })?.dimension != manual.dimension
        }
    }

    init(id: UUID = UUID(), origin: V6PhotoOrigin, imagePath: String,
         cropRect: V6CropRect? = nil, capturedAt: Date = .now) {
        self.id = id
        self.origin = origin
        self.imagePath = imagePath
        self.cropRect = cropRect
        self.capturedAt = capturedAt
    }
}

/// Persisted separately from completed observations; both paths can resume.
struct V6ObservationDraft: Codable {
    var note: String = ""
    var outcome: String = ""
    var organ: String = ""
    var point: V6ObservationPoint?
    var photo: V6ObservationPhoto?
    var stageID: String?
    var confirmedSamePlant: Bool?
    var plantState: V6InitialPlantState?
    var plantStatePreviewField: V6InitialPlantState.PreviewField?

    static func key(archiveID: UUID, letterID: UUID?, digital: Bool) -> String {
        "\(digital ? "digital" : "onsite"):\(archiveID):\(letterID?.uuidString ?? "free")"
    }
}

struct V6PlantLocationFix: Codable, Equatable {
    let latitude: Double
    let longitude: Double
    let accuracy: Double
    let capturedAt: Date
    let address: String
    let city: String?
    var isValid: Bool {
        latitude.isFinite && longitude.isFinite && (-90...90).contains(latitude) &&
            (-180...180).contains(longitude) && accuracy.isFinite && accuracy >= 0 && capturedAt.timeIntervalSinceReferenceDate.isFinite
    }
}

struct V6PlantArchive: Codable, Identifiable {
    let id: UUID
    var species: String?
    var nickname: String
    var isExample: Bool
    var isBoundToRealPlant: Bool
    var locationHint: String?
    var locationFix: V6PlantLocationFix?
    var initialStateHistory: [V6InitialPlantState]?
    var photos: [V6ObservationPhoto]
    // Optional metadata keeps pre-model formal snapshots readable.
    var recognition: V6ConfirmedPlant?
    var observationCity: String?
    var observationLocationInitialized: Bool?
    var observationCityInferred: Bool?
    var pausesObservationInvitations: Bool?

    /// Whole-plant and detail photos from one recognition are one encounter.
    var observationPhotos: [V6ObservationPhoto] {
        var seen: Set<UUID> = []
        return photos.sorted { $0.capturedAt < $1.capturedAt }.filter { photo in
            seen.insert(photo.recognitionGroupID ?? photo.id).inserted
        }
    }

    init(id: UUID = UUID(), species: String?, nickname: String,
         isExample: Bool, isBoundToRealPlant: Bool,
         locationHint: String? = nil, photos: [V6ObservationPhoto]) {
        self.id = id
        self.species = species
        self.nickname = nickname
        self.isExample = isExample
        self.isBoundToRealPlant = isBoundToRealPlant
        self.locationHint = locationHint
        self.photos = photos
    }
}

enum V6FirstGardenGuideStep: Equatable {
    case explore, dig, plant, water, decorate, moveFurniture
}

struct V6ExperienceSnapshot: Codable {
    static let columns = 17
    static let rows = 17
    static let legacyStarterCells: Set<V6GardenCell> = Set((7...9).flatMap { row in
        (7...9).map { V6GardenCell(column: $0, row: row) }
    })

    var layoutVersion: Int? = 3
    var points = 0
    var level = 1
    var experience: Int?
    var experienceEvents: Set<String>?
    var careRewardDay: Date?
    var careRewardPoints: Int?
    var presentedCareRewards: Set<String>?
    var dugCells: Set<V6GardenCell> = []
    // Optional so formal-v2 snapshots written before paving remain decodable.
    var pavedCells: Set<V6GardenCell>?
    var fences: [V6FencePiece]?
    var objects: [V6GardenObject] = []
    var inventory: [V6GardenObjectKind: Int] = [:]
    var harvestMaterials: [String: Int]?
    var merchantJourney: V6MerchantJourney?
    var merchantRedemption: V6MerchantRedemption?
    var retrievedPlants: [V6GardenObject]?
    var archives: [V6PlantArchive] = []
    var pendingPhotos: [V6ObservationPhoto] = []
    var didCompleteGinkgoExample = false
    var didShowFirstDigGuide: Bool?
    var didCompleteFirstGardenGuide: Bool?
    var didReceiveFirstGardenFurniture: Bool?
    var didPlaceFirstGardenFurniture: Bool?
    var didMoveFirstGardenFurniture: Bool?
    var didLearnFirstRevisitGuide: Bool?
    var didRewardFirstRealGinkgo = false
    var earnedBadgeIDs: Set<String> = []
    var earnedBadgeDates: [String: Date] = [:]
    var displayName = "小禾"
    var avatarID: String?
    var crownID: String?
    var gardenName: String?
    var city = ""
    var isLocallySignedIn = false
    var invitedFriendNames: [String] = []
    var isGardenPublic = false
    var likedFriendGarden = false
    var friendGardenReport: String?
    var readLetterIDs: Set<UUID>?
    var resolvedLetterRecords: [UUID: UUID]?
    var letterTargets: [UUID: V6RevisitIntent]?
    var modelObservations: [UUID: String]?
    var modelObservationContexts: [UUID: V6ObservationDraft]?
    var observationDrafts: [String: V6ObservationDraft]?
    var observationSchedulingVersion: Int?
    var activeInteractiveTaskID: UUID?
    var highlightedLetterID: UUID?
    var lastProactiveDay: String?
    var twinStateEstimates: [UUID: [String: V6TwinStateEstimate]]?
    var continuousTwinStates: [UUID: V6ContinuousTwinState]?
    var cloudRevision: Int?
    var cloudPendingWrites: [V6CloudPendingWrite]?
    var cloudConfirmedSnapshot: Data?
    var cloudLocalOnlyPhotoIDs: [UUID]?
    var cloudPendingProfile: V6CloudPendingProfile?
    var cloudLegacyImportWasOffered: Bool?
    var cloudPendingDataResetID: UUID?
    var competitionCollectedPlantKinds: Set<V6GardenObjectKind>?
    var didAcknowledgeBirdUnlock: Bool?
    var didAcknowledgeGardenWrapUp: Bool?
    var didCompleteBirdShopGuide: Bool?
    var acknowledgedFurnitureUnlocks: Set<V6GardenObjectKind>?
    var environmentEvent: V6GardenEnvironmentEvent?
    var contentSchemaVersion: Int?
    var taskInstances: [V6TaskInstance]?
    var environmentFacts: [UUID: V6GardenEnvironmentFacts]?
    var environmentCellFacts: [V6GardenCell: V6GardenEnvironmentFacts]?
    var blockedWaterCells: Set<V6GardenCell>?
    var pendingRewardReceipts: [V6RewardReceipt]?
    var competitionSchemaVersion: Int?
    var competitionTimeOffset: TimeInterval?
    var competitionPhotosID: UUID?
    var competitionBadgeWall: [V6BadgeWallPlacement]?
    var competitionGuideVersion: Int?
    var competitionDidChooseCity: Bool?
    var competitionGuidePlantID: UUID?
    var competitionGuideWatered: Bool?

    var totalExperience: Int { experience ?? V6ProgressionPolicy.minimumExperience(for: level) }

    var displayedGardenName: String {
        gardenName ?? "\(displayName)的小院"
    }

    static var formal: Self {
        var snapshot = Self()
        snapshot.didCompleteFirstGardenGuide = false
        return snapshot
    }

    static var validCells: Set<V6GardenCell> { V6GardenLayout.cells }

    static func isValid(_ cell: V6GardenCell) -> Bool {
        validCells.contains(cell)
    }

    static var demo: Self {
        // Page 5 final garden. Anchors are the row/column labels on the artwork.
        var snapshot = Self()
        snapshot.points = 99_999
        snapshot.level = 5
        snapshot.experience = V6ProgressionPolicy.minimumExperience(for: 5)
        func object(_ kind: V6GardenObjectKind, row: Int, column: Int) -> V6GardenObject {
            var placed = V6GardenObject(kind: kind, anchor: .init(column: column, row: row))
            if kind.isPlant {
                placed.growth = 100
                placed.preciseGrowth = 100
            }
            return placed
        }
        snapshot.objects = [
            object(.birdBath, row: 0, column: 3),
            object(.birdStation, row: 1, column: 5),
            object(.lamp, row: 4, column: 0),
            object(.cherry, row: 3, column: 3),
            object(.cherry, row: 6, column: 3),
            object(.cherry, row: 3, column: 6),
            object(.fountain, row: 6, column: 6),
            object(.hydrangea, row: 12, column: 10),
            object(.rose, row: 10, column: 12),
            object(.rose, row: 14, column: 12),
            object(.hydrangea, row: 12, column: 14)
        ]
        let sceneArt: [String?] = [nil, nil, nil, "V6DemoCherrySmall",
                                   "V6DemoCherry", "V6DemoCherry", nil,
                                   "V6DemoHydrangea", "V6DemoRose", "V6DemoRose", "V6DemoHydrangea"]
        for index in snapshot.objects.indices {
            snapshot.objects[index].sceneArtwork = sceneArt[index]
        }
        snapshot.dugCells = Set(snapshot.objects.filter(\.kind.isPlant).flatMap(\.occupiedCells))
        snapshot.pavedCells = Set((10...15).map { .init(column: $0, row: $0) })
        return snapshot
    }
}

struct V6RewardLine: Identifiable, Codable {
    var id = UUID()
    let title: String
    let points: Int
    let experience: Int
}

struct V6RewardReceipt: Identifiable, Codable {
    var id = UUID()
    let title: String
    let lines: [V6RewardLine]
    let level: Int?
    var badgeIDs: [String] = []
    var knowledge: String? = nil
    var companionExplanation: String? = nil
    var environmentEventID: UUID? = nil
    var taskIDs: [UUID]? = nil
    var points: Int { lines.reduce(0) { $0 + $1.points } }
    var experience: Int { lines.reduce(0) { $0 + $1.experience } }
}

enum V6GardenCommandError: LocalizedError {
    case outOfBounds, landUnavailable, alreadyDug, occupied, noInventory, insufficientPoints
    case objectMissing, wrongObject, cooldown, alreadyHarvested, notReady, seedLocked, observationRequired
    case revisitArchiveUnavailable, revisitNeedsRealPlant, requiresDigTool
    case confirmedEvidenceChanged

    var errorDescription: String? {
        switch self {
        case .outOfBounds: "这个位置不在花园里"
        case .landUnavailable: "这个位置不适合放置"
        case .alreadyDug: "这格已经开垦"
        case .occupied: "这里已经有东西了"
        case .noInventory: "背包里暂时没有这个物品"
        case .insufficientPoints: "积分还不够"
        case .objectMissing: "没有找到这件物品"
        case .wrongObject: "请先选择一株植物"
        case .cooldown: "先让它吸收一下，冷却结束后再来照料"
        case .alreadyHarvested: "今天已经收获过了，明天再来看看"
        case .notReady: "果实还没成熟"
        case .seedLocked: "真实发现这株植物后，才能兑换它的种子"
        case .observationRequired: "先说说你看到的变化，没有明显变化也可以如实记录"
        case .revisitArchiveUnavailable: "这株植物的档案暂不可用，请返回选择其他植物。"
        case .revisitNeedsRealPlant: "这是教学示例，请先拍照建立真实植物档案，再开始现场回访。"
        case .requiresDigTool: "需要耕地时，请使用开垦工具。"
        case .confirmedEvidenceChanged: "这次发现已经保存。请返回档案查看，或重新开始一次探索。"
        }
    }
}

@MainActor
final class V6ExperienceStore: ObservableObject {
    @Published private(set) var observationWeather: [String: V6ObservationWeather] = [:]
    @Published private(set) var mode: V6ExperienceMode
    @Published private(set) var formal: V6ExperienceSnapshot
    @Published private(set) var demo = V6ExperienceSnapshot.demo
    @Published private(set) var demoTwo = V6ExperienceSnapshot.demoTwo
    @Published private(set) var competition: V6ExperienceSnapshot
    @Published var activeCareAnimationIDs: Set<UUID> = []
    @Published private(set) var demoTwoRecoveryProgress = 0.0
    @Published private(set) var demoTwoBadgeWall: [V6BadgeWallPlacement] = []
    @Published private(set) var formalBadgeWall: [V6BadgeWallPlacement]
    private static let initialDemoBadgeWall: [V6BadgeWallPlacement] = [
        .init(badgeID: "album-01", x: 0.29, y: 0.30),
        .init(badgeID: "album-02", x: 0.77, y: 0.42),
        .init(badgeID: "album-08", x: 0.17, y: 0.77),
        .init(badgeID: "album-11", x: 0.52, y: 0.73),
        .init(badgeID: "album-06", x: 0.84, y: 0.77)
    ]
    @Published private(set) var demoBadgeWall = V6ExperienceStore.initialDemoBadgeWall
    @Published var feedback: String?
    @Published private(set) var pendingRewards: [V6RewardReceipt] = []
    @Published private(set) var environmentInspectionRequestID: UUID?
    let content: V6ContentCatalog
    private var saveLoadError: String?
    private var competitionLoadError: String?
    private let competitionSaveURL: URL
    private let wallClock: () -> Date
    @Published private(set) var signedInAccount: String?
    var isSignedInThisRun: Bool { signedInAccount != nil }
    private static let sessionKey = "plantquest.v6.prototype-session.account"
    @Published private var avatars: [V6ExperienceMode: V6AvatarSelection] = [:]

    var selectedAvatar: V6AvatarSelection { avatars[mode] ?? .preset(.sprout) }
    var companionCrown: V6CompanionCrown {
        V6CompanionCrown(rawValue: current.crownID ?? "sprout") ?? .sprout
    }

    var environmentLetters: [V6EnvironmentLetter] {
        (current.taskInstances ?? []).filter { $0.definition.template == .environmentAdjustment }.flatMap { task in
            var letters = [V6EnvironmentLetter(id: task.issueLetterID, isRecovery: false, taskID: task.id, definition: task.definition)]
            if task.recoveredAt != nil { letters.insert(.init(id: task.recoveryLetterID, isRecovery: true, taskID: task.id, definition: task.definition), at: 0) }
            return letters
        }
    }
    var activeEnvironmentDefinition: V6TaskDefinition? {
        current.taskInstances?.first { $0.id == current.environmentEvent?.id }?.definition
    }
    func selectEnvironmentTask(_ id: UUID?) {
        guard let task = current.taskInstances?.first(where: { $0.id == id }), let plantID = task.plantID else { return }
        editWithoutThrow { state in
            state.environmentEvent = .init(plantID: plantID, id: task.id, issueLetterID: task.issueLetterID, recoveryLetterID: task.recoveryLetterID)
            V6TaskProgress.mirrorEnvironment(in: &state)
        }
    }
    /// Called by layout/environment evaluation, not by reading a letter.
    func updateEnvironmentFacts(for plantID: UUID, facts: V6GardenEnvironmentFacts) throws {
        guard current.objects.contains(where: { $0.id == plantID && $0.kind.isPlant }) else { throw V6GardenCommandError.objectMissing }
        try edit(rewardTitle: "探索有收获", rewardSource: "有效调整植物环境") { state in
            var values = state.environmentFacts ?? [:]; values[plantID] = facts; state.environmentFacts = values
            if let object = state.objects.first(where: { $0.id == plantID }) { adjustEnvironment(for: object, in: &state) }
        }
    }
    func isEnvironmentSuitable(_ object: V6GardenObject, task: V6TaskDefinition? = nil) -> Bool {
        if isDemoTwo { return V6DemoTwoGardenPolicy.isSuitable(object.anchor) }
        guard let definition = task ?? activeEnvironmentDefinition else { return true }
        return environmentFacts(for: object, in: current).isSuitable(for: definition)
    }

    var hasUnreadEnvironmentLetters: Bool {
        environmentLetters.contains { !(current.readLetterIDs ?? []).contains($0.id) }
    }
    var collectedPlantKinds: Set<V6GardenObjectKind> {
        let kinds = Set(current.archives.compactMap { archive in
            archive.species.flatMap { content.plant($0) }.flatMap { V6GardenObjectKind(rawValue:$0.id) }
        })
        return kinds
    }

    func readEnvironmentLetter(_ id: UUID) throws {
        guard environmentLetters.contains(where: { $0.id == id }) else { return }
        try edit { state in
            var read = state.readLetterIDs ?? []
            read.insert(id)
            state.readLetterIDs = read
            if let index = state.taskInstances?.firstIndex(where: { $0.issueLetterID == id }) {
                V6TaskEngine.apply(.read, to: &state.taskInstances![index])
            }
        }
    }

    func inspectEnvironmentPlant() {
        guard current.environmentEvent != nil else { return }
        let saved = editWithoutThrow { state in
            if let index = state.taskInstances?.firstIndex(where: { $0.id == state.environmentEvent?.id }) {
                Self.activate(state.taskInstances![index].id, in: &state, now: gardenNow)
                V6TaskEngine.apply(.inspect, to: &state.taskInstances![index])
                V6TaskProgress.mirrorEnvironment(in: &state)
            }
        }
        if saved { environmentInspectionRequestID = UUID() }
    }

    func pauseEnvironmentInspection() {
        guard let task = current.taskInstances?.first(where: { $0.id == current.activeInteractiveTaskID && $0.definition.template == .environmentAdjustment }) else { return }
        editWithoutThrow { state in
            if let index = state.taskInstances?.firstIndex(where: { $0.id == task.id }) { state.taskInstances![index].pausedAt = gardenNow }
            state.activeInteractiveTaskID = nil
        }
    }

    func refreshDemoTwoRecovery(now: Date? = nil) {
        let now = now ?? gardenNow
        let tasks = current.taskInstances ?? []
        guard tasks.contains(where: { $0.rewardCollectedAt != nil && $0.recoveredAt == nil && $0.definition.template == .environmentAdjustment }) else { return }
        var next = current
        advanceRecoveries(in: &next, now: now)
        if next.taskInstances != current.taskInstances {
            do { try commit(next) } catch { feedback = "来信状态保存失败，请重试。" }
        }
        if let task = current.taskInstances?.first(where: { $0.id == current.environmentEvent?.id }),
           let started = task.recoveryStartedAt {
            demoTwoRecoveryProgress = min(1, max(0, now.timeIntervalSince(started) / (isDemo ? 15 : task.definition.recoverySeconds ?? 86_400)))
        } else { demoTwoRecoveryProgress = 0 }
    }

    private func advanceRecoveries(in next: inout V6ExperienceSnapshot, now: Date) {
        guard next.taskInstances != nil else { return }
        for index in next.taskInstances!.indices {
            let task = next.taskInstances![index]
            guard task.definition.template == .environmentAdjustment else { continue }
            guard let plant = next.objects.first(where: { $0.id == task.plantID }) else {
                V6TaskEngine.apply(.advanceRecovery(isSuitable: false, duration: nil), to: &next.taskInstances![index], now: now)
                continue
            }
            let suitable = isDemoTwo ? V6DemoTwoGardenPolicy.isSuitable(plant.anchor)
                : environmentFacts(for: plant, in: next).isSuitable(for: task.definition)
            V6TaskEngine.apply(.advanceRecovery(isSuitable: suitable, duration: isDemo ? 15 : nil), to: &next.taskInstances![index], now: now)
            let updated = next.taskInstances![index]
            if updated.recoveredAt != nil, task.recoveredAt == nil,
               let objectIndex = next.objects.firstIndex(where: { $0.id == plant.id }) {
                next.objects[objectIndex].sceneArtwork = plant.kind.definition?.garden?.environmentArtworks?["recovered"]?.asset
            }
        }
        V6TaskProgress.mirrorEnvironment(in: &next)
    }

    func chooseAvatar(_ avatar: V6AvatarSelection) {
        // Choosing an account avatar explicitly replaces any device-only photo.
        try? FileManager.default.removeItem(at: localAvatarURL)
        avatars[mode] = avatar
        if mode == .formal { onCloudAvatar?(avatar) }
    }

    private var localAvatarURL: URL {
        let folder = mode == .formal ? saveURL.deletingLastPathComponent()
            : competitionSaveURL.deletingLastPathComponent().appendingPathComponent(mode.rawValue,isDirectory:true)
        return folder.appendingPathComponent("local-avatar.jpg")
    }

    func chooseLocalAvatar(_ image: UIImage) throws {
        guard let data = image.jpegData(compressionQuality:0.9) else { throw CocoaError(.fileWriteUnknown) }
        let folder = localAvatarURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        try data.write(to:localAvatarURL,options:.atomic)
        #if os(iOS)
        try FileManager.default.setAttributes([.protectionKey:FileProtectionType.complete],ofItemAtPath:localAvatarURL.path)
        var url = localAvatarURL
        var resources = URLResourceValues();resources.isExcludedFromBackup = true
        try url.setResourceValues(resources)
        #endif
        avatars[mode] = .photo(image)
        // Deliberately bypass onCloudAvatar: this option never uploads bytes.
    }

    private func restoreLocalAvatar() {
        #if canImport(UIKit)
        if let data = try? Data(contentsOf:localAvatarURL), let image = UIImage(data:data) {
            avatars[mode] = .photo(image)
        }
        #endif
    }
    func cacheCloudAvatar(_ data: Data) {
        #if canImport(UIKit)
        guard !FileManager.default.fileExists(atPath:localAvatarURL.path) else { return }
        if let image = UIImage(data:data), cloudUserID != nil { avatars[.formal] = .photo(image) }
        #endif
    }

    func canWearCrown(_ crown: V6CompanionCrown) -> Bool {
        if isDemo || crown == .sprout { return true }
        let realArchives = current.archives.filter(\.isBoundToRealPlant)
        if !crown.speciesKeys.isEmpty {
            return realArchives.contains { archive in
                let key = (archive.species ?? "").lowercased().filter { $0.isLetter || $0.isNumber }
                return crown.speciesKeys.contains(key)
            }
        }
        switch crown {
        case .sprout: return true
        case .leaf: return !realArchives.isEmpty
        case .flower: return current.objects.contains { $0.kind.isPlant && $0.growth >= 80 }
        case .fruit: return current.objects.contains { $0.kind.isPlant && $0.growth >= 100 }
        case .ginkgo: return realArchives.contains { $0.species == "ginkgo" }
        case .compound: return realArchives.contains { $0.species == "camphor" }
        default: return false
        }
    }

    func wearCrown(_ crown: V6CompanionCrown) {
        guard canWearCrown(crown) else { return }
        editWithoutThrow { $0.crownID = crown.rawValue }
    }

    var letters: [V6GardenLetter] {
        (current.taskInstances ?? []).filter { $0.definition.template == .observation }.compactMap { task in
            guard let archive = current.archives.first(where: { $0.id == task.archiveID }),
                  let photo = isDemo ? archive.photos.first : archive.photos.first(where: { $0.id == task.sourceEvidenceID }) ?? archive.photos.first(where: { $0.origin == .camera }) ?? archive.photos.first(where: { $0.origin == .library }) else { return nil }
            return V6GardenLetter(id: task.issueLetterID, archiveID: archive.id, nickname: archive.nickname,
                                 location: archive.locationHint, photo: photo, isExample: !archive.isBoundToRealPlant,
                                 target: V6RevisitIntent(rawValue: task.definition.target ?? "") ?? .leafColor,
                                 definition: task.definition)
        }.sorted { a, b in
            if a.id == current.highlightedLetterID { return true }
            if b.id == current.highlightedLetterID { return false }
            let left = current.taskInstances?.first { $0.issueLetterID == a.id }?.issuedAt ?? a.photo.capturedAt
            let right = current.taskInstances?.first { $0.issueLetterID == b.id }?.issuedAt ?? b.photo.capturedAt
            return left > right
        }
    }

    var hasUnreadLetters: Bool {
        if isDemo { return hasUnreadEnvironmentLetters || letters.contains { !(current.readLetterIDs ?? []).contains($0.id) } }
        guard let id = current.highlightedLetterID,
              let task = current.taskInstances?.first(where: { $0.issueLetterID == id || $0.recoveryLetterID == id }),
              task.definition.template == .environmentAdjustment || (task.isOpen && current.archives.first(where: { $0.id == task.archiveID })?.pausesObservationInvitations != true) else { return false }
        return !(current.readLetterIDs ?? []).contains(id)
    }

    /// Arrival banners only include actionable, unread letters. Dismissing a
    /// banner never marks these letters read; the mailbox keeps its indicator.
    var unreadArrivalLetterIDs: Set<UUID> {
        guard hasUnreadLetters || hasUnreadEnvironmentLetters else { return [] }
        let read = current.readLetterIDs ?? []
        let observation = letters.filter { !read.contains($0.id) && (isDemo || canRespondToObservation($0.id)) }.map(\.id)
        return Set(observation + environmentLetters.filter { !read.contains($0.id) }.map(\.id))
    }

    func canRespondToObservation(_ id: UUID) -> Bool {
        guard let task = task(forLetter: id) else { return isDemo }
        return task.skippedAt == nil && task.expiredAt == nil && task.realRecordID == nil
            && (task.expiresAt ?? .distantFuture) > gardenNow
    }

    func observationTopics(for archiveID: UUID) -> [V6TaskDefinition] {
        guard let species = current.archives.first(where: { $0.id == archiveID })?.species else { return [] }
        return content.tasks.filter { $0.template == .observation && $0.speciesIDs.contains(species) }
    }

    var ownedTwinArchives: [V6PlantArchive] {
        current.archives.filter { archive in
            archive.species.flatMap(content.plant)?.capabilities.twin == true &&
                (archive.isBoundToRealPlant || isDemo)
        }
    }

    var ownedTwinGardenKinds: [V6GardenObjectKind] {
        guard !mode.persistsProgress else { return [] }
        let archived = Set(ownedTwinArchives.compactMap(\.species))
        return Array(Set(current.objects.filter {
            $0.kind.isPlant && $0.kind.canViewTwin && !archived.contains($0.kind.rawValue)
        }.map(\.kind))).sorted { $0.rawValue < $1.rawValue }
    }

    private func seasonalTwinStages(species:String,city:String?) -> [V6ObservationRhythm.SeasonalStage] {
        content.tasks.filter { $0.template == .observation && $0.speciesIDs.contains(species) }
            .flatMap { V6ObservationRhythm.seasonalStages(for:$0,city:city,now:gardenNow) }
            .sorted { $0.startsAt < $1.startsAt }
    }

    func twinStageAccess(archiveID:UUID) -> V6TwinStageAccess {
        guard let archive = ownedTwinArchives.first(where:{ $0.id == archiveID }),
              let species = archive.species, let plantDefinition = content.plant(species), let stages = plantDefinition.twinStages else { return .unavailable }
        if !archive.isBoundToRealPlant, let kind = V6GardenObjectKind(rawValue:species),
           current.objects.contains(where:{ $0.kind == kind }) { return twinStageAccess(gardenKind:kind) }
        let initial = archive.initialStateHistory?.last { $0.confirmedByUser }
        let initialPhotoIDs = Set(initial?.photoIDs ?? [])
        let confirmed = archive.photos.filter { photo in
            (photo.origin == .camera || photo.confirmedState?.confirmedByUser == true) && photo.capturedAt <= gardenNow && !initialPhotoIDs.contains(photo.id) &&
                (photo.confirmedState?.confirmedByUser == true || photo.fieldStageIDs(plant: plantDefinition).contains(where: { id in stages.contains { $0.id == id } }))
        }.sorted { max($0.capturedAt, $0.confirmedState?.confirmedAt ?? .distantPast) < max($1.capturedAt, $1.confirmedState?.confirmedAt ?? .distantPast) }
        var ids = Set(confirmed.flatMap { $0.fieldStageIDs(plant: plantDefinition) })
        ids.formUnion(initial?.stageIDs(for: plantDefinition) ?? [])
        let latestRecordDate = max(initial?.confirmedAt ?? .distantPast, archive.photos.map { max($0.capturedAt, $0.confirmedState?.confirmedAt ?? .distantPast) }.max() ?? .distantPast)
        let virtual = (current.taskInstances ?? []).filter {
            $0.archiveID == archiveID && $0.virtualFinding != nil && $0.completedAt != nil &&
                current.modelObservationContexts?[$0.issueLetterID]?.stageID != nil
        }.max { ($0.completedAt ?? .distantPast) < ($1.completedAt ?? .distantPast) }
        // A delivered letter advances the seasonal state until a newer field
        // observation corrects it. An expired window alone never rolls it back.
        let delivered = (current.taskInstances ?? []).filter { task in
            task.archiveID == archiveID && task.realRecordID == nil && task.issuedAt > latestRecordDate &&
                (task.highlightedAt != nil || task.readAt != nil) &&
                (task.notBefore ?? .distantPast) <= gardenNow &&
                stages.contains { $0.id == task.suggestedStageID && $0.referenceOnly != true }
        }.sorted { $0.issuedAt < $1.issuedAt }
        ids.formUnion(delivered.compactMap(\.suggestedStageID))
        if let virtual, let id = current.modelObservationContexts?[virtual.issueLetterID]?.stageID,
           (virtual.completedAt ?? .distantPast) > latestRecordDate,
           (virtual.completedAt ?? .distantPast) >= (delivered.last?.issuedAt ?? .distantPast) {
            ids.insert(id)
            return .init(stageIDs: ids, currentStageID: id, basis: "最近一次数字观察")
        }
        if let id = delivered.last?.suggestedStageID {
            return .init(stageIDs: ids, currentStageID: id, basis: "植物来信 · 季节变化")
        }
        if let latest = confirmed.last {
            return .init(stageIDs: ids, currentStageID: latest.fieldStageIDs(plant: plantDefinition).first,
                         basis: latest.confirmedState == nil ? "上次现场状态 · 不代表今天" : "用户已确认的回访状态")
        }
        if let initial {
            let preferred = initial.previewStageID(for: plantDefinition, focusing: .reproductive).flatMap {
                initial.stageIDs(for: plantDefinition).contains($0) ? $0 : nil
            }
            return .init(stageIDs: ids, currentStageID: preferred, basis: "用户已确认的初始状态")
        }
        return .init(stageIDs: ids, currentStageID: nil, basis: "等待现场记录，后续阶段随当地节律开放")
    }

    func twinStageAccess(gardenKind kind:V6GardenObjectKind) -> V6TwinStageAccess {
        guard let plant = current.objects.filter({ $0.kind == kind }).max(by:{ $0.growth < $1.growth }),
              kind.canViewTwin, let stages = content.plant(kind.rawValue)?.twinStages, let first = stages.first else { return .unavailable }
        // A newly planted seedling cannot acquire flowering/fruit just because
        // another plant of its species is in a seasonal window.
        guard plant.growth >= 80 else {
            return .init(stageIDs:[first.id],currentStageID:first.id,basis:"花园生长进度 · \(first.label)")
        }
        let seasonal = seasonalTwinStages(species:kind.rawValue,city:current.city).last
        let id = seasonal?.stageID ?? stages.first(where:{ $0.id == "green" })?.id ?? first.id
        return .init(stageIDs:[first.id,id],currentStageID:id,
                     basis:seasonal == nil ? "花园当前生长阶段" : "\(current.city) · 当地季节线索")
    }

    func task(forLetter id: UUID) -> V6TaskInstance? { current.taskInstances?.first { $0.issueLetterID == id } }

    func requestObservation(archiveID: UUID, definitionID: String) throws -> UUID {
        guard let archive = current.archives.first(where: { $0.id == archiveID }),
              archive.isBoundToRealPlant || isDemo,
              let definition = observationTopics(for: archiveID).first(where: { $0.id == definitionID }) else {
            throw V6GardenCommandError.wrongObject
        }
        if let task = current.taskInstances?.last(where: { $0.archiveID == archiveID && $0.definition.id == definitionID && $0.isOpen }) {
            return task.issueLetterID
        }
        if let task = current.taskInstances?.first(where: { $0.archiveID == archiveID && $0.definition.id == definitionID && ($0.cycleID == "manual" || $0.cycleID == nil) && $0.skippedAt == nil && $0.expiredAt == nil }) {
            return task.issueLetterID
        }
        var task = V6TaskInstance(definition: definition, archiveID: archiveID, issuedAt: gardenNow)
        task.cycleID = "manual"; task.triggerBasis = "你主动选择的观察主题"
        // A skipped manual topic remains skipped; reopening displays its history.
        if let previous = current.taskInstances?.first(where: { $0.archiveID == archiveID && $0.definition.id == definitionID && $0.cycleID == "manual" }) { return previous.issueLetterID }
        try edit(presentsReward: false) { state in
            var tasks = state.taskInstances ?? []; tasks.append(task); state.taskInstances = tasks
        }
        return task.issueLetterID
    }

    private static func activate(_ id: UUID, in state: inout V6ExperienceSnapshot, now: Date) {
        if let old = state.activeInteractiveTaskID, old != id,
           let index = state.taskInstances?.firstIndex(where: { $0.id == old }) { state.taskInstances![index].pausedAt = now }
        if let index = state.taskInstances?.firstIndex(where: { $0.id == id }) { state.taskInstances![index].pausedAt = nil }
        state.activeInteractiveTaskID = id
    }

    func beginObservation(letterID: UUID) throws {
        guard let task = task(forLetter: letterID), canRespondToObservation(letterID) else {
            throw V6GardenCommandError.notReady
        }
        try edit(presentsReward: false) { state in Self.activate(task.id, in: &state, now: gardenNow) }
    }

    func pauseObservation(letterID: UUID) throws {
        guard let task = task(forLetter: letterID), current.activeInteractiveTaskID == task.id else { return }
        try edit(presentsReward: false) { state in
            if let index = state.taskInstances?.firstIndex(where: { $0.id == task.id }) { state.taskInstances![index].pausedAt = gardenNow }
            state.activeInteractiveTaskID = nil
        }
    }

    func skipObservation(letterID: UUID) throws {
        guard let task = task(forLetter: letterID), task.isOpen else { return }
        try edit(presentsReward: false) { state in
            if let index = state.taskInstances?.firstIndex(where: { $0.id == task.id }) { state.taskInstances![index].skippedAt = gardenNow }
            if state.activeInteractiveTaskID == task.id { state.activeInteractiveTaskID = nil }
        }
    }

    func updateObservationSettings(archiveID: UUID, city: String?, paused: Bool) throws {
        guard city == nil || V6ObservationRhythm.normalizedCity(city) != nil else { throw V6GardenCommandError.wrongObject }
        try edit(presentsReward: false) { state in
            guard let index = state.archives.firstIndex(where: { $0.id == archiveID }) else { throw V6GardenCommandError.objectMissing }
            state.archives[index].observationCity = V6ObservationRhythm.normalizedCity(city)
            state.archives[index].observationLocationInitialized = true
            state.archives[index].observationCityInferred = false
            state.archives[index].pausesObservationInvitations = paused
        }
    }

    func refreshObservationInvitations() throws {
        var next = current
        V6TaskProgress.reconcile(&next, mode: mode, catalog: content, now: gardenNow, weather: observationWeather)
        if next.taskInstances != current.taskInstances || next.twinStateEstimates != current.twinStateEstimates
            || next.continuousTwinStates != current.continuousTwinStates
            || next.lastProactiveDay != current.lastProactiveDay || next.highlightedLetterID != current.highlightedLetterID
            || next.activeInteractiveTaskID != current.activeInteractiveTaskID { try commit(next) }
    }

    var observationReminders: [V6ObservationReminder] {
        guard !isDemo else { return [] }
        let now = gardenNow
        let calendar = V6ObservationRhythm.calendar
        let horizon = calendar.date(byAdding: .day, value: 7, to: now)!
        var candidates: [V6ObservationReminder] = []
        for archive in current.archives where archive.isBoundToRealPlant && archive.pausesObservationInvitations != true {
            guard let timeline = current.continuousTwinStates?[archive.id] else { continue }
            for window in timeline.windows where window.startsAt < horizon {
                let existing = current.taskInstances?.first { $0.archiveID == archive.id && $0.definition.id == window.taskID && $0.cycleID == window.cycleID }
                guard existing == nil || (existing!.isOpen && existing!.readAt == nil && existing!.highlightedAt == nil),
                      let definition = content.task(window.taskID) else { continue }
                let source = (existing?.sourceEvidenceID ?? window.sourceEvidenceID).flatMap { id in archive.photos.first { $0.id == id } }
                let quiet = calendar.date(byAdding: .day, value: definition.schedule?.quietDays ?? 7,
                                          to: calendar.startOfDay(for: source?.capturedAt ?? archive.photos.map(\.capturedAt).max() ?? now)) ?? now
                var day = calendar.startOfDay(for: max(window.startsAt, now, quiet))
                while day < min(window.expiresAt, horizon) {
                    let date = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: day)!
                    let weather = timeline.city.flatMap { observationWeather[$0] }
                    let code = weather?.isFresh(at: now) == true ? weather?.day(at: day)?.weatherCode : nil
                    if date > now, date < window.expiresAt, ![95, 96, 99].contains(code ?? -1) {
                        candidates.append(.init(id: "\(archive.id):\(window.id)", date: date,
                            title: "\(archive.nickname)的观察邀请", body: definition.observationGuide.question + " 打开探植记，对照上次的记录看看吧。"))
                        break
                    }
                    day = calendar.date(byAdding: .day, value: 1, to: day)!
                }
            }
        }
        var days: Set<String> = []
        return candidates.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }.filter {
            let key = V6ObservationRhythm.dayKey($0.date)
            return key != current.lastProactiveDay && days.insert(key).inserted
        }
    }

    var observationRefreshID: String {
        let cities = Set(current.archives.filter(\.isBoundToRealPlant).compactMap { V6ObservationRhythm.normalizedCity($0.observationCity) }).sorted()
        return saveURL.path + ":" + String(describing: mode) + ":" + cities.joined(separator: ",")
    }

    func refreshObservationWeather(service: V6ObservationWeatherService = .shared) async throws {
        guard !isDemo else { return }
        let context = observationRefreshID
        let cities = Set(current.archives.filter(\.isBoundToRealPlant).compactMap { V6ObservationRhythm.normalizedCity($0.observationCity) }).sorted()
        for city in cities {
            try Task.checkCancellation()
            let value = await service.weather(city: city, now: wallClock())
            try Task.checkCancellation()
            guard context == observationRefreshID else { return }
            if let value, observationWeather[city] != value { observationWeather[city] = value }
        }
        try await refreshPlantStateBaselines()
        try refreshObservationInvitations()
    }

    private var stateBaselineRetries: [UUID: Date] = [:]

    func refreshPlantStateBaselines(analyzer: (any V6PlantStateRecognizing)? = nil,
                                    modelVersion: String? = nil,
                                    mappingContract: V6PlantStateContract? = V6PlantStateMapping.bundledContract()) async throws {
        guard !isDemo else { return }
        let version: String?
        if let modelVersion { version = modelVersion }
        else { version = await V6PlantStateRecognizer.shared.availableVersion() }
        guard version != nil, !isDemo else { return }
        stateBaselineRetries = stateBaselineRetries.filter { $0.value > wallClock() }
        let context = observationRefreshID
        var processed = 0
        for archive in current.archives where archive.isBoundToRealPlant {
            guard let speciesID = archive.recognition?.species.speciesId ?? archive.species.flatMap(content.plant).flatMap({ $0.modelIDs.count == 1 ? $0.modelIDs.first : nil }),
                  let photo = archive.photos.last(where: {
                      $0.origin == .camera && $0.stateAnalysis == nil && $0.observedStageID == nil && $0.capturedAt <= gardenNow &&
                      (stateBaselineRetries[$0.id] ?? .distantPast) <= wallClock()
                  }) else { continue }
            let annotated = try await analyzePlantStates([photo], speciesID: speciesID, analyzer: analyzer, mappingContract: mappingContract)
            try Task.checkCancellation()
            guard context == observationRefreshID else { return }
            stateBaselineRetries[photo.id] = wallClock().addingTimeInterval(30 * 60)
            if let updated = annotated.first, updated.stateAnalysis != nil {
                try edit(presentsReward: false) { state in
                    guard let archiveIndex = state.archives.firstIndex(where: { $0.id == archive.id }),
                          let index = state.archives[archiveIndex].photos.firstIndex(where: { $0.id == photo.id }),
                          state.archives[archiveIndex].photos[index].stateAnalysis == nil,
                          state.archives[archiveIndex].photos[index].observedStageID == nil else { return }
                    state.archives[archiveIndex].photos[index].stateAnalysis = updated.stateAnalysis
                    state.archives[archiveIndex].photos[index].machineStageIDs = updated.machineStageIDs
                }
            }
            processed += 1
            if processed >= 2 { return }
        }
    }

    var demoAutumnReady: Bool {
        isDemo && current.didCompleteGinkgoExample
            && current.objects.contains { $0.kind == .ginkgo && $0.growth >= 100 }
    }

    var demoAutumnLetterRead: Bool {
        demoAutumnReady && letters.contains { (current.readLetterIDs ?? []).contains($0.id) }
    }

    func readLetter(_ letterID: UUID) throws {
        guard letters.contains(where: { $0.id == letterID }) else { return }
        try edit { state in
            var readIDs = state.readLetterIDs ?? []
            readIDs.insert(letterID)
            state.readLetterIDs = readIDs
            if let index = state.taskInstances?.firstIndex(where: { $0.issueLetterID == letterID }) {
                V6TaskEngine.apply(.read, to: &state.taskInstances![index])
            }
        }
    }

    @discardableResult
    func collectReward(now: Date? = nil) -> Bool {
        let now = now ?? gardenNow
        guard let receipt = pendingRewards.first else { return false }
        do {
            try edit(presentsReward: false) { state in
                state.pendingRewardReceipts?.removeAll { $0.id == receipt.id }
                for index in (state.taskInstances ?? []).indices where (receipt.taskIDs ?? [receipt.environmentEventID].compactMap { $0 }).contains(state.taskInstances![index].id) {
                    V6TaskEngine.apply(.collectReward, to: &state.taskInstances![index], now: now)
                }
                V6TaskProgress.mirrorEnvironment(in: &state)
            }
            refreshDemoTwoRecovery(now: now)
            return true
        } catch { feedback = "奖励确认保存失败，请重试。"; return false }
    }

    func saveObservationDraft(_ draft: V6ObservationDraft?, archiveID: UUID, letterID: UUID?, digital: Bool) throws {
        guard current.archives.contains(where: { $0.id == archiveID }),
              letterID == nil || letters.contains(where: { $0.id == letterID && $0.archiveID == archiveID }) else {
            throw V6GardenCommandError.wrongObject
        }
        let key = V6ObservationDraft.key(archiveID: archiveID, letterID: letterID, digital: digital)
        try edit(presentsReward: false) { state in
            var drafts = state.observationDrafts ?? [:]
            drafts[key] = draft
            state.observationDrafts = drafts
        }
    }

    func observationDraft(archiveID: UUID, letterID: UUID?, digital: Bool) -> V6ObservationDraft? {
        current.observationDrafts?[V6ObservationDraft.key(archiveID: archiveID, letterID: letterID, digital: digital)]
    }

    /// A letter can authorize recording a target without exposing its artwork
    /// as an acquired state before that observation has actually been saved.
    func canRecordVirtualStage(_ stageID: String, archiveID: UUID, letterID: UUID) -> Bool {
        guard let task = task(forLetter: letterID), task.archiveID == archiveID,
              task.readAt != nil, (task.notBefore ?? .distantPast) <= gardenNow,
              canRespondToObservation(letterID),
              task.definition.observationGuide.modelStageIDs.contains(stageID) else { return false }
        return twinStageAccess(archiveID: archiveID).stageIDs.contains(stageID) || task.suggestedStageID == stageID
    }

    func saveTwinObservation(archiveID: UUID, finding: String = "叶色发生了变化", letterID: UUID? = nil,
                             organ: String? = nil, stageID: String? = nil) throws {
        guard let letter = letters.first(where: { $0.archiveID == archiveID && (letterID == nil || $0.id == letterID) }),
              (current.readLetterIDs ?? []).contains(letter.id),
              !isLetterResolved(letter.id), canRespondToObservation(letter.id),
              !(current.experienceEvents ?? []).contains("letter-observation:\(letter.id)") else { return }
        let observation = finding.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !observation.isEmpty else { throw V6GardenCommandError.observationRequired }
        let guide = letter.definition?.observationGuide ?? .legacy(target: letter.target.rawValue)
        if let organ, !guide.organs.contains(organ) { throw V6GardenCommandError.wrongObject }
        if let stageID, !guide.modelStageIDs.contains(stageID) { throw V6GardenCommandError.wrongObject }
        if let stageID, !canRecordVirtualStage(stageID, archiveID: archiveID, letterID: letter.id) {
            throw V6GardenCommandError.notReady
        }
        try edit(rewardTitle: "数字观察完成", rewardSource: "保存分身发现") { state in
            var observations = state.modelObservations ?? [:]
            observations[letter.id] = String(observation.prefix(240))
            state.modelObservations = observations
            var contexts = state.modelObservationContexts ?? [:]
            contexts[letter.id] = .init(note: String(observation.prefix(240)), organ: organ ?? guide.organs[0], stageID: stageID)
            state.modelObservationContexts = contexts
            state.observationDrafts?.removeValue(forKey: V6ObservationDraft.key(archiveID: archiveID, letterID: letter.id, digital: true))
            if let index = state.taskInstances?.firstIndex(where: { $0.issueLetterID == letter.id }),
               let claim = V6TaskEngine.apply(.saveVirtualFinding(observation), to: &state.taskInstances![index], now: gardenNow) {
                Self.award(claim.reward.points, experience: claim.reward.experience, event: "letter-observation:\(letter.id)", in: &state)
            }
        }
    }

    var photoFiles: V6PhotoFiles {
        if isCompetition { return V6PhotoFiles(photos: competitionPhotosURL(for: competition)) }
        if mode.isDemo {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("PlantQuestV6Demo-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
            return V6PhotoFiles(photos: root.appendingPathComponent(mode == .demoTwo ? "DemoTwo/Photos" : "Photos", isDirectory: true))
        }
        return V6PhotoFiles(photos: photoDirectory)
    }

    func photoURL(_ photo: V6ObservationPhoto) -> URL? { photoFiles.resolve(photo.imagePath) }

    /// Disk files and the JSON snapshot commit as one recoverable operation.
    /// Existing archived/pending files are reused; newly copied files roll back on failure.
    func withStoredPhotos<Result>(_ photos: [V6ObservationPhoto],
                                  save: ([V6ObservationPhoto]) throws -> Result) async throws -> (Result, [V6ObservationPhoto]) {
        let promotion = try await V6PhotoStorage.prepare(photos.filter { $0.origin != .example }.map(\.imagePath), files: photoFiles)
        do {
            try Task.checkCancellation()
            var paths = promotion.references.makeIterator()
            let stored = photos.map { photo in
                var result = photo
                if photo.origin != .example { result.imagePath = paths.next()! }
                return result
            }
            let result = try save(stored)
            return (result, stored)
        } catch {
            promotion.rollback()
            throw error
        }
    }

    /// Real observations belong to a confirmed specimen, never a virtual seed
    /// or an unbound teaching example. Demo fixtures remain available in demos.
    var revisitableArchives: [V6PlantArchive] {
        current.archives.filter { $0.isBoundToRealPlant || isDemo }
    }
    func canRevisitArchive(_ id: UUID) -> Bool {
        revisitableArchives.contains { $0.id == id }
    }

    func saveRevisit(_ photo: V6ObservationPhoto, archiveID: UUID, note: String, change: String,
                     intent: V6RevisitIntent? = nil, letterID: UUID? = nil,
                     markedPoint: V6ObservationPoint? = nil, organ: String? = nil, observedStageID: String? = nil,
                     confirmedState: V6InitialPlantState? = nil) throws {
        guard let target = current.archives.first(where: { $0.id == archiveID }) else {
            throw V6GardenCommandError.revisitArchiveUnavailable
        }
        guard target.isBoundToRealPlant || isDemo else { throw V6GardenCommandError.revisitNeedsRealPlant }
        if let confirmedState {
            guard intent == .free, let plant = target.species.flatMap(content.plant),
                  confirmedState.isValid(for: plant), confirmedState.photoIDs == [photo.id],
                  (target.recognition.map({ $0.species.speciesId == confirmedState.speciesID }) ?? ([plant.id] + plant.modelIDs).contains(confirmedState.speciesID)),
                  let confirmedAt = confirmedState.confirmedAt, confirmedAt >= photo.capturedAt, confirmedAt <= gardenNow,
                  confirmedState.previousPhotoID.map({ id in target.photos.contains { $0.id == id } && id != photo.id }) ?? true,
                  confirmedState.preferredStageID.map({ confirmedState.stageIDs(for: plant).contains($0) }) ?? true else {
                throw V6GardenCommandError.confirmedEvidenceChanged
            }
        }
        if intent != nil && note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw V6GardenCommandError.observationRequired
        }
        if intent == .free && letterID != nil { throw V6GardenCommandError.wrongObject }
        let respondingLetter = letterID.flatMap { id in letters.first { $0.id == id && $0.archiveID == archiveID } }
        if let intent, intent != .free {
            guard let respondingLetter, respondingLetter.target == intent,
                  current.resolvedLetterRecords?[respondingLetter.id] == nil || current.resolvedLetterRecords?[respondingLetter.id] == photo.id else {
                throw V6GardenCommandError.wrongObject
            }
            guard canRespondToObservation(respondingLetter.id) || current.resolvedLetterRecords?[respondingLetter.id] == photo.id else { throw V6GardenCommandError.wrongObject }
            let guide = respondingLetter.definition?.observationGuide ?? .legacy(target: intent.rawValue)
            if let organ, !guide.organs.contains(organ) {
                throw V6GardenCommandError.wrongObject
            }
        }
        if let observedStageID {
            guard let species = current.archives.first(where: { $0.id == archiveID })?.species.flatMap(content.plant),
                  let stage = species.twinStages?.first(where: { $0.id == observedStageID }), stage.referenceOnly != true,
                  respondingLetter == nil || respondingLetter!.definition?.observationGuide.modelStageIDs.contains(observedStageID) == true,
                  respondingLetter?.definition?.observationGuide.outcomeKinds?[change] != "uncertain",
                  respondingLetter?.definition?.observationGuide.outcomeKinds?[change] != "notSeen" else { throw V6GardenCommandError.wrongObject }
        }
        try edit(rewardTitle: "探索有收获", rewardSource: "完成真实复访") { state in
            guard let index = state.archives.firstIndex(where: { $0.id == archiveID }),
                  state.archives[index].isBoundToRealPlant || mode.isDemo,
                  photo.origin != .example || mode.isDemo else {
                throw V6GardenCommandError.wrongObject
            }
            guard !state.archives.flatMap(\.photos).contains(where: { $0.id == photo.id || (photo.origin != .example && $0.imagePath == photo.imagePath) }) else { return }
            var record = photo
            record.isRevisit = photo.origin == .camera || (mode.isDemo && photo.origin == .example)
            record.observationNote = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(240))
            record.observedChange = change
            record.markedPoint = markedPoint
            record.observationOrgan = organ ?? markedPoint?.label
            record.observedStageID = photo.origin == .camera ? observedStageID : nil
            record.confirmedState = confirmedState
            let modelSpecies = target.recognition?.species.speciesId ?? target.species.flatMap(content.plant).flatMap { $0.modelIDs.count == 1 ? $0.modelIDs.first : nil }
            if photo.origin != .camera || record.stateAnalysis?.photoID != photo.id || record.stateAnalysis?.speciesID != modelSpecies {
                record.stateAnalysis = nil; record.machineStageIDs = nil
            }
            if ["uncertain", "notSeen"].contains(respondingLetter?.definition?.observationGuide.outcomeKinds?[change] ?? "") {
                record.machineStageIDs = nil
            }
            record.stateComparison = nil
            let outcome = respondingLetter?.definition?.observationGuide.outcomeKinds?[change]
            if confirmedState == nil, observedStageID == nil, outcome != "uncertain", outcome != "notSeen", let analysis = record.stateAnalysis,
               let previous = state.archives[index].photos.last(where: {
                   $0.origin == .camera && $0.capturedAt < record.capturedAt &&
                   $0.stateAnalysis?.speciesID == analysis.speciesID && $0.stateAnalysis?.modelVersion == analysis.modelVersion
               })?.stateAnalysis {
                record.stateComparison = V6PlantStateComparison.compare(previous: previous, current: analysis)
            }
            record.respondingToLetterID = respondingLetter?.id
            if record.isRevisit == true {
                record.learningNote = respondingLetter?.definition?.realRevisitKnowledge
            }
            state.archives[index].photos.append(record)
            state.observationDrafts?.removeValue(forKey: V6ObservationDraft.key(archiveID: archiveID, letterID: letterID, digital: false))
            if record.isRevisit == true {
                if let respondingLetter {
                    var resolved = state.resolvedLetterRecords ?? [:]
                    resolved[respondingLetter.id] = record.id
                    state.resolvedLetterRecords = resolved
                }
                let reward: V6TaskReward
                if let letter = respondingLetter, let taskIndex = state.taskInstances?.firstIndex(where: { $0.issueLetterID == letter.id }) {
                    reward = V6TaskEngine.apply(.saveRealRecord(record.id), to: &state.taskInstances![taskIndex], now: gardenNow)?.reward ?? .init(points: 0, experience: 0)
                } else { reward = .init(points: 40, experience: 20) }
                Self.award(reward.points, experience: reward.experience, event: "revisit:\(record.id)", in: &state)
                if let letter = respondingLetter {
                    var events = state.experienceEvents ?? []
                    events.insert("letter-observation:\(letter.id)")
                    state.experienceEvents = events
                }
            }
            if mode.persistsProgress && record.isRevisit == true { Self.unlockBadge("album-05", in: &state) }
        }
        feedback = photo.origin == .camera || (mode.isDemo && photo.origin == .example)
            ? "这次回访已记入时间线"
            : "补充照片已记入观察册"
    }

    // Cloud mutations and the visible local snapshot commit in one JSON write.
    // Edits are visible immediately; the durable outbox is rebased after acknowledgement.
    var cloudIsOnline: (() -> Bool)?
    var onCloudWrite: (() -> Void)?
    var onCloudAvatar: ((V6AvatarSelection) -> Void)?
    var onCloudProfileChange: ((String, String) -> Void)?
    private var cloudUserID: UUID?
    private var legacySaveURL: URL?
    private var cloudProfile: V6CloudProfile?
    var hasCloudCache: Bool { FileManager.default.fileExists(atPath: saveURL.path) }
    var canImportLegacyCloudData: Bool {
        guard cloudUserID != nil, (formal.cloudRevision ?? 0) == 0,
              let legacySaveURL, let data = try? Data(contentsOf:legacySaveURL),
              let old = try? JSONDecoder().decode(V6ExperienceSnapshot.self,from:data) else { return false }
        let assigned = legacySaveURL.deletingLastPathComponent().appendingPathComponent("legacy-cloud-owner")
        return !FileManager.default.fileExists(atPath:assigned.path) && (!old.archives.isEmpty || !old.objects.isEmpty || old.points > 0 || !old.inventory.isEmpty)
    }
    var shouldOfferLegacyCloudImport: Bool { canImportLegacyCloudData && formal.cloudLegacyImportWasOffered != true }
    func markLegacyCloudImportOffered() throws {
        var next = formal;next.cloudLegacyImportWasOffered = true;try commit(next)
    }
    func attachCloudAccount(_ user: V6CloudProfile) throws {
        guard let root = legacySaveURL?.deletingLastPathComponent() else { throw V6CloudError.message("无法定位本地存档") }
        let folder = root.appendingPathComponent("Accounts",isDirectory:true).appendingPathComponent(user.id.uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        var privateFolder = folder
        var resources = URLResourceValues(); resources.isExcludedFromBackup = true
        try privateFolder.setResourceValues(resources)
        #if os(iOS)
        try FileManager.default.setAttributes([.protectionKey:FileProtectionType.complete],ofItemAtPath:folder.path)
        #endif
        let file = folder.appendingPathComponent("formal.json")
        var cached: V6ExperienceSnapshot
        if FileManager.default.fileExists(atPath:file.path) { cached = try JSONDecoder().decode(V6ExperienceSnapshot.self,from:Data(contentsOf:file)) }
        else { cached = .formal }
        if V6GardenLayout.migrate(&cached) {
            let backup = file.appendingPathExtension("pre-grid-v3-backup")
            if !FileManager.default.fileExists(atPath: backup.path) { try FileManager.default.copyItem(at: file, to: backup) }
            try JSONEncoder().encode(cached).write(to: file, options: .atomic)
        }
        cloudUserID = user.id; saveURL = file; photoDirectory = folder.appendingPathComponent("Photos",isDirectory:true)
        formal = cached; avatars[.formal] = nil; formalBadgeWall = []
        pendingRewards = []; saveLoadError = nil; signedInAccount = user.email
        defaults.removeObject(forKey:Self.sessionKey)
        if let data = defaults.data(forKey: "plantquest.v6.badge-wall.\(user.id.uuidString)") {
            formalBadgeWall = (try? JSONDecoder().decode([V6BadgeWallPlacement].self,from:data)) ?? []
        }
        applyCloudProfile(user)
    }
    func applyCloudProfile(_ user: V6CloudProfile) {
        guard cloudUserID == user.id else { return }
        cloudProfile = user
        formal.displayName = formal.cloudPendingProfile?.displayName ?? user.displayName
        formal.city = formal.cloudPendingProfile?.city ?? user.city
        let preset = formal.cloudPendingProfile?.preset ?? user.presetAvatar
        if user.avatarId == nil || formal.cloudPendingProfile?.preset != nil {
            if preset == "companion" { avatars[.formal] = .companion }
            else if let number = Int(preset), let avatar = V6PresetAvatar(rawValue:number) { avatars[.formal] = .preset(avatar) }
        }
        if mode == .formal { restoreLocalAvatar() }
    }
    func detachCloudAccount() {
        onCloudWrite = nil; onCloudAvatar = nil; onCloudProfileChange = nil; cloudIsOnline = nil; cloudUserID = nil; cloudProfile = nil
        formal = .formal; avatars[.formal] = nil; formalBadgeWall = []; pendingRewards = []
        signedInAccount = nil
    }
    func eraseCloudAccountCache() throws {
        guard let userID = cloudUserID else { return }
        try FileManager.default.removeItem(at:saveURL.deletingLastPathComponent())
        defaults.removeObject(forKey:"plantquest.v6.badge-wall.\(userID.uuidString)")
    }

    func beginCloudDataReset() throws -> UUID {
        guard cloudUserID != nil, mode == .formal else { throw V6CloudError.expired }
        if let id = formal.cloudPendingDataResetID { return id }
        var next = formal;let id = UUID();next.cloudPendingDataResetID = id
        try commit(next);return id
    }
    func cancelCloudDataReset() throws {
        var next = formal;next.cloudPendingDataResetID = nil;try commit(next)
    }

    func finishCloudDataReset(_ garden:V6CloudGarden) throws {
        guard let owner = cloudUserID, mode == .formal else { throw V6CloudError.expired }
        var next = garden.snapshot
        next.displayName = formal.displayName;next.city = formal.city
        next.cloudPendingProfile = formal.cloudPendingProfile
        next.cloudPendingDataResetID = formal.cloudPendingDataResetID
        next.cloudRevision = garden.revision;next.cloudPendingWrites = []
        next.cloudLegacyImportWasOffered = true
        // Commit the empty snapshot before deleting files: an interrupted cleanup
        // must never leave an old mutation queue available for automatic upload.
        try commit(next)
        formalBadgeWall = [];environmentInspectionRequestID = nil
        defaults.removeObject(forKey:"plantquest.v6.badge-wall.\(owner.uuidString)")
        let folder = saveURL.deletingLastPathComponent()
        for url in try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
            where url.lastPathComponent != saveURL.lastPathComponent && url.lastPathComponent != "local-avatar.jpg" {
            try FileManager.default.removeItem(at:url)
        }
        if let original = legacySaveURL {
            let root = original.deletingLastPathComponent()
            let assigned = root.appendingPathComponent("legacy-cloud-owner")
            if (try? String(contentsOf:assigned,encoding:.utf8)) == owner.uuidString {
                for url in [original,original.appendingPathExtension("pre-cloud-backup"),original.appendingPathExtension("pre-content-backup"),
                            root.appendingPathComponent("Photos"),V6PhotoFiles(photos:root.appendingPathComponent("Photos")).drafts] {
                    if FileManager.default.fileExists(atPath:url.path) { try FileManager.default.removeItem(at:url) }
                }
            }
        }
        var completed = formal;completed.cloudPendingDataResetID = nil;try commit(completed)
    }
    func queueCloudProfile(name: String, city: String, preset: String?) throws {
        guard cloudUserID != nil else { throw V6CloudError.expired }
        var next = formal
        next.cloudPendingProfile = .init(displayName:name,city:city,preset:preset ?? formal.cloudPendingProfile?.preset)
        next.displayName = name;next.city = city
        try commit(next)
    }
    func acknowledgeCloudProfile(_ id: UUID, profile: V6CloudProfile) throws {
        guard cloudUserID == profile.id else { throw CancellationError() }
        var next = formal
        if next.cloudPendingProfile?.id == id { next.cloudPendingProfile = nil }
        if next.cloudPendingProfile == nil { next.displayName = profile.displayName;next.city = profile.city }
        try commit(next);applyCloudProfile(profile)
    }
    private func cloudEncoded(_ value: V6ExperienceSnapshot) throws -> Data {
        var copy = value
        V6GardenLayout.migrate(&copy)
        copy.cloudPendingWrites = nil; copy.cloudRevision = nil; copy.cloudLocalOnlyPhotoIDs = nil;copy.cloudPendingProfile = nil;copy.cloudLegacyImportWasOffered = nil
        copy.cloudPendingDataResetID = nil
        copy.cloudConfirmedSnapshot = nil
        copy.observationDrafts = nil
        for a in copy.archives.indices {
            for p in copy.archives[a].photos.indices where copy.archives[a].photos[p].origin != .example {
                copy.archives[a].photos[p].imagePath = "Photos/\(copy.archives[a].photos[p].id.uuidString).jpg"
            }
        }
        for p in copy.pendingPhotos.indices where copy.pendingPhotos[p].origin != .example {
            copy.pendingPhotos[p].imagePath = "Photos/\(copy.pendingPhotos[p].id.uuidString).jpg"
        }
        return try JSONEncoder().encode(copy)
    }
    private func preserveLocalFiles(in value: inout V6ExperienceSnapshot) {
        let photos = formal.archives.flatMap(\.photos) + formal.pendingPhotos
        var refs: [UUID:String] = [:]
        for p in photos { refs[p.id] = p.imagePath }
        for a in value.archives.indices {
            for p in value.archives[a].photos.indices {
                if let ref = refs[value.archives[a].photos[p].id] { value.archives[a].photos[p].imagePath = ref }
            }
        }
        for p in value.pendingPhotos.indices {
            if let ref = refs[value.pendingPhotos[p].id] { value.pendingPhotos[p].imagePath = ref }
        }
        value.observationDrafts = formal.observationDrafts
        value.cloudLocalOnlyPhotoIDs = formal.cloudLocalOnlyPhotoIDs
        value.cloudPendingProfile = formal.cloudPendingProfile
        value.cloudLegacyImportWasOffered = formal.cloudLegacyImportWasOffered
        value.cloudPendingDataResetID = formal.cloudPendingDataResetID
        if let user = cloudProfile {
            value.displayName = formal.cloudPendingProfile?.displayName ?? user.displayName
            value.city = formal.cloudPendingProfile?.city ?? user.city
        }
    }
    func acceptCloudGarden(_ garden: V6CloudGarden) throws {
        guard cloudUserID != nil else { throw V6CloudError.expired }
        var next = garden.snapshot
        preserveLocalFiles(in:&next)
        next.cloudRevision = garden.revision; next.cloudPendingWrites = []
        next.cloudConfirmedSnapshot = try cloudEncoded(garden.snapshot)
        try commit(next)
    }
    func prepareCloudWrite(_ write: V6CloudPendingWrite) throws -> Data {
        guard formal.cloudPendingDataResetID == nil else { throw V6CloudError.message("数据清除待确认，已暂停同步。") }
        guard let index = formal.cloudPendingWrites?.firstIndex(where: { $0.id == write.id }) else { throw CancellationError() }
        if let data = formal.cloudPendingWrites?[index].preparedBody { return data }
        let confirmed = try formal.cloudConfirmedSnapshot.map { try JSONDecoder().decode(V6ExperienceSnapshot.self, from: $0) } ?? formal
        var proposal: V6ExperienceSnapshot
        if write.baseSnapshot != nil {
            proposal = try V6CloudSync.applying(write, to: confirmed)
        } else {
            // Existing outboxes keep their original inventory-delta semantics.
            proposal = try JSONDecoder().decode(V6ExperienceSnapshot.self, from: write.snapshot)
            for (raw, delta) in write.inventoryDelta {
                if let kind = V6GardenObjectKind(rawValue: raw) {
                    proposal.inventory[kind] = confirmed.inventory[kind, default: 0] + delta
                }
            }
            for (kind, count) in confirmed.inventory where write.inventoryDelta[kind.rawValue] == nil { proposal.inventory[kind] = count }
            if write.reason != "行商兑换" { proposal.merchantRedemption = confirmed.merchantRedemption }
            if !write.objectsChanged {
                proposal.objects = confirmed.objects; proposal.retrievedPlants = confirmed.retrievedPlants
                proposal.dugCells = confirmed.dugCells; proposal.pavedCells = confirmed.pavedCells
            }
        }
        let json = try JSONSerialization.jsonObject(with:cloudEncoded(proposal))
        let data = try JSONSerialization.data(withJSONObject:["requestId":write.id.uuidString,"expectedRevision":formal.cloudRevision ?? 0,"snapshot":json,"reason":write.reason],options:[.sortedKeys])
        var next = formal;next.cloudPendingWrites![index].preparedBody = data
        try commit(next)
        return data
    }
    func acknowledgeCloudWrite(_ id: UUID, garden: V6CloudGarden, rejected: Bool = false) throws {
        guard formal.cloudPendingWrites?.first?.id == id else { throw CancellationError() }
        let remaining = Array((formal.cloudPendingWrites ?? []).dropFirst())
        var next = garden.snapshot
        for pending in remaining { next = try V6CloudSync.applying(pending, to: next) }
        preserveLocalFiles(in: &next)
        next.cloudRevision = garden.revision; next.cloudPendingWrites = remaining
        next.cloudConfirmedSnapshot = try cloudEncoded(garden.snapshot)
        try commit(next)
    }
    func backupAndAcceptCloudGarden(_ garden: V6CloudGarden) throws {
        let folder = saveURL.deletingLastPathComponent().appendingPathComponent("ConflictBackups",isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        try JSONEncoder().encode(formal).write(to:folder.appendingPathComponent("\(UUID()).json"),options:.atomic)
        try acceptCloudGarden(garden)
    }
    func legacyCloudImportBody() throws -> Data {
        guard canImportLegacyCloudData, let legacySaveURL else { throw V6CloudError.message("没有可导入的旧数据") }
        let sourceURL = legacySaveURL.deletingLastPathComponent().appendingPathComponent("legacy-cloud-source")
        let source: UUID
        if let old = try? String(contentsOf:sourceURL,encoding:.utf8), let id = UUID(uuidString:old) { source = id }
        else { source = UUID(); try source.uuidString.write(to:sourceURL,atomically:true,encoding:.utf8) }
        let old = try JSONDecoder().decode(V6ExperienceSnapshot.self,from:Data(contentsOf:legacySaveURL))
        return try JSONSerialization.data(withJSONObject:["requestId":source.uuidString,"expectedRevision":0,"importSourceId":source.uuidString,"confirmedImport":true,"snapshot":try JSONSerialization.jsonObject(with:cloudEncoded(old))],options:[.sortedKeys])
    }
    func finishLegacyCloudImport(_ garden: V6CloudGarden) throws {
        guard let owner = cloudUserID, let legacySaveURL else { throw V6CloudError.expired }
        let original = try Data(contentsOf:legacySaveURL)
        let backup = legacySaveURL.appendingPathExtension("pre-cloud-backup")
        if !FileManager.default.fileExists(atPath:backup.path) { try original.write(to:backup,options:.atomic) }
        let old = try JSONDecoder().decode(V6ExperienceSnapshot.self,from:original)
        let oldFiles = V6PhotoFiles(photos:legacySaveURL.deletingLastPathComponent().appendingPathComponent("Photos",isDirectory:true))
        try FileManager.default.createDirectory(at:photoDirectory,withIntermediateDirectories:true)
        for photo in old.archives.flatMap(\.photos) + old.pendingPhotos where photo.origin != .example {
            if let file = oldFiles.resolve(photo.imagePath), FileManager.default.fileExists(atPath:file.path) {
                let destination = photoDirectory.appendingPathComponent("\(photo.id.uuidString).jpg")
                if !FileManager.default.fileExists(atPath:destination.path) { try FileManager.default.copyItem(at:file,to:destination) }
            }
        }
        try owner.uuidString.write(to:legacySaveURL.deletingLastPathComponent().appendingPathComponent("legacy-cloud-owner"),atomically:true,encoding:.utf8)
        try acceptCloudGarden(garden)
    }
    func markExistingPhotosAsLocalOnly() throws {
        var next = formal
        next.cloudLocalOnlyPhotoIDs = Array(Set((next.cloudLocalOnlyPhotoIDs ?? []) + next.archives.flatMap(\.photos).map(\.id)))
        try commit(next)
    }
    func needsCloudPhoto(_ id: UUID) -> Bool {
        guard let photo = formal.archives.flatMap(\.photos).first(where: { $0.id == id }), let url = photoURL(photo) else { return false }
        return !FileManager.default.fileExists(atPath:url.path)
    }
    func restoreCloudPhoto(_ id: UUID, data: Data) throws {
        guard data.count <= 12*1024*1024, cloudUserID != nil else { throw V6CloudError.message("图片过大或账号已切换") }
        try FileManager.default.createDirectory(at:photoDirectory,withIntermediateDirectories:true)
        let name = "\(id.uuidString).jpg"
        try data.write(to:photoDirectory.appendingPathComponent(name),options:.atomic)
        var next = formal
        for a in next.archives.indices {
            for p in next.archives[a].photos.indices where next.archives[a].photos[p].id == id { next.archives[a].photos[p].imagePath = "Photos/\(name)" }
        }
        try commit(next)
    }

    private let defaults: UserDefaults
    private var saveURL: URL
    private var photoDirectory: URL

    var current: V6ExperienceSnapshot {
        switch mode {
        case .formal: formal
        case .demo: demo
        case .demoTwo: demoTwo
        case .competition: competition
        }
    }
    var isDemo: Bool { mode.isDemo }
    var isDemoTwo: Bool { mode == .demoTwo }
    var isCompetition: Bool { mode == .competition }
    /// Competition spending is never blocked by the balance. Earned points, reward
    /// de-duplication and placement rules still apply; the formal economy is unchanged.
    var hasUnlimitedPoints: Bool { isCompetition }
    var pointsDescription: String { hasUnlimitedPoints ? "∞" : current.points.formatted() }
    var gardenIdentity: String { isCompetition ? "competition-\(competition.competitionPhotosID?.uuidString ?? "legacy")" : mode.rawValue }
    var gardenNow: Date { gardenDate(at: wallClock()) }
    func gardenDate(at date: Date) -> Date {
        date.addingTimeInterval(isCompetition ? competition.competitionTimeOffset ?? 0 : 0)
    }
    func careState(for plant: V6GardenObject, at now: Date? = nil) -> V6PlantCareState {
        let now = now ?? gardenNow
        if isDemo { return plant.growth >= 100 ? .mature : .growing }
        return plant.careState(at: now)
    }
    var nextCompetitionEvent: V6CompetitionProgressEvent? {
        guard isCompetition else { return nil }
        return V6CompetitionPolicy.nextEvent(in: current, now: gardenNow)
    }
    var displayedBadgeWall: [V6BadgeWallPlacement] {
        let placements = isCompetition ? current.competitionBadgeWall ?? [] : isDemoTwo ? demoTwoBadgeWall : isDemo ? demoBadgeWall : formalBadgeWall
        return placements.filter { displayedBadgeIDs.contains($0.badgeID) }
    }
    var displayedBadgeIDs: Set<String> {
        if isDemoTwo { return current.earnedBadgeIDs }
        if isDemo {
            return Set((1...12).map { String(format: "album-%02d", $0) })
                .union(current.earnedBadgeIDs.intersection(["album-33"]))
        }
        return current.earnedBadgeIDs
    }
    var displayedBadgeDates: [String: Date] {
        if isDemoTwo { return current.earnedBadgeDates }
        if isDemo {
            var dates = Dictionary(uniqueKeysWithValues: (1...12).map { index in
                (String(format: "album-%02d", index), Date(timeIntervalSince1970: 1_700_000_000 + Double(index) * 86_400))
            })
            dates.merge(current.earnedBadgeDates.filter { $0.key == "album-33" }) { _, recent in recent }
            return dates
        }
        var dates = current.earnedBadgeDates
        for id in current.earnedBadgeIDs where dates[id] == nil {
            dates[id] = .distantPast
        }
        return dates
    }

    init(defaults: UserDefaults = .standard, saveURL: URL? = nil, photoDirectory: URL? = nil,
         content: V6ContentCatalog = .shared, competitionSaveURL: URL? = nil,
         now: @escaping () -> Date = { .now }) {
        self.defaults = defaults
        self.wallClock = now
        self.competition = .competition(now: now())
        let account = defaults.string(forKey: Self.sessionKey)?.trimmingCharacters(in: .whitespacesAndNewlines)
        signedInAccount = account?.isEmpty == false ? account : nil
        self.content = content
        formalBadgeWall = defaults.data(forKey: cloudUserID.map { "plantquest.v6.badge-wall.\($0.uuidString)" } ?? "plantquest.v6.badge-wall.formal")
            .flatMap { try? JSONDecoder().decode([V6BadgeWallPlacement].self, from: $0) } ?? []
        let directory = FileManager.default.urls(for: .applicationSupportDirectory,
                                                  in: .userDomainMask)[0]
            .appendingPathComponent("PlantQuestV6", isDirectory: true)
        self.saveURL = saveURL ?? directory.appendingPathComponent("formal-v2.json")
        self.competitionSaveURL = competitionSaveURL ?? (saveURL?.deletingPathExtension() ?? directory)
            .appendingPathComponent("Competition", isDirectory: true).appendingPathComponent("competition-v1.json")
        self.photoDirectory = photoDirectory ?? (saveURL?.deletingPathExtension() ?? directory).appendingPathComponent("Photos", isDirectory: true)
        self.legacySaveURL = self.saveURL
        mode = .formal
        var loaded = V6ExperienceSnapshot.formal
        var originalData: Data?
        if FileManager.default.fileExists(atPath: self.saveURL.path) {
            do {
                let data = try Data(contentsOf: self.saveURL); originalData = data
                loaded = try JSONDecoder().decode(V6ExperienceSnapshot.self, from: data)
                if (loaded.contentSchemaVersion ?? 0) > 1 || (loaded.observationSchedulingVersion ?? 0) > 2 { throw V6ContentError.invalid("存档格式较新，当前版本无法写入") }
            } catch { saveLoadError = "原存档读取失败：\(error.localizedDescription)" }
        }
        if let error = content.loadError { saveLoadError = error }
        var needsMigration = loaded.contentSchemaVersion == nil || (loaded.observationSchedulingVersion ?? 0) < 2
        if saveLoadError == nil { needsMigration = V6GardenLayout.migrate(&loaded) || needsMigration }
        let files = V6PhotoFiles(photos: self.photoDirectory)
        if saveLoadError == nil {
            for index in loaded.archives.indices {
                for photoIndex in loaded.archives[index].photos.indices where loaded.archives[index].photos[photoIndex].origin != .example {
                    let old = loaded.archives[index].photos[photoIndex].imagePath
                    let migrated = files.migratedReference(old)
                    loaded.archives[index].photos[photoIndex].imagePath = migrated
                    needsMigration = needsMigration || old != migrated
                }
            }
            for index in loaded.pendingPhotos.indices where loaded.pendingPhotos[index].origin != .example {
                let old = loaded.pendingPhotos[index].imagePath
                let migrated = files.migratedReference(old)
                loaded.pendingPhotos[index].imagePath = migrated
                needsMigration = needsMigration || old != migrated
            }
        }
        if saveLoadError == nil, let active = loaded.activeInteractiveTaskID {
            if let index = loaded.taskInstances?.firstIndex(where: { $0.id == active }) { loaded.taskInstances![index].pausedAt = now() }
            loaded.activeInteractiveTaskID = nil; needsMigration = true
        }
        if saveLoadError == nil {
            let speciesBefore = loaded.archives.map(\.species)
            V6TaskProgress.reconcile(&loaded, mode: .formal, catalog: content, now: now())
            needsMigration = needsMigration || speciesBefore != loaded.archives.map(\.species)
        }
        if needsMigration, let originalData, saveLoadError == nil {
            do {
                let backup = self.saveURL.appendingPathExtension("pre-content-backup")
                if !FileManager.default.fileExists(atPath: backup.path) { try originalData.write(to: backup, options: .atomic) }
                try JSONEncoder().encode(loaded).write(to: self.saveURL, options: .atomic)
            } catch { saveLoadError = "存档迁移未完成：\(error.localizedDescription)" }
        }
        for index in loaded.objects.indices where loaded.objects[index].kind.isPlant {
            // A pre-progression save starts its clock when first opened. Never
            // invent elapsed care or reward experience during decoding.
            if loaded.objects[index].plantedAt == nil { loaded.objects[index].plantedAt = .now }
            if loaded.objects[index].growthUpdatedAt == nil { loaded.objects[index].growthUpdatedAt = .now }
        }
        formal = loaded
        if FileManager.default.fileExists(atPath: self.competitionSaveURL.path) {
            do {
                let data = try Data(contentsOf: self.competitionSaveURL)
                var saved = try JSONDecoder().decode(V6ExperienceSnapshot.self, from: data)
                guard saved.competitionSchemaVersion == 1, (saved.contentSchemaVersion ?? 0) <= 1,
                      let offset = saved.competitionTimeOffset, offset.isFinite,
                      (0...V6CompetitionPolicy.maximumTimeOffset).contains(offset) else {
                    throw V6ContentError.invalid("比赛存档版本或时间无效")
                }
                if saved.competitionGuideVersion == nil {
                    // Older competition saves skipped teaching by construction.
                    // Preserve their plants, photos and clock, then offer teaching.
                    saved.competitionGuideVersion = 1
                    saved.didCompleteFirstGardenGuide = false
                }
                V6TaskProgress.reconcile(&saved, mode: .competition, catalog: content, now: now().addingTimeInterval(offset))
                if V6GardenLayout.migrate(&saved) {
                    let backup = self.competitionSaveURL.appendingPathExtension("pre-grid-v3-backup")
                    if !FileManager.default.fileExists(atPath: backup.path) { try data.write(to: backup, options: .atomic) }
                    try JSONEncoder().encode(saved).write(to: self.competitionSaveURL, options: .atomic)
                }
                competition = saved
            } catch { competitionLoadError = "比赛存档读取失败，原文件已保留：\(error.localizedDescription)" }
        }
        if let error = content.loadError { competitionLoadError = error }
        V6TaskProgress.reconcile(&demo, mode: .demo, catalog: content)
        V6TaskProgress.reconcile(&demoTwo, mode: .demoTwo, catalog: content)
        pendingRewards = loaded.pendingRewardReceipts ?? []
        if let saveLoadError { feedback = saveLoadError }
        else {
            // Do not sweep when a backup cannot be read. It may contain the only
            // remaining reference to a photo needed for recovery.
            var referenced = loaded.archives.flatMap(\.photos).filter { $0.origin != .example }.map(\.imagePath)
            referenced += loaded.pendingPhotos.filter { $0.origin != .example }.map(\.imagePath)
            let draftPhotos = (loaded.observationDrafts ?? [:]).values.compactMap(\.photo)
            referenced += draftPhotos.filter { $0.origin != .example }.map(\.imagePath)
            let backup = self.saveURL.appendingPathExtension("pre-content-backup")
            var canClean = true
            if FileManager.default.fileExists(atPath: backup.path) {
                if let data = try? Data(contentsOf: backup), let snapshot = try? JSONDecoder().decode(V6ExperienceSnapshot.self, from: data) {
                    referenced += snapshot.archives.flatMap(\.photos).filter { $0.origin != .example }.map(\.imagePath)
                    referenced += snapshot.pendingPhotos.filter { $0.origin != .example }.map(\.imagePath)
                    let backupDrafts = (snapshot.observationDrafts ?? [:]).values.compactMap(\.photo)
                    referenced += backupDrafts.filter { $0.origin != .example }.map(\.imagePath)
                } else { canClean = false }
            }
            if canClean {
                let references = referenced
                let cutoff = Date.now.addingTimeInterval(-3600)
                Task { await V6PhotoStorage.cleanOrphans(references: references, files: files, olderThan: cutoff) }
            }
        }
    }

    func switchMode(to newMode: V6ExperienceMode) {
        guard mode != newMode else { return }
        mode = newMode
        restoreLocalAvatar()
        pendingRewards = current.pendingRewardReceipts ?? []
        activeCareAnimationIDs = []
        feedback = isCompetition ? competitionLoadError ?? "已进入比赛演示" : newMode.isDemo ? "已进入花园" : "已返回正式花园"
        if isCompetition {
            do {
                try commit(current)
                try refreshGrowth()
                refreshDemoTwoRecovery()
            } catch { feedback = error.localizedDescription }
        }
    }

    /// Clock, progression and queued receipts commit together. Never move the
    /// phone clock or rewrite capturedAt on observation evidence.
    func advanceCompetitionTime(by interval: TimeInterval) throws {
        guard isCompetition else { throw V6CompetitionError.unavailable }
        let offset = (competition.competitionTimeOffset ?? 0) + interval
        guard interval.isFinite, interval > 0, offset.isFinite,
              offset <= V6CompetitionPolicy.maximumTimeOffset else { throw V6CompetitionError.invalidTime }
        let target = wallClock().addingTimeInterval(offset)
        try edit(rewardTitle: "花园有了新变化", rewardSource: "成长阶段") { state in
            V6HarvestPolicy.reconcile(&state, now: gardenNow)
            state.competitionTimeOffset = offset
            for index in state.objects.indices where state.objects[index].kind.isPlant {
                let previous = state.objects[index].growth
                state.objects[index].advanceGrowth(to: target, pausesWithoutCare: true)
                Self.rewardGrowthStages(for: state.objects[index], previousGrowth: previous, in: &state)
                Self.unlockGrowthBadges(for: state.objects[index], in: &state)
            }
            advanceRecoveries(in: &state, now: target)
            V6HarvestPolicy.reconcile(&state, now: target)
        }
        refreshDemoTwoRecovery(now: target)
        feedback = "花园时间已快进，真实照片日期保持不变"
    }

    func advanceToNextCompetitionEvent() throws {
        guard isCompetition else { throw V6CompetitionError.unavailable }
        guard let event = nextCompetitionEvent else { throw V6CompetitionError.noUpcomingEvent }
        try advanceCompetitionTime(by: max(1, event.date.timeIntervalSince(gardenNow)))
    }

    func resetCompetitionProgress() throws {
        guard isCompetition else { throw V6CompetitionError.unavailable }
        if let error = content.loadError { throw V6ContentError.invalid(error) }
        var fresh = V6ExperienceSnapshot.competition(now: wallClock())
        V6TaskProgress.reconcile(&fresh, mode: .competition, catalog: content, now: wallClock())
        // Each reset gets a new media namespace. A failed write leaves the old
        // snapshot and photos intact; old media is deleted only after success.
        try writeCompetition(fresh)
        competition = fresh
        activeCareAnimationIDs = []
        competitionLoadError = nil
        pendingRewards = []
        demoTwoRecoveryProgress = 0
        avatars[.competition] = nil
        environmentInspectionRequestID = nil
        feedback = "比赛花园已重置"
        let media = competitionSaveURL.deletingLastPathComponent().appendingPathComponent("Media", isDirectory: true)
        let currentMedia = competitionPhotosURL(for: fresh).deletingLastPathComponent()
        if FileManager.default.fileExists(atPath: media.path) {
            do {
                for directory in try FileManager.default.contentsOfDirectory(at: media, includingPropertiesForKeys: nil)
                    where directory != currentMedia {
                    try FileManager.default.removeItem(at: directory)
                }
            }
            catch { throw V6CloudError.message("体验进度已重置，旧照片清理未完成，请重试：\(error.localizedDescription)") }
        }
        if FileManager.default.fileExists(atPath:localAvatarURL.path) { try FileManager.default.removeItem(at:localAvatarURL) }
    }

    func resetCurrentExperienceProgress() throws {
        guard mode != .formal else { throw V6GardenCommandError.notReady }
        if isCompetition { try resetCompetitionProgress();return }
        for url in [photoFiles.photos,photoFiles.drafts,localAvatarURL] where FileManager.default.fileExists(atPath:url.path) {
            try FileManager.default.removeItem(at:url)
        }
        var fresh: V6ExperienceSnapshot = isDemoTwo ? .demoTwo : .demo
        V6TaskProgress.reconcile(&fresh,mode:mode,catalog:content,now:wallClock())
        try commit(fresh)
        if isDemoTwo { demoTwoBadgeWall = [] } else { demoBadgeWall = Self.initialDemoBadgeWall }
        avatars[mode] = nil;demoTwoRecoveryProgress = 0;environmentInspectionRequestID = nil
        feedback = "演示花园已恢复初始状态"
    }

    private func competitionPhotosURL(for state: V6ExperienceSnapshot) -> URL {
        competitionSaveURL.deletingLastPathComponent().appendingPathComponent("Media", isDirectory: true)
            .appendingPathComponent(state.competitionPhotosID?.uuidString ?? "Legacy", isDirectory: true)
            .appendingPathComponent("Photos", isDirectory: true)
    }

    private func writeCompetition(_ snapshot: V6ExperienceSnapshot) throws {
        try FileManager.default.createDirectory(at: competitionSaveURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: competitionSaveURL, options: .atomic)
    }

    func clearFormalProgress() throws {
        // Do not acknowledge deletion if a file-system operation failed.
        for url in [photoDirectory, V6PhotoFiles(photos: photoDirectory).drafts,
                    saveURL, saveURL.appendingPathExtension("pre-content-backup")] {
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        }
        defaults.removeObject(forKey: cloudUserID.map { "plantquest.v6.badge-wall.\($0.uuidString)" } ?? "plantquest.v6.badge-wall.formal")
        formalBadgeWall = []
        formal = .formal
        saveLoadError = nil
        if mode == .formal { pendingRewards = [] }
        avatars[.formal] = nil
        signOut()
        feedback = "正式花园内容已清除"
    }

    func saveBadgeWall(_ placements: [V6BadgeWallPlacement]) {
        let earned = displayedBadgeIDs
        var seen = Set<String>()
        let valid = placements.filter { earned.contains($0.badgeID) && seen.insert($0.badgeID).inserted }
            .map { V6BadgeWallPlacement(badgeID: $0.badgeID, x: $0.x, y: $0.y) }
        if isCompetition {
            editWithoutThrow { $0.competitionBadgeWall = valid }
        } else if isDemoTwo {
            demoTwoBadgeWall = valid
        } else if isDemo {
            demoBadgeWall = valid
        } else {
            formalBadgeWall = valid
            defaults.set(try? JSONEncoder().encode(valid), forKey: cloudUserID.map { "plantquest.v6.badge-wall.\($0.uuidString)" } ?? "plantquest.v6.badge-wall.formal")
        }
    }

    func dig(_ cell: V6GardenCell) throws {
        try edit { state in
            guard Self.isInside(cell) else { throw V6GardenCommandError.outOfBounds }
            if (state.blockedWaterCells ?? []).contains(cell) {
                throw V6GardenCommandError.landUnavailable
            }
            guard !state.dugCells.contains(cell) else { throw V6GardenCommandError.alreadyDug }
            guard !state.objects.contains(where: { $0.occupiedCells.contains(cell) }) else {
                throw V6GardenCommandError.occupied
            }
            if !hasUnlimitedPoints {
                guard state.points >= 2 else { throw V6GardenCommandError.insufficientPoints }
                state.points -= 2
            }
            state.dugCells.insert(cell)
            state.pavedCells?.remove(cell)
        }
        feedback = "开垦完成"
    }

    /// One touch update commits all crossed cells together. Invalid or already
    /// cultivated cells are skipped without interrupting the finger's path.
    func digContinuously(_ cells: [V6GardenCell]) throws -> [V6GardenCell] {
        let occupied = Set(current.objects.flatMap(\.occupiedCells))
        let blocked = current.blockedWaterCells ?? []
        var seen: Set<V6GardenCell> = []
        let available = cells.filter {
            seen.insert($0).inserted && Self.isInside($0) && !blocked.contains($0)
                && !occupied.contains($0) && !current.dugCells.contains($0)
        }
        guard !available.isEmpty else { return [] }
        let unlimited = isCompetition
        let dug = try edit { state in
            var dug: [V6GardenCell] = []
            for cell in available {
                if !unlimited {
                    guard state.points >= 2 else { break }
                    state.points -= 2
                }
                state.dugCells.insert(cell)
                state.pavedCells?.remove(cell)
                dug.append(cell)
            }
            return dug
        }
        if !dug.isEmpty { feedback = "开垦完成" }
        return dug
    }

    func pave(_ ground: V6GardenGround, at cell: V6GardenCell) throws {
        guard V6GardenGround.pavingOptions.contains(ground) else { throw V6GardenCommandError.requiresDigTool }
        try edit { state in
            guard Self.isInside(cell) else { throw V6GardenCommandError.outOfBounds }
            if (state.blockedWaterCells ?? []).contains(cell) {
                throw V6GardenCommandError.landUnavailable
            }
            guard !state.objects.contains(where: { $0.occupiedCells.contains(cell) }) else {
                throw V6GardenCommandError.occupied
            }
            state.dugCells.remove(cell)
            var paved = state.pavedCells ?? []
            if ground == .path { paved.insert(cell) }
            else { paved.remove(cell) }
            state.pavedCells = paved
        }
        feedback = ground == .path ? "小路已铺好" : "已恢复草地"
    }

    func buy(_ kind: V6GardenObjectKind) throws {
        try edit { state in
            guard let cost = shopPrice(for: kind) else { throw V6GardenCommandError.noInventory }
            guard isShopItemUnlocked(kind) else { throw V6GardenCommandError.seedLocked }
            if !hasUnlimitedPoints {
                guard state.points >= cost else { throw V6GardenCommandError.insufficientPoints }
                state.points -= cost
            }
            state.inventory[kind, default: 0] += 1
            if !kind.isPlant { state.didCompleteBirdShopGuide = true }
        }
        feedback = "\(kind.title)已放进背包"
    }

    func isShopItemUnlocked(_ kind: V6GardenObjectKind) -> Bool {
        guard kind.shopCost != nil else { return false }
        if isDemo { return true }
        guard isBirdShopUnlocked else { return false }
        if kind.isPlant {
            return current.archives.contains { $0.species == kind.rawValue && $0.isBoundToRealPlant }
        }
        // Competition opens every furniture item at once; seeds still need a real photo.
        if isCompetition { return true }
        return current.level >= V6ProgressionPolicy.requiredLevel(for: kind)
    }

    var isBirdShopUnlocked: Bool {
        isDemo || current.level >= V6ProgressionPolicy.birdShopUnlockLevel
    }

    /// Backfill existing Lv.3–4 gardens and retain a durable, one-time claim.
    func prepareBirdShopUnlock() {
        guard !isDemo, isBirdShopUnlocked,
              !(current.experienceEvents ?? []).contains(V6ProgressionPolicy.birdShopUnlockEvent) else { return }
        do { try edit(presentsReward: false) { Self.grantBirdShopUnlockIfNeeded(in: &$0) } }
        catch { feedback = "花园保存失败：\(error.localizedDescription)" }
    }

    var needsBirdShopGuide: Bool {
        !isDemo && isBirdShopUnlocked && current.didCompleteBirdShopGuide != true
    }

    var unseenFurnitureUnlocks: [V6GardenObjectKind] {
        guard !isDemo, isBirdShopUnlocked else { return [] }
        return V6GardenObjectKind.furniture.filter {
            isShopItemUnlocked($0) && !(current.acknowledgedFurnitureUnlocks ?? []).contains($0)
        }
    }

    @discardableResult
    func acknowledgeFurnitureUnlocks(_ kinds: [V6GardenObjectKind]) -> Bool {
        let eligible = Set(kinds.filter { !$0.isPlant && isShopItemUnlocked($0) })
        guard !eligible.isEmpty else { return true }
        return editWithoutThrow {
            $0.acknowledgedFurnitureUnlocks = ($0.acknowledgedFurnitureUnlocks ?? []).union(eligible)
        }
    }

    func shopPrice(for kind: V6GardenObjectKind) -> Int? {
        kind.shopCost
    }

    func canAfford(_ kind: V6GardenObjectKind) -> Bool {
        guard let cost = shopPrice(for: kind) else { return false }
        return hasUnlimitedPoints || current.points >= cost
    }

    func place(_ kind: V6GardenObjectKind, at cell: V6GardenCell) throws {
        let wasAdjusted = current.environmentEvent?.adjustedAt != nil
        let objectID = inventoryObject(for: kind).id
        let isEnvironmentPlant = hasEnvironmentTask(for: objectID)
        try edit(rewardTitle: kind.isPlant ? "种下新的生命" : "花园布置完成",
                 rewardSource: kind.isPlant ? "首次种下\(kind.title)" : "布置\(kind.title)") { state in
            guard state.inventory[kind, default: 0] > 0 else { throw V6GardenCommandError.noInventory }
            var object = inventoryObject(for: kind)
            object.anchor = cell
            try Self.validatePlacement(object, in: state, preparesTransplantSoil: isEnvironmentPlant)
            state.inventory[kind, default: 0] -= 1
            if mode.persistsProgress, state.retrievedPlants?.contains(where: { $0.id == object.id }) == true {
                object.resumeGrowth(at: gardenNow)
                object.harvestBatch?.checkedAt = gardenNow
            }
            state.retrievedPlants?.removeAll { $0.id == object.id }
            state.objects.append(object)
            adjustEnvironment(for: object, in: &state)
            if kind.isPlant && object.growth < 15 {
                Self.award(0, experience: 5, event: "plant-species:\(kind.rawValue)", in: &state)
            }
            if kind.isPlant && mode.persistsProgress { Self.unlockBadge("album-03", in: &state) }
            if !kind.isPlant && mode.persistsProgress {
                Self.unlockDecorationBadgeIfNeeded(in: &state)
                if kind == .stool, state.didReceiveFirstGardenFurniture == true, state.didCompleteFirstGardenGuide != true {
                    state.didPlaceFirstGardenFurniture = true
                }
            }
        }
        if isEnvironmentPlant { finishEnvironmentPlacement(wasAdjusted: wasAdjusted, at: cell) }
        else { feedback = kind == .ginkgo ? "银杏种下了" : "\(kind.title)已放好" }
    }

    func placeFromBag(_ kind: V6GardenObjectKind, at cell: V6GardenCell, id: UUID = UUID()) throws {
        let wasAdjusted = current.environmentEvent?.adjustedAt != nil
        let objectID = inventoryObject(for: kind).id
        let isEnvironmentPlant = hasEnvironmentTask(for: objectID)
        try edit(rewardTitle: kind.isPlant ? "种下新的生命" : "花园布置完成",
                 rewardSource: kind.isPlant ? "首次种下\(kind.title)" : "布置\(kind.title)") { state in
            var object = inventoryObject(for: kind, id: id)
            object.anchor = cell
            try Self.validatePlacement(object, in: state, preparesTransplantSoil: isEnvironmentPlant)
            if state.inventory[kind, default: 0] > 0 {
                state.inventory[kind, default: 0] -= 1
            } else {
                throw V6GardenCommandError.noInventory
            }
            if mode.persistsProgress, state.retrievedPlants?.contains(where: { $0.id == object.id }) == true {
                object.resumeGrowth(at: gardenNow)
            }
            state.objects.append(object)
            adjustEnvironment(for: object, in: &state)
            state.retrievedPlants?.removeAll { $0.id == object.id }
            if kind.isPlant && object.growth < 15 {
                Self.award(0, experience: 5, event: "plant-species:\(kind.rawValue)", in: &state)
            }
            if kind.isPlant && mode.persistsProgress { Self.unlockBadge("album-03", in: &state) }
            if !kind.isPlant && mode.persistsProgress {
                Self.unlockDecorationBadgeIfNeeded(in: &state)
                if kind == .stool, state.didReceiveFirstGardenFurniture == true, state.didCompleteFirstGardenGuide != true {
                    state.didPlaceFirstGardenFurniture = true
                }
            }
        }
        if isEnvironmentPlant { finishEnvironmentPlacement(wasAdjusted: wasAdjusted, at: cell) }
        else { feedback = kind == .ginkgo ? "银杏种下了" : "\(kind.title)已放好" }
    }

    func putFence(_ piece: V6FencePiece) throws {
        try edit { state in
            if let error = piece.validationError(in: state, ignoring: piece.id) { throw error }
            var pieces = state.fences ?? []
            if let index = pieces.firstIndex(where: { $0.id == piece.id }) { pieces[index] = piece }
            else { pieces.append(piece) }
            state.fences = pieces
        }
        feedback = "围栏已接上，可以继续拼接"
    }

    func removeFence(_ id: UUID) throws {
        try edit { state in
            guard state.fences?.contains(where: { $0.id == id }) == true else {
                throw V6GardenCommandError.objectMissing
            }
            state.fences?.removeAll { $0.id == id }
        }
        feedback = "已拆下这一段"
    }

    func canPlace(_ kind: V6GardenObjectKind, at cell: V6GardenCell,
                  moving id: UUID? = nil) -> Bool {
        var object = id.flatMap { target in current.objects.first { $0.id == target } } ?? inventoryObject(for: kind)
        object.anchor = cell
        return (try? Self.validatePlacement(
            object, in: current, ignoring: id,
            preparesTransplantSoil: hasEnvironmentTask(for: id ?? inventoryObject(for: kind).id)
        )) != nil
    }

    func move(_ id: UUID, to cell: V6GardenCell) throws {
        let wasAdjusted = current.environmentEvent?.adjustedAt != nil
        try edit(rewardTitle: "探索有收获", rewardSource: "调整植物的生长环境") { state in
            guard let index = state.objects.firstIndex(where: { $0.id == id }) else {
                throw V6GardenCommandError.objectMissing
            }
            var object = state.objects[index]
            let previousAnchor = object.anchor
            object.anchor = cell
            try Self.validatePlacement(object, in: state, ignoring: id,
                                       preparesTransplantSoil: hasEnvironmentTask(for: id))
            state.objects[index] = object
            if object.kind == .stool, previousAnchor != cell, state.didPlaceFirstGardenFurniture == true,
               state.didCompleteFirstGardenGuide != true {
                state.didMoveFirstGardenFurniture = true
                state.didCompleteFirstGardenGuide = true
            }
            adjustEnvironment(for: object, in: &state)
        }
        if current.environmentEvent?.plantID == id {
            finishEnvironmentPlacement(wasAdjusted: wasAdjusted, at: cell)
        } else { feedback = "位置已更新" }
    }

    private func hasEnvironmentTask(for plantID: UUID) -> Bool {
        current.taskInstances?.contains { $0.plantID == plantID && $0.definition.template == .environmentAdjustment } == true
    }

    private func environmentFacts(for object: V6GardenObject, in state: V6ExperienceSnapshot) -> V6GardenEnvironmentFacts {
        if let cells = state.environmentCellFacts {
            let facts = object.occupiedCells.map { cells[$0] ?? .init() }
            return .init(wetSoil: facts.contains { $0.wetSoil }, enoughLight: facts.allSatisfy { $0.enoughLight })
        }
        return state.environmentFacts?[object.id] ?? .init()
    }

    /// Spatial evaluators (river, shade) publish facts; content only chooses
    /// supported conditions and never executes downloaded scripts.
    func updateEnvironmentLayout(_ cells: [V6GardenCell: V6GardenEnvironmentFacts]) throws {
        try edit(rewardTitle: "探索有收获", rewardSource: "有效调整花园环境") { state in
            state.environmentCellFacts = cells
            for object in state.objects where object.kind.isPlant {
                var values = state.environmentFacts ?? [:]
                values[object.id] = environmentFacts(for: object, in: state)
                state.environmentFacts = values
                adjustEnvironment(for: object, in: &state)
            }
        }
    }

    private func adjustEnvironment(for object: V6GardenObject, in state: inout V6ExperienceSnapshot) {
        let indexes = (state.taskInstances ?? []).indices.filter {
            state.taskInstances![$0].plantID == object.id && state.taskInstances![$0].definition.template == .environmentAdjustment
        }
        guard !indexes.isEmpty else { return }
        if state.environmentCellFacts != nil {
            var values = state.environmentFacts ?? [:]
            values[object.id] = environmentFacts(for: object, in: state)
            state.environmentFacts = values
        }
        state.dugCells.formUnion(object.occupiedCells); state.pavedCells?.subtract(object.occupiedCells)
        for index in indexes {
            let task = state.taskInstances![index]
            let suitable = isDemoTwo ? V6DemoTwoGardenPolicy.isSuitable(object.anchor)
                : environmentFacts(for: object, in: state).isSuitable(for: task.definition)
            if let claim = V6TaskEngine.apply(.adjustEnvironment(isSuitable: suitable), to: &state.taskInstances![index], now: gardenNow) {
                Self.award(claim.reward.points, experience: claim.reward.experience, event: "environment:\(task.id)", in: &state)
            }
        }
        V6TaskProgress.mirrorEnvironment(in: &state)
    }

    private func finishEnvironmentPlacement(wasAdjusted: Bool, at cell: V6GardenCell) {
        if !wasAdjusted, current.environmentEvent?.adjustedAt != nil { feedback = "调整有效，植物舒服一些了" }
        else { feedback = "位置已更新"; refreshDemoTwoRecovery() }
    }

    func rotate(_ id: UUID) throws {
        try edit { state in
            guard let index = state.objects.firstIndex(where: { $0.id == id }) else {
                throw V6GardenCommandError.objectMissing
            }
            var rotated = state.objects[index]
            rotated.facesRight.toggle()
            try Self.validatePlacement(rotated, in: state, ignoring: id)
            state.objects[index] = rotated
        }
        feedback = "方向已调整"
    }

    func retrieve(_ id: UUID) throws {
        try edit { state in
            V6HarvestPolicy.reconcile(&state, now: gardenNow)
            guard let index = state.objects.firstIndex(where: { $0.id == id }) else {
                throw V6GardenCommandError.objectMissing
            }
            if mode.persistsProgress {
                let previous = state.objects[index].growth
                state.objects[index].advanceGrowth(to: gardenNow, pausesWithoutCare: true)
                Self.rewardGrowthStages(for: state.objects[index], previousGrowth: previous, in: &state)
                Self.unlockGrowthBadges(for: state.objects[index], in: &state)
                if state.objects[index].kind.isPlant { state.objects[index].growthPausedAt = gardenNow }
            }
            let object = state.objects.remove(at: index)
            state.inventory[object.kind, default: 0] += 1
            if object.kind.isPlant {
                var plants = state.retrievedPlants ?? []
                plants.append(object)
                state.retrievedPlants = plants
            }
        }
        refreshDemoTwoRecovery()
        feedback = "已收回背包"
    }

    func inventoryObject(for kind: V6GardenObjectKind, id: UUID = UUID()) -> V6GardenObject {
        if let retrieved = current.retrievedPlants?.first(where: { $0.kind == kind }) { return retrieved }
        var object = V6GardenObject(id: id, kind: kind, anchor: .init(column: 0, row: 0))
        if mode.persistsProgress { object.plantedAt = gardenNow; object.growthUpdatedAt = gardenNow }
        return object
    }

    @discardableResult
    func acknowledgeBirdUnlock() -> Bool {
        editWithoutThrow { $0.didAcknowledgeBirdUnlock = true }
    }

    @discardableResult
    func care(for id: UUID, fertilize: Bool, now: Date? = nil) throws -> V6CareResult {
        let now = now ?? gardenNow
        let action = fertilize ? "fertilize" : "water"
        let result = try edit(rewardTitle: "照料有收获", rewardSource: fertilize ? "施肥" : "浇水",
                              presentsReward: shouldPresentCareReward(fertilize: fertilize)) { state -> V6CareResult in
            V6HarvestPolicy.reconcile(&state, now: now)
            guard let index = state.objects.firstIndex(where: { $0.id == id }) else {
                throw V6GardenCommandError.objectMissing
            }
            guard state.objects[index].kind.isPlant else { throw V6GardenCommandError.wrongObject }
            var presented = state.presentedCareRewards ?? []
            presented.insert(action)
            state.presentedCareRewards = presented
            if mode.isDemo {
                let previous = state.objects[index].growth
                if state.objects[index].kind == .ginkgo {
                    if fertilize {
                        state.objects[index].demoFertilizerCount = (state.objects[index].demoFertilizerCount ?? 0) + 1
                    } else {
                        state.objects[index].demoWaterCount = (state.objects[index].demoWaterCount ?? 0) + 1
                    }
                    let water = min(2, state.objects[index].demoWaterCount ?? 0)
                    let fertilizer = min(2, state.objects[index].demoFertilizerCount ?? 0)
                    let steps = water + fertilizer
                    let growth = steps == 4 ? 100 : [0, 20, 40, 65][steps]
                    state.objects[index].growth = growth
                    state.objects[index].preciseGrowth = Double(growth)
                } else {
                    state.objects[index].growth = min(100, previous + (fertilize ? 6 : 4))
                    state.objects[index].preciseGrowth = Double(state.objects[index].growth)
                }
                state.objects[index].lastCareAt = now
                state.objects[index].growthUpdatedAt = now
                Self.rewardCareAndGrowth(for: state.objects[index], previousGrowth: previous,
                                         now: now, fertilize: fertilize, in: &state)
                return V6CareResult(plantID: id, previousGrowth: previous,
                                    growth: state.objects[index].growth,
                                    nextCareAt: nil, fertilized: fertilize)
            }
            let count = V6ProgressionPolicy.careCount(state.objects[index].careCount,
                                                     lastCareAt: state.objects[index].lastCareAt, at: now)
            if let next = state.objects[index].nextCareAt(at: now), now < next {
                throw V6GardenCommandError.cooldown
            }
            let earlierGrowth = state.objects[index].growth
            state.objects[index].advanceGrowth(to: now, pausesWithoutCare: true)
            let previous = earlierGrowth
            let increment = fertilize ? V6ProgressionPolicy.fertilizerGrowth : V6ProgressionPolicy.wateringGrowth
            let growth = min(100, (state.objects[index].preciseGrowth ?? Double(previous)) + Double(increment))
            state.objects[index].preciseGrowth = growth
            state.objects[index].growth = Int(growth)
            state.objects[index].lastCareAt = now
            state.objects[index].growthPausedDuration = 0
            state.objects[index].careDay = V6ProgressionPolicy.careCycleStart(at: now)
            state.objects[index].careCount = count + 1
            Self.rewardCareAndGrowth(for: state.objects[index], previousGrowth: previous,
                                     now: now, fertilize: fertilize, in: &state)
            if mode.persistsProgress {
                if !fertilize {
                    Self.unlockBadge("album-09", in: &state)
                }
                Self.unlockGrowthBadges(for: state.objects[index], in: &state)
            }
            return V6CareResult(plantID: id, previousGrowth: previous, growth: state.objects[index].growth,
                                nextCareAt: state.objects[index].nextCareAt(at: now), fertilized: fertilize)
        }
        feedback = mode.isDemo
            ? "\(fertilize ? "施肥" : "浇水")完成 · 成长 \(result.previousGrowth) → \(result.growth)"
            : "\(fertilize ? "施肥" : "浇水")后，成长 \(result.previousGrowth) → \(result.growth)"
        return result
    }

    func shouldPresentCareReward(fertilize: Bool) -> Bool {
        !(current.presentedCareRewards ?? []).contains(fertilize ? "fertilize" : "water")
    }

    func refreshGrowth(now: Date? = nil) throws {
        let now = now ?? gardenNow
        guard mode.persistsProgress else { return }
        guard current.objects.contains(where: { $0.kind.isPlant && ($0.growth < 100 || V6HarvestCatalog.shared?.material($0.kind.rawValue) != nil)
            && now.timeIntervalSince($0.growthUpdatedAt ?? now) >= 60 }) else { return }
        try edit(rewardSource: "自然成长") { state in
            V6HarvestPolicy.reconcile(&state, now: now)
            for index in state.objects.indices {
                let previous = state.objects[index].growth
                state.objects[index].advanceGrowth(to: now, pausesWithoutCare: true)
                Self.rewardGrowthStages(for: state.objects[index], previousGrowth: previous, in: &state)
                if mode.persistsProgress { Self.unlockGrowthBadges(for: state.objects[index], in: &state) }
            }
            V6HarvestPolicy.reconcile(&state, now: now)
        }
    }

    func harvest(_ id: UUID, now: Date? = nil) throws {
        let now = now ?? gardenNow
        try edit(rewardTitle: "收获成熟果实", rewardSource: "收获果实") { state in
            V6HarvestPolicy.reconcile(&state, now: now)
            guard let index = state.objects.firstIndex(where: { $0.id == id }) else {
                throw V6GardenCommandError.objectMissing
            }
            guard let material = V6HarvestCatalog.shared?.material(state.objects[index].kind.rawValue) else { throw V6GardenCommandError.wrongObject }
            guard state.objects[index].harvestBatch?.ready == true else { throw V6HarvestError.notReady }
            state.objects[index].lastHarvestAt = now
            state.objects[index].harvestBatch?.elapsed = 0
            state.objects[index].harvestBatch?.checkedAt = now
            state.objects[index].harvestBatch?.ready = false
            var materials = state.harvestMaterials ?? [:]
            materials[material.id, default: 0] += material.amount
            state.harvestMaterials = materials
            if state.merchantJourney == nil {
                state.merchantJourney = .init(seed: UInt32.random(in: 1...UInt32.max), firstArrivedAt: now)
            }
            Self.award(20, experience: 0,
                       event: "harvest:\(id):\(now.timeIntervalSince1970)", in: &state)
            if mode.persistsProgress {
                Self.unlockBadge("album-12", in: &state)
            }
        }
        feedback = "收获物已放进背包「收获」，积分 +20；看看刺猬行商有没有来访吧"
    }

    func exchangeWithMerchant(_ kind: V6GardenObjectKind, visitIndex: Int) throws {
        if cloudUserID != nil, mode == .formal, pendingMerchantRedemption != nil {
            throw V6CloudError.message("上次行商兑换仍待确认，请先同步原请求。")
        }
        guard let item = kind.merchantFurniture else { throw V6HarvestError.unavailable }
        try edit(rewardSource: "行商兑换", presentsReward: false) { state in
            guard let journey = state.merchantJourney, let visit = V6HarvestPolicy.visit(for: journey, now: gardenNow),
                  visit.isPresent(at: gardenNow) else { throw V6HarvestError.absent }
            guard visit.index == visitIndex, visit.offers.contains(item.id) else { throw V6HarvestError.changedVisit }
            var materials = state.harvestMaterials ?? [:]
            guard item.recipe.allSatisfy({ materials[$0.key, default: 0] >= $0.value }) else { throw V6HarvestError.insufficientMaterials }
            for (id, count) in item.recipe { materials[id, default: 0] -= count }
            state.harvestMaterials = materials
            state.inventory[kind, default: 0] += 1
            state.merchantRedemption = .init(id: UUID(), visitIndex: visit.index, kind: kind.rawValue)
        }
        feedback = "\(item.title)已放进家具背包"
    }

    @discardableResult
    func finishGinkgoExample(name: String = "银杏示例",
                             locationHint: String = "示例位置 · 校门右侧", photos: [V6ObservationPhoto] = []) -> Bool {
        guard !current.didCompleteGinkgoExample else { return true }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLocation = locationHint.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = editWithoutThrow(rewardTitle: "第一次认识银杏！", rewardSource: "完成探索") { state in
            state.didCompleteGinkgoExample = true
            state.inventory[.ginkgo, default: 0] += 1
            // Retain the teaching receipt for cloud reward settlement, without
            // exposing it as a real archive, digital twin or revisit target.
            let samplePhotos = photos.filter { $0.origin == .example }
            let examplePhotos = samplePhotos.isEmpty ? [V6ObservationPhoto(origin: .example, imagePath: "V6GinkgoExamplePhoto")] : samplePhotos
            if let index = state.archives.firstIndex(where: { $0.species == "ginkgo" && $0.isExample }) {
                state.archives[index].photos.insert(contentsOf: examplePhotos, at: 0)
                state.archives[index].isExample = true
            } else {
                state.archives.append(V6PlantArchive(
                    species: "ginkgo", nickname: trimmedName.isEmpty ? "银杏示例" : trimmedName,
                    isExample: true, isBoundToRealPlant: false,
                    locationHint: trimmedLocation.isEmpty ? nil : trimmedLocation,
                    photos: examplePhotos
                ))
            }
            Self.unlockBadge("album-33", in: &state)
            Self.award(50, experience: 20, event: "welcome", in: &state)
        }
        if saved { feedback = "银杏种子已放进背包" }
        return saved
    }

    @discardableResult
    func savePendingPhoto(_ photo: V6ObservationPhoto) -> Bool {
        let saved = editWithoutThrow { state in
            if let index = state.pendingPhotos.firstIndex(where: { $0.id == photo.id }) {
                state.pendingPhotos[index] = photo
            } else { state.pendingPhotos.append(photo) }
        }
        if saved { feedback = "这次发现已保存，等待确认" }
        return saved
    }

    /// Saves the whole evidence set atomically, so it can be resumed after relaunch.
    func savePendingPhotos(_ photos: [V6ObservationPhoto]) throws {
        let realPhotos = photos.filter { $0.origin != .example }
        let ids = Set(realPhotos.map(\.id))
        let groups = Set(realPhotos.map { $0.recognitionGroupID ?? $0.id })
        try edit { state in
            state.pendingPhotos.removeAll { groups.contains($0.recognitionGroupID ?? $0.id) && !ids.contains($0.id) }
            for photo in realPhotos {
                if let index = state.pendingPhotos.firstIndex(where: { $0.id == photo.id }) {
                    state.pendingPhotos[index] = photo
                } else { state.pendingPhotos.append(photo) }
            }
        }
        feedback = "这次发现已保存，等待确认"
    }

    func confirmPlantStateSuggestion(archiveID: UUID, photoID: UUID, label: String,
                                    contract: V6PlantStateContract? = V6PlantStateMapping.bundledContract()) throws {
        guard let contract, let archive = current.archives.first(where: { $0.id == archiveID }),
              archive.isBoundToRealPlant, let photo = archive.photos.first(where: { $0.id == photoID }),
              photo.origin == .camera, photo.confirmedState == nil, let analysis = photo.stateAnalysis,
              analysis.photoID == photo.id, analysis.modelVersion == contract.modelVersion,
              analysis.suggestedLabels.contains(label),
              let plant = archive.species.flatMap(content.plant), plant.modelIDs.contains(analysis.speciesID),
              archive.recognition.map({ $0.species.speciesId == analysis.speciesID }) ?? (plant.modelIDs.count == 1),
              let stageID = contract.stageMappings[analysis.speciesID]?[label],
              plant.twinStages?.contains(where: { $0.id == stageID && $0.referenceOnly != true }) == true else {
            throw V6GardenCommandError.objectMissing
        }
        try edit(presentsReward: false) { state in
            guard let a = state.archives.firstIndex(where: { $0.id == archiveID }),
                  let p = state.archives[a].photos.firstIndex(where: { $0.id == photoID }) else { throw V6GardenCommandError.objectMissing }
            state.archives[a].photos[p].observedStageID = stageID
        }
    }

    func analyzePlantStates(_ photos: [V6ObservationPhoto], speciesID: String,
                            scope: V6PlantPhotoScope = .unknown,
                            analyzer: (any V6PlantStateRecognizing)? = nil,
                            mappingContract: V6PlantStateContract? = V6PlantStateMapping.bundledContract()) async throws -> [V6ObservationPhoto] {
        let context = observationRefreshID
        let analyzer = analyzer ?? V6PlantStateRecognizer.shared
        var annotated: [V6ObservationPhoto] = []
        for photo in photos {
            try Task.checkCancellation()
            var value = photo
            value.stateAnalysis = nil
            value.machineStageIDs = nil
            value.stateComparison = nil
            if photo.origin == .camera, let url = photoURL(photo) {
                let input = V6RecognitionInput(photoID: photo.id, fileURL: url,
                    crop: photo.cropRect?.cgRect ?? CGRect(x: 0, y: 0, width: 1, height: 1))
                do {
                    let result = try await analyzer.analyze(input: input, speciesID: speciesID, scope: scope)
                    guard context == observationRefreshID else { throw CancellationError() }
                    if let result, result.photoID == photo.id, result.speciesID == speciesID,
                       mappingContract.map({ $0.modelVersion == result.modelVersion }) ?? true {
                        value.stateAnalysis = result
                        if let plant = content.plant(speciesID), let mappingContract {
                            value.machineStageIDs = V6PlantStateMapping.stages(result, plant: plant, contract: mappingContract)
                        }
                    }
                } catch is CancellationError { throw CancellationError() }
                catch { value.stateAnalysis = nil; value.machineStageIDs = nil }
            }
            annotated.append(value)
        }
        try Task.checkCancellation()
        return annotated
    }

    func confirmRealPlant(_ result: V6ConfirmedPlant, photos: [V6ObservationPhoto], initialState: V6InitialPlantState? = nil,
                          locationFix: V6PlantLocationFix? = nil, locationHint: String? = nil) throws -> V6RecognitionReceipt {
        let realPhotos = photos.filter { $0.origin != .example }.map { photo in
            var photo = photo
            if photo.origin != .camera || photo.stateAnalysis?.speciesID != result.species.speciesId || photo.stateAnalysis?.photoID != photo.id {
                photo.stateAnalysis = nil; photo.machineStageIDs = nil; photo.stateComparison = nil
            }
            return photo
        }
        guard !realPhotos.isEmpty else { throw V6GardenCommandError.objectMissing }
        if let initialState {
            guard initialState.isValid(for: content.plant(result.species.speciesId)), initialState.speciesID == result.species.speciesId,
                  Set(initialState.photoIDs) == Set(realPhotos.map(\.id)) else { throw V6GardenCommandError.confirmedEvidenceChanged }
        }
        guard locationFix?.isValid != false else { throw V6GardenCommandError.objectMissing }
        let photoIDs = Set(realPhotos.map(\.id))
        let existingArchives = current.archives.filter { archive in archive.photos.contains { photoIDs.contains($0.id) } }
        if let archive = existingArchives.first {
            guard existingArchives.count == 1, archive.recognition == result,
                  realPhotos.allSatisfy({ photo in archive.photos.contains {
                      $0.id == photo.id && $0.origin == photo.origin && $0.cropRect == photo.cropRect && $0.imagePath == photo.imagePath
                  } }) else { throw V6GardenCommandError.confirmedEvidenceChanged }
            return .init(archiveID: archive.id, rewardedSeed: nil)
        }
        let species = content.plant(result.species.speciesId)
        let kind = V6DesignedSpecies.gardenKind(for: result.species.speciesId)
        var receipt: V6RecognitionReceipt?
        let isFirstRealSpecies = !current.archives.contains {
            $0.isBoundToRealPlant && ($0.recognition?.species.speciesId == result.species.speciesId ||
                (kind != nil && $0.species == kind?.rawValue))
        }
        try edit(rewardTitle: isFirstRealSpecies ? "认识新的植物" : "记录新的植物发现", rewardSource: "保存植物档案") { state in
            // A new photo group is a new observed specimen, even when its species matches an example or another archive.
            let archiveIndex = state.archives.count
            state.archives.append(.init(species: species?.id ?? result.species.speciesId, nickname: "我的\(result.species.chineseName)",
                                        isExample: false, isBoundToRealPlant: true, photos: realPhotos))
            state.archives[archiveIndex].recognition = result
            if let initialState {
                state.archives[archiveIndex].initialStateHistory = [initialState]
                let name = initialState.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { state.archives[archiveIndex].nickname = String(name.prefix(40)) }
            }
            state.archives[archiveIndex].locationFix = locationFix
            let location = (locationHint ?? locationFix?.address ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            state.archives[archiveIndex].locationHint = location.isEmpty ? nil : String(location.prefix(120))
            if let city = locationFix?.city {
                state.archives[archiveIndex].observationCity = city
                state.archives[archiveIndex].observationCityInferred = false
                state.archives[archiveIndex].observationLocationInitialized = true
            }
            let ids = Set(realPhotos.map(\.id))
            let groups = Set(realPhotos.map { $0.recognitionGroupID ?? $0.id })
            state.pendingPhotos.removeAll { ids.contains($0.id) || groups.contains($0.recognitionGroupID ?? $0.id) }
            let rewardsGinkgo = kind == .ginkgo && !state.didRewardFirstRealGinkgo
            let rewardedSeed = rewardsGinkgo || (kind != .ginkgo && isFirstRealSpecies) ? kind : nil
            if let rewardedSeed { state.inventory[rewardedSeed, default: 0] += 1 }
            if kind == .ginkgo { state.didRewardFirstRealGinkgo = true }
            if isFirstRealSpecies {
                let exploredGinkgo = kind == .ginkgo && state.didCompleteGinkgoExample
                if exploredGinkgo {
                    Self.award(10, experience: 10, event: "specimen:\(state.archives[archiveIndex].id)", in: &state)
                } else {
                    Self.award(30, experience: 30, event: "species:\(result.species.speciesId)", in: &state)
                }
            } else {
                Self.award(10, experience: 10, event: "specimen:\(state.archives[archiveIndex].id)", in: &state)
            }
            if mode.persistsProgress { Self.unlockBadge("album-01", in: &state) }
            receipt = .init(archiveID: state.archives[archiveIndex].id, rewardedSeed: rewardedSeed)
        }
        guard let receipt else { throw V6GardenCommandError.objectMissing }
        feedback = "\(result.species.chineseName)已记入档案"
        return receipt
    }

    func updatePlantArchive(id: UUID, name: String, locationHint: String) throws {
        try edit { state in
            guard let index = state.archives.firstIndex(where: { $0.id == id }) else { throw V6GardenCommandError.objectMissing }
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let location = locationHint.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty { state.archives[index].nickname = String(name.prefix(40)) }
            state.archives[index].locationHint = location.isEmpty ? nil : String(location.prefix(120))
        }
    }

    func setPlantLocation(archiveID: UUID, fix: V6PlantLocationFix, locationHint: String? = nil) throws {
        guard fix.isValid else { throw V6GardenCommandError.objectMissing }
        try edit(presentsReward: false) { state in
            guard let index = state.archives.firstIndex(where: { $0.id == archiveID && $0.isBoundToRealPlant }) else { throw V6GardenCommandError.objectMissing }
            state.archives[index].locationFix = fix
            state.archives[index].locationHint = String((locationHint ?? fix.address).prefix(120))
            if let city = fix.city {
                state.archives[index].observationCity = city
                state.archives[index].observationCityInferred = false
                state.archives[index].observationLocationInitialized = true
            }
        }
    }

    func initialStateDraft(result: V6ConfirmedPlant, photos: [V6ObservationPhoto]) -> V6InitialPlantState {
        let plant = content.plant(result.species.speciesId)
        let seasonal = plant.map { seasonalTwinStages(species: $0.id, city: current.city).map(\.stageID) } ?? []
        return .draft(result: result, photos: photos, plant: plant, seasonalIDs: seasonal)
    }

    @discardableResult
    func confirmRealGinkgo(_ photo: V6ObservationPhoto) -> Bool {
        guard photo.origin != .example else { return false }
        if current.archives.contains(where: { $0.photos.contains { $0.id == photo.id } }) { return true }
        let saved = editWithoutThrow(rewardTitle: current.didRewardFirstRealGinkgo ? "记录新的植物发现" : "认识新的植物", rewardSource: "保存植物档案") { state in
            state.pendingPhotos.removeAll { $0.id == photo.id || $0.imagePath == photo.imagePath }
            if let index = state.archives.firstIndex(where: { $0.species == "ginkgo" && $0.isExample }) {
                if !state.archives[index].photos.contains(where: { $0.id == photo.id || $0.imagePath == photo.imagePath }) {
                    state.archives[index].photos.append(photo)
                }
                state.archives[index].isBoundToRealPlant = true
                if state.archives[index].locationHint?.hasPrefix("示例位置") == true {
                    state.archives[index].locationHint = nil
                }
                if state.archives[index].nickname == "银杏示例" {
                    state.archives[index].nickname = "我的银杏"
                }
            } else {
                state.archives.append(V6PlantArchive(
                    species: "ginkgo", nickname: "我的银杏", isExample: false,
                    isBoundToRealPlant: true, photos: [photo]
                ))
            }
            if !state.didRewardFirstRealGinkgo {
                state.didRewardFirstRealGinkgo = true
                state.inventory[.ginkgo, default: 0] += 1
                if state.didCompleteGinkgoExample {
                    Self.award(10, experience: 10, event: "real-ginkgo", in: &state)
                } else {
                    Self.award(30, experience: 30, event: "real-ginkgo", in: &state)
                }
            }
            if mode.persistsProgress {
                Self.unlockBadge("album-01", in: &state)
            }
        }
        if saved { feedback = "真实银杏已记入档案" }
        return saved
    }

    func updateGinkgoArchive(name: String, locationHint: String) throws {
        try edit { state in
            guard let index = state.archives.firstIndex(where: { $0.species == "ginkgo" }) else {
                throw V6GardenCommandError.objectMissing
            }
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let location = locationHint.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty { state.archives[index].nickname = String(name.prefix(40)) }
            state.archives[index].locationHint = location.isEmpty ? nil : String(location.prefix(120))
        }
    }

    func renameGinkgoArchive(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        editWithoutThrow { state in
            guard let index = state.archives.firstIndex(where: { $0.species == "ginkgo" }) else { return }
            state.archives[index].nickname = trimmed
        }
    }

    func setGinkgoLocationHint(_ hint: String) {
        let trimmed = hint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        editWithoutThrow { state in
            guard let index = state.archives.firstIndex(where: { $0.species == "ginkgo" }) else { return }
            state.archives[index].locationHint = trimmed
        }
    }

    @discardableResult
    func setProfile(name: String, city: String) -> Bool {
        if cloudUserID != nil && mode == .formal {
            let trimmed = name.trimmingCharacters(in:.whitespacesAndNewlines)
            do {
                // A city choice updates the profile, not the garden revision.
                // Otherwise it consumes revision zero before the import choice.
                try queueCloudProfile(name:trimmed.isEmpty ? current.displayName : trimmed,
                                      city:city.trimmingCharacters(in:.whitespacesAndNewlines),preset:nil)
                onCloudWrite?()
                return true
            } catch { feedback = "资料保存失败：\(error.localizedDescription)";return false }
        }
        let saved = editWithoutThrow { state in
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { state.displayName = trimmed }
            state.city = city.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if saved && mode == .formal { onCloudProfileChange?(current.displayName,current.city) }
        return saved
    }

    func renameGarden(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        editWithoutThrow { $0.gardenName = String(trimmed.prefix(16)) }
        feedback = "花园名称已更新"
    }

    func acknowledgeFirstDigGuide() {
        editWithoutThrow { $0.didShowFirstDigGuide = true }
    }

    var needsOpeningCity: Bool {
        current.city.isEmpty
    }

    var firstGardenGuideStep: V6FirstGardenGuideStep? {
        guard mode.persistsProgress, current.didCompleteFirstGardenGuide != true else { return nil }
        // Existing gardeners who already watered a plant do not restart onboarding.
        if current.didCompleteFirstGardenGuide == nil, current.earnedBadgeIDs.contains("album-09") { return nil }
        guard current.didCompleteGinkgoExample else { return .explore }
        if current.earnedBadgeIDs.contains("album-09") {
            if current.didPlaceFirstGardenFurniture != true { return .decorate }
            return current.didMoveFirstGardenFurniture == true ? nil : .moveFurniture
        }
        if current.objects.contains(where: { $0.kind == .ginkgo }) { return .water }
        return hasPlantableGinkgoPlot ? .plant : .dig
    }

    var needsGardenWrapUp: Bool {
        mode.persistsProgress && current.didCompleteFirstGardenGuide == true &&
            current.didMoveFirstGardenFurniture == true && current.didAcknowledgeGardenWrapUp != true
    }

    @discardableResult
    func acknowledgeGardenWrapUp() -> Bool {
        guard needsGardenWrapUp else { return true }
        do {
            try edit(presentsReward: false) { $0.didAcknowledgeGardenWrapUp = true }
            return true
        } catch { feedback = error.localizedDescription; return false }
    }

    func prepareFirstGardenGuide() {
        // Recover older saves that moved the stool before their tutorial was marked complete.
        let needsCompletion = mode.persistsProgress && current.didCompleteFirstGardenGuide == false &&
            current.didPlaceFirstGardenFurniture == true && current.didMoveFirstGardenFurniture == true
        let step = firstGardenGuideStep
        let needsGift = step == .decorate && current.didReceiveFirstGardenFurniture != true
        guard needsCompletion || needsGift || (step != nil && current.didCompleteFirstGardenGuide == nil) else { return }
        editWithoutThrow { state in
            state.didCompleteFirstGardenGuide = needsCompletion
            if needsGift {
                state.didReceiveFirstGardenFurniture = true
                state.inventory[.stool, default: 0] += 1
            }
        }
    }

    var needsFirstDigGuide: Bool {
        current.didCompleteGinkgoExample && current.didShowFirstDigGuide != true
            && current.inventory[.ginkgo, default: 0] > 0
    }

    var hasPlantableGinkgoPlot: Bool {
        V6GardenLayout.orderedCells.contains { canPlace(.ginkgo, at: $0) }
    }

    /// Prototype session only: no credentials, server identity or authentication token.
    func completeLocalSignIn(name: String) {
        let account = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !account.isEmpty else { return }
        signedInAccount = String(account.prefix(120))
        defaults.set(signedInAccount, forKey: Self.sessionKey)
        feedback = "已进入正式花园"
    }

    func signOut() {
        signedInAccount = nil
        defaults.removeObject(forKey: Self.sessionKey)
    }

    func inviteFriend(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        editWithoutThrow { state in
            if !state.invitedFriendNames.contains(trimmed) { state.invitedFriendNames.append(trimmed) }
        }
    }

    func setGardenPublic(_ enabled: Bool) {
        editWithoutThrow { $0.isGardenPublic = enabled }
    }

    func toggleFriendGardenLike() {
        editWithoutThrow { $0.likedFriendGarden.toggle() }
    }

    func reportFriendGarden(_ reason: String) {
        editWithoutThrow { $0.friendGardenReport = reason }
    }

    func clearFriendGardenReport() {
        editWithoutThrow { $0.friendGardenReport = nil }
    }

    private func edit<Result>(rewardTitle: String = "探索有收获", rewardSource: String = "完成任务",
                              presentsReward: Bool = true,
                              _ change: (inout V6ExperienceSnapshot) throws -> Result) throws -> Result {
        if mode == .formal && cloudUserID != nil && formal.cloudPendingDataResetID != nil {
            throw V6CloudError.message("请先在账号与隐私中确认上次清除结果，再记录新的进度。")
        }
        let previous = current
        var next = previous
        let result = try change(&next)
        V6TaskProgress.reconcile(&next, mode: mode, catalog: content,
                                 now: wallClock().addingTimeInterval(isCompetition ? next.competitionTimeOffset ?? 0 : 0), weather: observationWeather)
        let badges = Self.creditNewBadges(from: previous, in: &next)
        if presentsReward || !badges.isEmpty, var receipt = rewardReceipt(from: previous, to: next, badges: badges, title: rewardTitle, source: rewardSource) {
            let changedTasks = (next.taskInstances ?? []).filter { task in
                let old = previous.taskInstances?.first { $0.id == task.id }
                return (task.adjustedAt != nil && old?.adjustedAt == nil) || (task.virtualFinding != nil && old?.virtualFinding == nil)
            }
            receipt.taskIDs = changedTasks.map(\.id)
            receipt.environmentEventID = changedTasks.first(where: { $0.definition.template == .environmentAdjustment })?.id
            receipt.knowledge = changedTasks.first(where: { $0.definition.template == .environmentAdjustment })?.definition.knowledge
            receipt.companionExplanation = changedTasks.first(where: { $0.definition.template == .observation })?.definition.companionExplanation
            var receipts = next.pendingRewardReceipts ?? []; receipts.append(receipt); next.pendingRewardReceipts = receipts
        }
        if cloudUserID != nil && mode == .formal {
            let gardenChanged = next.objects != previous.objects || next.dugCells != previous.dugCells || next.pavedCells != previous.pavedCells
                || next.harvestMaterials != previous.harvestMaterials || next.merchantRedemption != previous.merchantRedemption
            if ["浇水", "施肥", "收获果实", "行商兑换"].contains(rewardSource) && cloudIsOnline?() != true {
                throw V6CloudError.message("照料、收获和行商兑换需要联网确认；花园布置与观察记录可以离线保存。")
            }
            var delta: [String:Int] = [:]
            for kind in Set(previous.inventory.keys).union(next.inventory.keys) {
                let amount = next.inventory[kind,default:0] - previous.inventory[kind,default:0]
                if amount != 0 { delta[kind.rawValue] = amount }
            }
            let baseline = try cloudEncoded(previous), proposal = try cloudEncoded(next)
            let key = rewardSource == "自然成长" && delta.isEmpty ? "growth" : try V6CloudSync.coalescingKey(before: baseline, after: proposal, inventoryDelta: delta)
            var write = V6CloudPendingWrite(snapshot: proposal, reason: rewardSource, inventoryDelta: delta, objectsChanged: gardenChanged,
                                           baseSnapshot: baseline, coalescingKey: key)
            var queue = previous.cloudPendingWrites ?? []
            if let key, let last = queue.last, last.coalescingKey == key, last.preparedBody == nil {
                write = V6CloudPendingWrite(id: last.id, snapshot: proposal, reason: rewardSource, inventoryDelta: delta,
                                           objectsChanged: last.objectsChanged || gardenChanged,
                                           baseSnapshot: last.baseSnapshot, coalescingKey: key)
                queue.removeLast()
            }
            next.cloudPendingWrites = queue + [write]
            next.cloudConfirmedSnapshot = try previous.cloudConfirmedSnapshot ?? cloudEncoded(previous)
            try commit(next); onCloudWrite?()
        } else { try commit(next) }
        return result
    }

    @discardableResult
    private func editWithoutThrow(rewardTitle: String = "探索有收获", rewardSource: String = "完成任务",
                                  _ change: (inout V6ExperienceSnapshot) -> Void) -> Bool {
        do { try edit(rewardTitle: rewardTitle, rewardSource: rewardSource, change); return true }
        catch { feedback = "花园保存失败：\(error.localizedDescription)"; return false }
    }

    private func rewardReceipt(from previous: V6ExperienceSnapshot, to next: V6ExperienceSnapshot,
                               badges: [String], title: String, source: String) -> V6RewardReceipt? {
        let badgePoints = badges.count * 30
        let badgeExperience = badges.count * 5
        let stageDescriptions: [(String, String, Int)] = [
            (":sprout", "首次萌发", 10),
            (":sapling", "首次进入幼苗阶段", 15),
            (":mature", "首次长成成株", 20)
        ]
        let newEvents = (next.experienceEvents ?? []).subtracting(previous.experienceEvents ?? [])
        let growthLines = newEvents.filter { $0.hasPrefix("growth:") }.sorted().compactMap { event -> V6RewardLine? in
            guard let stage = stageDescriptions.first(where: { event.hasSuffix($0.0) }) else { return nil }
            return .init(title: stage.1, points: 0, experience: stage.2)
        }
        let growthExperience = growthLines.reduce(0) { $0 + $1.experience }
        let basePoints = max(0, next.points - previous.points - badgePoints)
        let baseExperience = max(0, next.totalExperience - previous.totalExperience - badgeExperience - growthExperience)
        var lines: [V6RewardLine] = []
        if basePoints > 0 || baseExperience > 0 {
            lines.append(.init(title: source, points: basePoints, experience: baseExperience))
        }
        lines.append(contentsOf: growthLines)
        for badge in badges {
            lines.append(.init(title: badge == "album-33" ? "获得欢迎徽章" : "获得新徽章",
                               points: 30, experience: 5))
        }
        guard !lines.isEmpty else { return nil }
        return .init(title: title, lines: lines, level: next.level > previous.level ? next.level : nil, badgeIDs: badges)
    }

    private static func creditNewBadges(from previous: V6ExperienceSnapshot,
                                        in snapshot: inout V6ExperienceSnapshot) -> [String] {
        let badges = snapshot.earnedBadgeIDs.subtracting(previous.earnedBadgeIDs).sorted()
        for badge in badges {
            snapshot.points += 30
            awardExperience(5, event: "badge:\(badge)", in: &snapshot)
        }
        return badges
    }

    private func commit(_ value: V6ExperienceSnapshot) throws {
        var snapshot = value
        if mode.persistsProgress { V6GardenLayout.migrate(&snapshot) }
        if isCompetition {
            if let competitionLoadError { throw V6ContentError.invalid(competitionLoadError) }
            try writeCompetition(snapshot)
            competition = snapshot
        } else if isDemoTwo {
            demoTwo = snapshot
        } else if isDemo {
            demo = snapshot
        } else {
            if let saveLoadError { throw V6ContentError.invalid(saveLoadError) }
            try FileManager.default.createDirectory(at: saveURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try JSONEncoder().encode(snapshot).write(to: saveURL, options: .atomic)
            formal = snapshot
        }
        pendingRewards = snapshot.pendingRewardReceipts ?? []
    }

    private static func isInside(_ cell: V6GardenCell) -> Bool {
        V6ExperienceSnapshot.isValid(cell)
    }

    private static func unlockBadge(_ id: String, in snapshot: inout V6ExperienceSnapshot) {
        guard snapshot.earnedBadgeIDs.insert(id).inserted else { return }
        snapshot.earnedBadgeDates[id] = .now
    }

    private static func unlockGrowthBadges(for object: V6GardenObject, in snapshot: inout V6ExperienceSnapshot) {
        guard object.kind.isPlant else { return }
        if object.growth >= 15 { unlockBadge("album-06", in: &snapshot) }
        if object.growth >= 100 {
            unlockBadge("album-19", in: &snapshot)
            unlockBadge("album-24", in: &snapshot)
        }
    }

    private static func unlockDecorationBadgeIfNeeded(in snapshot: inout V6ExperienceSnapshot) {
        let kinds = Set(snapshot.objects.filter { !$0.kind.isPlant }.map(\.kind))
        if kinds.count >= 3 { unlockBadge("album-32", in: &snapshot) }
    }

    private static func awardExperience(_ amount: Int, event: String, in snapshot: inout V6ExperienceSnapshot) {
        var events = snapshot.experienceEvents ?? []
        guard events.insert(event).inserted else { return }
        snapshot.experienceEvents = events
        let previousLevel = snapshot.level
        let experience = (snapshot.experience ?? V6ProgressionPolicy.minimumExperience(for: previousLevel)) + amount
        snapshot.experience = experience
        snapshot.level = max(previousLevel, V6ProgressionPolicy.level(for: experience))
        grantBirdShopUnlockIfNeeded(in: &snapshot)
    }

    private static func grantBirdShopUnlockIfNeeded(in snapshot: inout V6ExperienceSnapshot) {
        guard snapshot.level >= V6ProgressionPolicy.birdShopUnlockLevel else { return }
        var events = snapshot.experienceEvents ?? []
        guard events.insert(V6ProgressionPolicy.birdShopUnlockEvent).inserted else { return }
        let alreadyReceived = snapshot.didAcknowledgeBirdUnlock == true || snapshot.didCompleteBirdShopGuide == true
            || snapshot.objects.contains { $0.kind == .birdStation } || snapshot.inventory[.birdStation, default: 0] > 0
        if !alreadyReceived { snapshot.inventory[.birdStation, default: 0] += 1 }
        snapshot.experienceEvents = events
    }

    private static func award(_ points: Int, experience: Int, event: String,
                              in snapshot: inout V6ExperienceSnapshot) {
        var events = snapshot.experienceEvents ?? []
        guard events.insert(event).inserted else { return }
        snapshot.experienceEvents = events
        snapshot.points += points
        if experience > 0 {
            // Experience uses a distinct key so the point claim above stays atomic.
            awardExperience(experience, event: "xp:\(event)", in: &snapshot)
        }
    }

    private static func rewardCareAndGrowth(for object: V6GardenObject, previousGrowth: Int,
                                             now: Date, fertilize: Bool,
                                             in snapshot: inout V6ExperienceSnapshot) {
        let sameDay = Calendar.current.isDate(snapshot.careRewardDay ?? .distantPast, inSameDayAs: now)
        let earned = sameDay ? snapshot.careRewardPoints ?? 0 : 0
        if earned < V6ProgressionPolicy.dailyCarePointLimit {
            snapshot.careRewardDay = Calendar.current.startOfDay(for: now)
            snapshot.careRewardPoints = earned + 2
            award(2, experience: 0, event: "care:\(object.id):\(UUID())", in: &snapshot)
        }
        rewardGrowthStages(for: object, previousGrowth: previousGrowth, in: &snapshot)
    }

    private static func rewardGrowthStages(for object: V6GardenObject, previousGrowth: Int,
                                            in snapshot: inout V6ExperienceSnapshot) {
        guard object.kind.isPlant else { return }
        for (threshold, xp, stage) in [(15, 10, "sprout"), (40, 15, "sapling"), (80, 20, "mature")] {
            if previousGrowth < threshold && object.growth >= threshold {
                award(0, experience: xp, event: "growth:\(object.kind.rawValue):\(stage)", in: &snapshot)
            }
        }
    }

    private static func validatePlacement(_ object: V6GardenObject,
                                          in snapshot: V6ExperienceSnapshot,
                                          ignoring ignoredID: UUID? = nil, preparesTransplantSoil: Bool = false) throws {
        guard object.kind.isKnown && (!object.kind.isPlant || object.kind.canPlant) else { throw V6GardenCommandError.seedLocked }
        guard object.occupiedCells.allSatisfy(isInside) else { throw V6GardenCommandError.outOfBounds }
        if !(snapshot.blockedWaterCells ?? []).isDisjoint(with: object.occupiedCells) {
            throw V6GardenCommandError.landUnavailable
        }
        let occupied = Set(snapshot.objects.filter { $0.id != ignoredID }.flatMap(\.occupiedCells))
        guard occupied.isDisjoint(with: object.occupiedCells) else { throw V6GardenCommandError.occupied }
        if object.kind.isPlant && !preparesTransplantSoil {
            guard object.occupiedCells.isSubset(of: snapshot.dugCells) else {
                throw V6GardenCommandError.landUnavailable
            }
        } else if !object.kind.isPlant {
            guard object.occupiedCells.isDisjoint(with: snapshot.dugCells) else {
                throw V6GardenCommandError.landUnavailable
            }
        }
    }
}
