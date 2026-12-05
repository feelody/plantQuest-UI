import Foundation
import PlantQuestContracts

/// The badge catalog is owned by this module. Its internal rule types are not
/// shared with sibling feature packages; cross-module reads use contract DTOs.
public struct BadgeCatalog: Sendable {
    let version: Int
    let definitions: [BadgeDefinition]

    init(version: Int, definitions: [BadgeDefinition]) {
        precondition(version > 0)
        precondition(!definitions.isEmpty)
        precondition(Set(definitions.map(\.id)).count == definitions.count)
        self.version = version
        self.definitions = definitions
    }

    public static let standard = Self(
        version: 2,
        definitions: page23Definitions
            + knowledgeExpertDefinitions
            + supportedMilestoneDefinitions
            + pendingV2MilestoneDefinitions
            + classicDefinitions
    )

    public func collectionItems(unlockedIDs: Set<String>) -> [BadgeCollectionItemSnapshot] {
        collectionItems(unlockedAtByID: Dictionary(uniqueKeysWithValues: unlockedIDs.map { ($0, Date.now) }))
    }

    public func collectionItems(unlockedAtByID: [String: Date]) -> [BadgeCollectionItemSnapshot] {
        definitions.map { definition in
            let unlockedAt = unlockedAtByID[definition.id.rawValue]
            let unlocked = unlockedAt != nil
            let category: BadgeCollectionCategory
            if definition.origin == .page23 { category = .album }
            else if definition.origin == .classic { category = .classic }
            else { category = definition.system == .knowledgeExpert ? .knowledgeExpert : .milestone }
            let availability: BadgeCollectionAvailability
            if case .pendingContract = definition.rule { availability = .awaitingEventContract }
            else { availability = .active }
            return BadgeCollectionItemSnapshot(
                badgeID: definition.id,
                displayName: definition.displayName,
                summary: definition.summary,
                artworkKey: definition.artworkKey,
                category: category,
                availability: availability,
                currentValue: unlocked ? definition.targetValue : 0,
                targetValue: definition.targetValue,
                unlockedAt: unlockedAt
            )
        }
    }
}

enum BadgeSystem: String, Codable, Hashable, Sendable {
    case knowledgeExpert
    case milestone
}

enum BadgeOrigin: String, Codable, Hashable, Sendable {
    case page23
    case v2
    case classic
}

struct BadgeDefinition: Hashable, Sendable {
    let id: BadgeID
    let displayName: String
    let summary: String
    let artworkKey: String?
    let system: BadgeSystem
    let origin: BadgeOrigin
    let targetValue: Int
    let rule: BadgeRule

    init(
        id: BadgeID,
        displayName: String,
        summary: String,
        artworkKey: String? = nil,
        system: BadgeSystem,
        origin: BadgeOrigin = .v2,
        targetValue: Int,
        rule: BadgeRule
    ) {
        precondition(targetValue > 0)
        self.id = id
        self.displayName = displayName
        self.summary = summary
        self.artworkKey = artworkKey
        self.system = system
        self.origin = origin
        self.targetValue = targetValue
        self.rule = rule
    }
}

enum BadgeRule: Hashable, Sendable {
    case knowledgeUnits(eligibleUnitIDs: Set<KnowledgeUnitID>?)
    case distinctPlants
    case gardenPlacements
    case gardenCultivations
    case levelReached
    case growthStageReached(Int)
    case firstPlantRevisit

    /// The definition is preserved, but Contracts 0.1 has no source event for
    /// it. It must remain locked until the contract request is accepted.
    case pendingContract
}

