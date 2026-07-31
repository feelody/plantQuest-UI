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

    var badgeForeground: Color {
        switch id {
        case "leaf-detective", "control-observer", "season-keeper", "detail-finder":
            Color(red: 0.03, green: 0.09, blue: 0.05)
        default:
            .white
        }
    }

    var requirementText: String {
        switch requirement {
        case .evidence(let count):
            "收集 \(count) 条有效证据"
        case .completedQuest:
            "完成指定自然案件"
        case .completedQuestCount(let count):
            "完成 \(count) 个自然案件"
        case .plantCount(let count):
            "发现 \(count) 种植物并完成 3 个案件"
        case .seasonalRevisit:
            "重访同一株植物并记录变化"
        }
    }
}

enum AchievementCatalog {
    static let all: [Achievement] = [
        Achievement(
            id: "first-evidence",
            title: "第一份证据",
            description: "认真收集第一条现场观察，而不是直接猜答案。",
            symbol: "camera.macro",
            accent: PQColor.commissionOrange,
            requirement: .evidence(1)
        ),
        Achievement(
            id: "leaf-detective",
            title: "叶片侦探",
            description: "完成“叶缘失踪案”，形成第一条完整证据链。",
            symbol: "leaf.fill",
            accent: Color(red: 0.31, green: 0.61, blue: 0.29),
            requirement: .completedQuest("case-leaf-edge")
        ),
        Achievement(
            id: "control-observer",
            title: "对照观察",
            description: "不只观察异常对象，还找到一片完整叶作为对照。",
            symbol: "square.on.square",
            accent: Color(red: 0.43, green: 0.57, blue: 0.28),
            requirement: .completedQuest("case-leaf-edge")
        ),
        Achievement(
            id: "season-keeper",
            title: "季节记录者",
            description: "重访同一株植物，记录它在不同时间的变化。",
            symbol: "calendar.badge.clock",
            accent: Color(red: 0.88, green: 0.64, blue: 0.15),
            requirement: .seasonalRevisit
        ),
        Achievement(
            id: "detail-finder",
            title: "细节发现者",
            description: "累计收集 12 条有效证据，练习从细节建立判断。",
            symbol: "eye.fill",
            accent: Color(red: 0.76, green: 0.37, blue: 0.18),
            requirement: .evidence(12)
        ),
        Achievement(
            id: "campus-naturalist",
            title: "校园博物家",
            description: "完成 3 个案件并解锁 8 种校园植物档案。",
            symbol: "books.vertical.fill",
            accent: Color(red: 0.18, green: 0.40, blue: 0.25),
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
            HStack(alignment: .top) {
                AchievementMedallion(
                    achievement: achievement,
                    isUnlocked: isUnlocked,
                    size: 78
                )
                Spacer()
                Text(isUnlocked ? "已获得" : "\(progress.current)/\(progress.target)")
                    .font(.caption2.bold().monospacedDigit())
                    .foregroundStyle(
                        isUnlocked ? achievement.badgeForeground : PQColor.mutedInk
                    )
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        isUnlocked
                            ? achievement.accent
                            : PQColor.parchment.opacity(0.82),
                        in: Capsule()
                    )
            }

            Text(achievement.title)
                .font(.headline.weight(.bold))
                .foregroundStyle(PQColor.ink)

            Text(achievement.requirementText)
                .font(.caption)
                .foregroundStyle(PQColor.mutedInk)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            if !isUnlocked {
                ProgressView(
                    value: Double(progress.current),
                    total: Double(max(progress.target, 1))
                )
                .tint(achievement.accent)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 190, alignment: .topLeading)
        .padding(14)
        .background {
            ZStack {
                Image("PaperTexture")
                    .resizable(resizingMode: .tile)
                (isUnlocked ? achievement.accent : PQColor.mutedInk)
                    .opacity(isUnlocked ? 0.10 : 0.035)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(
                    isUnlocked ? achievement.accent.opacity(0.42) : PQColor.forest.opacity(0.10),
                    lineWidth: 1.5
                )
        }
        .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
    }
}

struct AchievementMedallion: View {
    let achievement: Achievement
    let isUnlocked: Bool
    var size: CGFloat

    var body: some View {
        ZStack {
            AchievementRosetteShape()
                .fill(
                    isUnlocked
                        ? achievement.accent.opacity(0.18)
                        : PQColor.mutedInk.opacity(0.09)
                )

            Circle()
                .fill(isUnlocked ? achievement.accent : PQColor.mutedInk.opacity(0.40))
                .padding(size * 0.14)
                .overlay {
                    Circle()
                        .stroke(
                            isUnlocked ? Color.white.opacity(0.72) : PQColor.mutedInk.opacity(0.30),
                            lineWidth: size * 0.026
                        )
                        .padding(size * 0.20)
                }

            Image(systemName: achievement.symbol)
                .font(.system(size: size * 0.31, weight: .bold))
                .foregroundStyle(
                    isUnlocked
                        ? achievement.badgeForeground
                        : PQColor.ink.opacity(0.82)
                )

            if isUnlocked {
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.13, weight: .black))
                    .foregroundStyle(achievement.accent)
                    .frame(width: size * 0.27, height: size * 0.27)
                    .background(PQColor.fieldPaper, in: Circle())
                    .offset(x: size * 0.34, y: -size * 0.34)
            } else {
                Image(systemName: "lock.fill")
                    .font(.system(size: size * 0.16, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(size * 0.08)
                    .background(PQColor.ink.opacity(0.68), in: Circle())
                    .offset(x: size * 0.34, y: size * 0.34)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct AchievementRosetteShape: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outerRadius = min(rect.width, rect.height) / 2
        let innerRadius = outerRadius * 0.89
        let pointCount = 24
        var path = Path()

        for index in 0..<pointCount {
            let angle = Double(index) / Double(pointCount) * .pi * 2 - .pi / 2
            let radius = index.isMultiple(of: 2) ? outerRadius : innerRadius
            let point = CGPoint(
                x: center.x + CGFloat(cos(angle)) * radius,
                y: center.y + CGFloat(sin(angle)) * radius
            )
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }

        path.closeSubpath()
        return path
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
                    AchievementMedallion(
                        achievement: achievement,
                        isUnlocked: isUnlocked,
                        size: 156
                    )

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

                    Label(
                        achievement.requirementText,
                        systemImage: isUnlocked ? "checkmark.circle.fill" : "flag.checkered"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isUnlocked ? achievement.accent : PQColor.forest)
                    .padding(PQSpacing.md)
                    .frame(maxWidth: .infinity)
                    .background(
                        achievement.accent.opacity(isUnlocked ? 0.12 : 0.06),
                        in: RoundedRectangle(cornerRadius: 18)
                    )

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
