import Foundation

enum V6GardenResponsePolicy {
    static func wasJustCaredFor(_ lastCareAt: Date?, now: Date) -> Bool {
        guard let lastCareAt else { return false }
        let elapsed = now.timeIntervalSince(lastCareAt)
        return elapsed >= 0 && elapsed < 10 * 60
    }
}

enum V6FurnitureExperiencePolicy {
    static func purpose(_ kind: V6GardenObjectKind) -> String {
        switch kind {
        case .birdStation: "给小鸟一个落脚处"
        case .observationDesk: "把最近的发现放上观察桌"
        case .lamp: "为花园点一盏灯"
        case .stool, .bench: "留一个停下来观察的位置"
        case .flowerbox: "为花园添一角花色"
        case .birdBath: "给小鸟留一处饮水的地方"
        default: "试着布置\(kind.title)"
        }
    }

    static func detail(_ kind: V6GardenObjectKind) -> String {
        switch kind {
        case .birdStation: "摆好鸟架，小鸟就会来做客；轻点鸟架，打开种子与家具商店。"
        case .observationDesk: "桌上会出现最近一次真实探索的照片。轻点观察桌就能打开手账，回看自己的发现。"
        case .lamp: "摆到喜欢的位置，轻点叶灯就能点亮或熄灭暖光。"
        default: "从家具背包选中后，轻点空地摆放；使用移动工具可以随时调整位置。"
        }
    }

    static func canOffer(_ kind: V6GardenObjectKind, in state: V6ExperienceSnapshot,
                         mode: V6ExperienceMode) -> Bool {
        guard !kind.isPlant else { return false }
        if state.objects.contains(where: { $0.kind == kind }) || state.inventory[kind, default: 0] > 0 { return true }
        if kind == .birdStation { return false } // Granted at Lv.3; never sell a second unlock.
        return kind.shopCost != nil && (mode == .demo || mode == .demoTwo || state.level >= V6ProgressionPolicy.requiredLevel(for: kind))
    }
}

extension V6ExperienceStore {
    var availableFurnitureExperiences: [V6GardenObjectKind] {
        let priority: [V6GardenObjectKind] = [.birdStation, .observationDesk, .lamp]
        return (priority + V6GardenObjectKind.furniture.filter { !priority.contains($0) }).filter {
            V6FurnitureExperiencePolicy.canOffer($0, in: current, mode: mode)
        }
    }

    var latestRealGardenObservation: (archiveID: UUID, photo: V6ObservationPhoto)? {
        current.archives.filter { $0.isBoundToRealPlant && !$0.isExample }
            .flatMap { archive in archive.photos.filter { $0.origin == .camera }.map { (archiveID: archive.id, photo: $0) } }
            .max { $0.photo.capturedAt < $1.photo.capturedAt }
    }
}