private extension BadgeCatalog {
    static let page23Definitions: [BadgeDefinition] = [
        album(1, "第一位朋友", "完成首株真实植物的有效识别并保存档案"),
        album(2, "叶片小侦探", "在真实观察中记录一片叶的形状或叶脉"),
        album(3, "花园开拓者", "在花园种下第一颗种子", rule: .gardenPlacements),
        album(4, "植物通信员", "读完第一封植物来信"),
        album(5, "观察回访者", "对同一株真实植物完成首次有效现场回访", rule: .firstPlantRevisit),
        album(6, "种子守护员", "见证自己种下的植物首次萌发", rule: .growthStageReached(2)),
        album(7, "新叶发现者", "记录一次花园植物长出新叶的事件"),
        album(8, "观察记录员", "完成一次有部位和描述的有效真实观察"),
        album(9, "悉心照料者", "在花园首次为植物浇水"),
        album(10, "变化对照者", "同一株真实植物在不同日期留下同一部位照片"),
        album(11, "花期记录员", "在真实档案中记录一株植物的开花状态"),
        album(12, "果实收集者", "在花园中首次收集一批果实"),
        album(13, "叶色观察者", "记录植物叶片颜色的变化"),
        album(14, "光照小帮手", "为植物选择适合的光照位置"),
        album(15, "水分小管家", "为植物选择适合的水分环境"),
        album(16, "生境搭配师", "正确安排三种植物的生长环境"),
        album(17, "图鉴发现者", "解锁五种植物图鉴"),
        album(18, "证据记录员", "完成三次附有依据的观察记录"),
        album(19, "成熟见证者", "见证花园植物首次成熟"),
        album(20, "花园扩建员", "首次解锁花园扩建资格"),
        album(21, "访园客", "首次参观好友的公开花园"),
        album(22, "应邀观察者", "接受邀请并完成一次植物观察"),
        album(23, "花果记录者", "记录同一株植物的开花与结果"),
        album(24, "成长同行者", "见证植物完成四个成长阶段", rule: .growthStageReached(4), target: 4),
        album(25, "银杏寻踪者", "认出银杏并记录扇形叶特征"),
        album(26, "第二位朋友", "完成第二株真实植物的有效识别并保存档案"),
        album(27, "果实观察者", "在真实观察中记录植物的果实特征"),
        album(28, "多样花园", "在花园种下不同种类的植物", target: 5),
        album(29, "持续观察者", "对同一株植物在不同日期回访四次", target: 4),
        album(30, "知识探索者", "完成五次正确的植物习性判断", target: 5),
        album(31, "跨季回访者", "同一株植物跨季完成两次观察", target: 2),
        album(32, "花园整理师", "在花园中摆放三件不同装饰", target: 3),
        album(33, "欢迎加入探植记", "完成首次银杏探索示例"),
    ]

    static func album(
        _ number: Int,
        _ name: String,
        _ condition: String,
        rule: BadgeRule = .pendingContract,
        target: Int = 1
    ) -> BadgeDefinition {
        BadgeDefinition(
            id: BadgeID(rawValue: String(format: "album-%02d", number))!,
            displayName: name,
            summary: condition,
            artworkKey: String(format: "V6Badge%02d", number),
            system: .milestone,
            origin: .page23,
            targetValue: target,
            rule: rule
        )
    }

    static let leafKnowledgeUnitIDs = knowledgeUnitIDs([
        "ginkgo.leaf",
        "chinese-elm.leaf",
        "plane-tree.leaf",
        "camphor.leaf",
        "osmanthus.leaf",
    ])

    static let evergreenKnowledgeUnitIDs = knowledgeUnitIDs([
        "camphor.leaf",
        "osmanthus.leaf",
        "privet.leaf",
    ])

    static let knowledgeExpertDefinitions: [BadgeDefinition] = [
        definition(
            "leaf-expert",
            "叶片达人",
            "掌握 5 种植物的叶片知识。",
            artworkKey: "leaf.fill",
            system: .knowledgeExpert,
            target: 5,
            rule: .knowledgeUnits(eligibleUnitIDs: leafKnowledgeUnitIDs)
        ),
        definition(
            "evergreen-expert",
            "常绿植物达人",
            "掌握 3 种常绿植物的叶片知识。",
            artworkKey: "tree.fill",
            system: .knowledgeExpert,
            target: 3,
            rule: .knowledgeUnits(eligibleUnitIDs: evergreenKnowledgeUnitIDs)
        ),
    ]

    static let supportedMilestoneDefinitions: [BadgeDefinition] = [
        definition(
            "first-codex-unlock",
            "图鉴初启",
            "第一次解锁图鉴知识。",
            artworkKey: "book.closed.fill",
            system: .milestone,
            target: 1,
            rule: .knowledgeUnits(eligibleUnitIDs: nil)
        ),
        definition(
            "knowledge-collector-10",
            "知识拾光者",
            "累计解锁 10 个不同知识部分。",
            artworkKey: "sparkles",
            system: .milestone,
            target: 10,
            rule: .knowledgeUnits(eligibleUnitIDs: nil)
        ),
        definition(
            "plant-friend-5",
            "五株相识",
            "通过已验证知识认识 5 种不同植物。",
            artworkKey: "leaf.circle.fill",
            system: .milestone,
            target: 5,
            rule: .distinctPlants
        ),
        definition(
            "first-garden-plant",
            "第一株新芽",
            "第一次在记忆花园种下植物。",
            artworkKey: "sprout.fill",
            system: .milestone,
            target: 1,
            rule: .gardenPlacements
        ),
        definition(
            "first-garden-cultivation",
            "悉心培育",
            "第一次让花园植物继续成长。",
            artworkKey: "drop.fill",
            system: .milestone,
            target: 1,
            rule: .gardenCultivations
        ),
        definition(
            "level-two",
            "成长新阶",
            "第一次提升到 2 级。",
            artworkKey: "arrow.up.circle.fill",
            system: .milestone,
            target: 2,
            rule: .levelReached
        ),
    ]

