import Foundation

struct V6CompanionMessage: Equatable {
    enum Kind { case guidance, knowledge, affection }
    let kind: Kind
    let body: String
    var title: String {
        switch kind {
        case .guidance: "种子伙伴 · 小提醒"
        case .knowledge: "种子伙伴 · 植物小知识"
        case .affection: "种子伙伴 · 被发现啦"
        }
    }
    var footnote: String {
        switch kind {
        case .guidance: "再戳一下，听点新鲜的"
        case .knowledge: "下次换个小知识给你"
        case .affection: "好啦，再陪你一会儿"
        }
    }
}

/// Ephemeral feedback only: no rewards, save mutations, network writes or sound.
struct V6CompanionInteraction {
    static let debounce: TimeInterval = 0.4
    static let bubbleLifetime: TimeInterval = 4
    private(set) var lastTap: TimeInterval?
    private(set) var consecutiveTaps = 0
    private(set) var sequence = 0
    private(set) var message: V6CompanionMessage?
    private var knowledgeIndex = 0
    private var nextIsKnowledge = false

    static let facts = [
        "叶片上的气孔，是植物交换气体的小窗户。",
        "叶脉像运输的小路，把水分送到叶片各处。",
        "树皮保护着树干，就像一件外衣。",
        "植物的芽里，可能藏着新叶，也可能藏着花。",
        "花粉从花药来到柱头，是许多植物结出种子的一步。",
        "落叶分解后，其中的一部分养分会回到土壤里。",
        "同一棵树上，朝阳和背阴处的叶子也可能不一样。",
        "记录没有变化的日子，也能帮助我们了解植物的节律。"
    ]

    @discardableResult
    mutating func tap(at time: TimeInterval, guidance: String, affectionRoll: Double) -> Bool {
        if let lastTap, time - lastTap < Self.debounce { return false }
        consecutiveTaps = lastTap.map { time - $0 <= 2 ? consecutiveTaps + 1 : 1 } ?? 1
        lastTap = time
        sequence += 1
        if consecutiveTaps >= 3, affectionRoll < 0.1 {
            message = .init(kind: .affection, body: "不要再戳啦！\n我的小叶子都要打结了～")
        } else {
            if nextIsKnowledge {
                message = .init(kind: .knowledge, body: Self.facts[knowledgeIndex % Self.facts.count])
                knowledgeIndex += 1
            } else {
                message = .init(kind: .guidance, body: guidance)
            }
            nextIsKnowledge.toggle()
        }
        return true
    }

    mutating func dismiss() { message = nil }
}

/// The background really is 393×802 (not the 393×852 grid). All doorway layers
/// share its aspect-fill transform, including on wider and shorter displays.
enum V6CompanionProjection {
    static func scale(in size: CGSize) -> CGFloat { max(size.width / 393, size.height / 802) }
    static func point(_ point: CGPoint, in size: CGSize) -> CGPoint {
        let scale = scale(in: size)
        return .init(x: (size.width - 393 * scale) / 2 + point.x * scale,
                     y: (size.height - 802 * scale) / 2 + point.y * scale)
    }
    static func feet(in size: CGSize) -> CGPoint { point(.init(x: 198.5, y: 186.5), in: size) }
    static func bubbleTop(in size: CGSize) -> CGFloat { point(.init(x: 198, y: 199), in: size).y }
}
