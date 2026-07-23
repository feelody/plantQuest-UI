import SwiftUI

enum AchievementRequirement: Hashable {
    case evidence(Int)
    case completedQuest(String)
    case completedQuestCount(Int)
    case plantCount(Int)
    case seasonalRevisit
}

struct Achievement: Identifiable, Hashable {
    let id: String
    let title: String
    let description: String
    let symbol: String
    let accent: Color
    let requirement: AchievementRequirement
}

enum AchievementCatalog {
    static let all: [Achievement] = [
        Achievement(
            id: "first-evidence",
            title: "第一份证据",
            description: "认真收集第一条现场观察，而不是直接猜答案。",
            symbol: "camera.macro",
            accent: PQColor.terracotta,
            requirement: .evidence(1)
        ),
        Achievement(
            id: "leaf-detective",
            title: "叶片侦探",
            description: "完成“叶缘失踪案”，形成第一条完整证据链。",
            symbol: "leaf.fill",
            accent: PQColor.forest,
            requirement: .completedQuest("case-leaf-edge")
        ),
        Achievement(
            id: "control-observer",
            title: "对照观察",
            description: "不只观察异常对象，还找到一片完整叶作为对照。",
            symbol: "square.on.square",
            accent: PQColor.moss,
            requirement: .completedQuest("case-leaf-edge")
        ),
        Achievement(
            id: "season-keeper",
            title: "季节记录者",
            description: "重访同一株植物，记录它在不同时间的变化。",
            symbol: "calendar.badge.clock",
            accent: PQColor.sunlight,
            requirement: .seasonalRevisit
        ),
        Achievement(
            id: "detail-finder",
            title: "细节发现者",
            description: "累计收集 12 条有效证据，练习从细节建立判断。",
            symbol: "eye.fill",
            accent: Color(red: 0.33, green: 0.48, blue: 0.62),
            requirement: .evidence(12)
        ),
        Achievement(
            id: "campus-naturalist",
            title: "校园博物家",
            description: "完成 3 个案件并解锁 8 种校园植物档案。",
            symbol: "books.vertical.fill",
            accent: Color(red: 0.46, green: 0.31, blue: 0.20),
            requirement: .plantCount(8)
        )
    ]
}

extension AppState {
    func isUnlocked(_ achievement: Achievement) -> Bool {
        switch achievement.requirement {
        case .evidence(let count):
            collectedEvidenceCount >= count
        case .completedQuest(let questID):
            hasCompleted(questID)
        case .completedQuestCount(let count):
            completedQuestCount >= count
        case .plantCount(let count):
            discoveredPlantCount >= count && completedQuestCount >= 3
        case .seasonalRevisit:
            seasonalRevisitCount > 0
        }
    }

    func progress(for achievement: Achievement) -> (current: Int, target: Int) {
        switch achievement.requirement {
        case .evidence(let target):
            (min(collectedEvidenceCount, target), target)
        case .completedQuest(let questID):
            (hasCompleted(questID) ? 1 : 0, 1)
        case .completedQuestCount(let target):
            (min(completedQuestCount, target), target)
        case .plantCount(let target):
            (min(discoveredPlantCount, target), target)
        case .seasonalRevisit:
            (min(seasonalRevisitCount, 1), 1)
        }
    }
}

struct AchievementBadge: View {
    let achievement: Achievement
    let isUnlocked: Bool
    let progress: (current: Int, target: Int)

    var body: some View {
        VStack(alignment: .leading, spacing: PQSpacing.sm) {
            HStack {
                ZStack {
                    Circle()
                        .fill(
                            isUnlocked
                                ? achievement.accent.opacity(0.16)
                                : PQColor.mutedInk.opacity(0.08)
                        )
                    Image(systemName: achievement.symbol)
                        .font(.title2)
                        .foregroundStyle(
                            isUnlocked ? achievement.accent : PQColor.mutedInk.opacity(0.42)
                        )
                }
                .frame(width: 52, height: 52)

                Spacer()

                Image(systemName: isUnlocked ? "checkmark.seal.fill" : "lock.fill")
                    .foregroundStyle(
                        isUnlocked ? achievement.accent : PQColor.mutedInk.opacity(0.35)
                    )
            }

            Text(achievement.title)
                .font(.headline)
                .foregroundStyle(PQColor.ink)

            if isUnlocked {
                Text("已解锁")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(achievement.accent)
            } else {
                ProgressView(
                    value: Double(progress.current),
                    total: Double(max(progress.target, 1))
                )
                .tint(achievement.accent)
                Text("\(progress.current) / \(progress.target)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(PQColor.mutedInk)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 142, alignment: .topLeading)
        .paperCard(padding: 14)
        .opacity(isUnlocked ? 1 : 0.76)
    }
}

struct AchievementDetailView: View {
    let achievement: Achievement
    let isUnlocked: Bool
    let progress: (current: Int, target: Int)

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                VStack(spacing: PQSpacing.lg) {
                    ZStack {
                        Circle()
                            .fill(achievement.accent.opacity(isUnlocked ? 0.18 : 0.08))
                            .frame(width: 150, height: 150)
                        Image(systemName: achievement.symbol)
                            .font(.system(size: 58))
                            .foregroundStyle(
                                isUnlocked ? achievement.accent : PQColor.mutedInk.opacity(0.42)
                            )
                    }

                    VStack(spacing: 8) {
                        Text(achievement.title)
                            .font(.system(.largeTitle, design: .serif, weight: .bold))
                            .foregroundStyle(PQColor.ink)
                        Text(isUnlocked ? "成就已解锁" : "继续探索以解锁")
                            .font(.headline)
                            .foregroundStyle(
                                isUnlocked ? achievement.accent : PQColor.mutedInk
                            )
                    }

                    Text(achievement.description)
                        .font(.body)
                        .foregroundStyle(PQColor.mutedInk)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)

                    if !isUnlocked {
                        VStack(spacing: PQSpacing.sm) {
                            ProgressView(
                                value: Double(progress.current),
                                total: Double(max(progress.target, 1))
                            )
                            .tint(achievement.accent)
                            Text("当前进度 \(progress.current) / \(progress.target)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(PQColor.mutedInk)
                        }
                        .paperCard()
                    }

                    Spacer()
                }
                .padding(PQSpacing.lg)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        dismiss()
                    }
                }
            }
        }
    }
}