    static let pendingV2MilestoneDefinitions: [BadgeDefinition] = [
        pendingDefinition("first-valid-discovery", "有效发现", "第一次形成有效植物发现。", "viewfinder"),
        pendingDefinition("first-b-module", "每日新发现", "第一次完成 B 模块探索。", "sun.max.fill"),
        pendingDefinition("first-campus-c-task", "校园任务初成", "第一次完成校园 C 任务。", "checkmark.seal.fill"),
        pendingDefinition("first-knowledge-import", "知识入册", "第一次完成知识导入。", "square.and.arrow.down.fill"),
        pendingDefinition("first-review-correction", "复习修正", "第一次在复习中根据新证据修正判断。", "arrow.triangle.2.circlepath"),
        pendingDefinition("first-revisit", "再次相遇", "第一次复访同一株植物。", "arrow.clockwise"),
        pendingDefinition("first-time-ghost", "时间留影", "第一次保存时间幽灵比较结果。", "clock.arrow.2.circlepath"),
        pendingDefinition("expression-explorer", "表达探索家", "完成多种表达媒介的探索。", "text.bubble.fill"),
    ]

    static let classicDefinitions: [BadgeDefinition] = [
        classicDefinition("first-evidence", "第一份证据", "认真收集第一条现场观察，而不是直接猜答案。", "camera.macro", 1),
        classicDefinition("leaf-detective", "叶片侦探", "完成“叶缘失踪案”，形成第一条完整证据链。", "leaf.fill", 1),
        classicDefinition("control-observer", "对照观察", "不只观察异常对象，还找到一片完整叶作为对照。", "square.on.square", 1),
        classicDefinition("season-keeper", "季节记录者", "重访同一株植物，记录它在不同时间的变化。", "calendar.badge.clock", 1),
        classicDefinition("detail-finder", "细节发现者", "累计收集 12 条有效证据，练习从细节建立判断。", "eye.fill", 12),
        classicDefinition("first-walk", "走近自然", "第一次把手机带到植物身边，留下自己的观察记录。", "figure.walk", 1),
        classicDefinition("evidence-chain", "证据连线", "把零散的叶形、叶缘和叶脉观察连成一条证据链。", "link", 4),
        classicDefinition("returning-witness", "回到原地", "再次走到同一株植物身边，看看它有没有新的变化。", "arrow.clockwise", 3),
        classicDefinition("case-starter", "接下第一案", "完成第一份调查档案，把观察变成可以回看的故事。", "flag.fill", 1),
        classicDefinition("case-collector", "校园线索网", "完成 5 份调查档案，逐渐熟悉校园里的植物线索。", "point.3.connected.trianglepath.dotted", 5),
        classicDefinition("feature-learner", "特征记忆家", "累计记录 8 条有效证据，把观察方法真正记在手账里。", "brain.head.profile", 8),
        classicDefinition("campus-naturalist", "校园博物家", "完成 3 个案件并解锁 8 种校园植物档案。", "books.vertical.fill", 8),
    ]

    static func definition(
        _ rawID: String,
        _ displayName: String,
        _ summary: String,
        artworkKey: String,
        system: BadgeSystem,
        target: Int,
        rule: BadgeRule
    ) -> BadgeDefinition {
        BadgeDefinition(
            id: BadgeID(rawValue: rawID)!,
            displayName: displayName,
            summary: summary,
            artworkKey: artworkKey,
            system: system,
            targetValue: target,
            rule: rule
        )
    }

    static func pendingDefinition(
        _ rawID: String,
        _ displayName: String,
        _ summary: String,
        _ artworkKey: String
    ) -> BadgeDefinition {
        definition(
            rawID,
            displayName,
            summary,
            artworkKey: artworkKey,
            system: .milestone,
            target: 1,
            rule: .pendingContract
        )
    }

    static func classicDefinition(
        _ rawID: String,
        _ displayName: String,
        _ summary: String,
        _ artworkKey: String,
        _ target: Int
    ) -> BadgeDefinition {
        BadgeDefinition(
            id: BadgeID(rawValue: rawID)!,
            displayName: displayName,
            summary: summary,
            artworkKey: artworkKey,
            system: .milestone,
            origin: .classic,
            targetValue: target,
            rule: .pendingContract
        )
    }

    static func knowledgeUnitIDs(_ rawIDs: [String]) -> Set<KnowledgeUnitID> {
        Set(rawIDs.map { KnowledgeUnitID(rawValue: $0)! })
    }
}
