import SwiftUI
import UIKit

struct AppShellView: View {
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            HomeView()
                .tag(0)
                .tabItem {
                    Label("探案", systemImage: "magnifyingglass")
                }

            JournalView()
                .tag(1)
                .tabItem {
                    Label("手账", systemImage: "book.closed.fill")
                }

            PlantLibraryView()
                .tag(2)
                .tabItem {
                    Label("图鉴", systemImage: "leaf.fill")
                }
        }
    }
}

private struct JournalView: View {
    @EnvironmentObject private var appState: AppState
    @State private var selectedAchievement: Achievement?

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        VStack(alignment: .leading, spacing: PQSpacing.xs) {
                            SectionEyebrow(text: "FIELD JOURNAL")
                            Text("我的探植手账")
                                .font(.system(.largeTitle, design: .serif, weight: .bold))
                                .foregroundStyle(PQColor.ink)
                            Text("每一次认真观察，都会成为你的自然档案。")
                                .font(.subheadline)
                                .foregroundStyle(PQColor.mutedInk)
                        }

                        InvestigatorLevelCard(progress: appState.investigatorProgress)

                        HStack(spacing: PQSpacing.sm) {
                            StatCard(value: "\(appState.completedQuestCount)", label: "完成案件")
                            StatCard(value: "\(appState.collectedEvidenceCount)", label: "收集证据")
                            StatCard(value: "\(appState.discoveredPlantCount)", label: "发现植物")
                        }

                        ForEach(
                            SampleContent.allQuests.filter { appState.hasCompleted($0.id) }
                        ) { quest in
                            CompletedCaseCard(
                                quest: quest,
                                photoPaths: appState.evidencePhotoPaths
                            )
                        }

                        VStack(alignment: .leading, spacing: PQSpacing.md) {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("成就徽章")
                                        .font(.title3.bold())
                                        .foregroundStyle(PQColor.ink)
                                    Text("成长来自真实观察，而不是签到与排名。")
                                        .font(.caption)
                                        .foregroundStyle(PQColor.mutedInk)
                                }
                                Spacer()
                                Text("\(unlockedAchievementCount) / \(AchievementCatalog.all.count)")
                                    .font(.caption.bold().monospacedDigit())
                                    .foregroundStyle(PQColor.forest)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(PQColor.sprout.opacity(0.2), in: Capsule())
                            }

                            LazyVGrid(
                                columns: [GridItem(.flexible()), GridItem(.flexible())],
                                spacing: PQSpacing.sm
                            ) {
                                ForEach(AchievementCatalog.all) { achievement in
                                    Button {
                                        selectedAchievement = achievement
                                    } label: {
                                        AchievementBadge(
                                            achievement: achievement,
                                            isUnlocked: appState.isUnlocked(achievement),
                                            progress: appState.progress(for: achievement)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityHint("查看成就详情")
                                }
                            }
                        }
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(PQSpacing.md)
                    .padding(.bottom, PQSpacing.xl)
                }
            }
            .sheet(item: $selectedAchievement) { achievement in
                AchievementDetailView(
                    achievement: achievement,
                    isUnlocked: appState.isUnlocked(achievement),
                    progress: appState.progress(for: achievement)
                )
            }
        }
    }

    private var unlockedAchievementCount: Int {
        AchievementCatalog.all.filter(appState.isUnlocked).count
    }
}

private struct CompletedCaseCard: View {
    let quest: Quest
    let photoPaths: [String: String]

    var body: some View {
        VStack(alignment: .leading, spacing: PQSpacing.md) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    SectionEyebrow(text: "最近结案")
                    Text(quest.title)
                        .font(.title3.bold())
                        .foregroundStyle(PQColor.ink)
                    Text("\(recommendedConclusion) · \(quest.confidence)")
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                }
                Spacer()
                Image(systemName: "checkmark.seal.fill")
                    .font(.title2)
                    .foregroundStyle(PQColor.terracotta)
            }

            HStack(spacing: 8) {
                ForEach(quest.evidence) { evidence in
                    JournalEvidenceThumbnail(
                        path: photoPaths[evidence.id],
                        symbol: evidence.symbol
                    )
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "link")
                Text("\(quest.evidence.count) 条观察组成了一条可解释的证据链")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(PQColor.forest)
        }
        .paperCard()
    }

    private var recommendedConclusion: String {
        guard
            let suspect = quest.suspects.first(where: { $0.id == quest.recommendedSuspectID })
        else {
            return "调查结论已归档"
        }
        return "结论：\(suspect.name)"
    }
}

private struct JournalEvidenceThumbnail: View {
    let path: String?
    let symbol: String

    var body: some View {
        Group {
            if
                let path,
                let image = UIImage(contentsOfFile: path)
            {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    PQColor.paperDeep.opacity(0.55)
                    Image(systemName: symbol)
                        .foregroundStyle(PQColor.forest)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 13))
        .accessibilityHidden(true)
    }
}

private struct StatCard: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title2.bold())
                .foregroundStyle(PQColor.forest)
            Text(label)
                .font(.caption)
                .foregroundStyle(PQColor.mutedInk)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 78)
        .background(PQColor.parchment.opacity(0.82), in: RoundedRectangle(cornerRadius: 18))
    }
}

private struct PlantLibraryView: View {
    @EnvironmentObject private var appState: AppState
    @State private var selectedPlant: PlantProfile?

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: PQSpacing.md) {
                        VStack(alignment: .leading, spacing: PQSpacing.xs) {
                            SectionEyebrow(text: "PLANT ARCHIVE")
                            Text("校园植物图鉴")
                                .font(.system(.largeTitle, design: .serif, weight: .bold))
                                .foregroundStyle(PQColor.ink)
                            Text("亲自调查后，完整档案才会解锁。")
                                .font(.subheadline)
                                .foregroundStyle(PQColor.mutedInk)
                        }
                        .padding(.bottom, PQSpacing.sm)

                        ForEach(SampleContent.plants) { plant in
                            let isUnlocked = appState.hasDiscoveredPlant(plant.id)

                            Button {
                                guard isUnlocked else { return }
                                selectedPlant = plant
                            } label: {
                                HStack(spacing: PQSpacing.md) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 18)
                                            .fill(PQColor.sprout.opacity(isUnlocked ? 0.28 : 0.10))
                                        Image(systemName: isUnlocked ? plant.symbol : "lock.fill")
                                            .font(.system(size: 32, weight: .semibold))
                                            .foregroundStyle(
                                                isUnlocked ? PQColor.forest : PQColor.mutedInk.opacity(0.46)
                                            )
                                    }
                                    .frame(width: 82, height: 82)

                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(isUnlocked ? plant.name : "待发现植物")
                                                .font(.title3.bold())
                                                .foregroundStyle(PQColor.ink)
                                            if !isUnlocked {
                                                Image(systemName: "lock.fill")
                                                    .font(.caption)
                                                    .foregroundStyle(PQColor.mutedInk.opacity(0.55))
                                            }
                                        }
                                        Text(isUnlocked ? plant.scientificName : "完成相关调查后揭晓")
                                            .font(.caption.italic())
                                            .foregroundStyle(PQColor.moss)
                                        Text(isUnlocked ? plant.summary : "去现场收集证据，解锁完整植物档案")
                                            .font(.subheadline)
                                            .foregroundStyle(PQColor.mutedInk)
                                            .multilineTextAlignment(.leading)
                                    }

                                    Spacer()
                                    if isUnlocked {
                                        Image(systemName: "chevron.right")
                                            .font(.caption.bold())
                                            .foregroundStyle(PQColor.moss)
                                    }
                                }
                                .paperCard(padding: 12)
                            }
                            .buttonStyle(.plain)
                            .disabled(!isUnlocked)
                            .opacity(isUnlocked ? 1 : 0.72)
                        }
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(PQSpacing.md)
                    .padding(.bottom, PQSpacing.xl)
                }
            }
            .sheet(item: $selectedPlant) { plant in
                PlantDetailView(plant: plant)
            }
        }
    }
}

private struct PlantDetailView: View {
    let plant: PlantProfile

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        HStack(spacing: 18) {
                            Image(systemName: plant.symbol)
                                .font(.system(size: 42, weight: .semibold))
                                .foregroundStyle(PQColor.forest)
                                .frame(width: 92, height: 92)
                                .background(PQColor.sprout.opacity(0.22), in: RoundedRectangle(cornerRadius: 24))

                            VStack(alignment: .leading, spacing: 5) {
                                Text(plant.name)
                                    .font(.system(.largeTitle, design: .serif, weight: .bold))
                                    .foregroundStyle(PQColor.ink)
                                Text(plant.scientificName)
                                    .font(.subheadline.italic())
                                    .foregroundStyle(PQColor.moss)
                                Text(plant.summary)
                                    .font(.subheadline)
                                    .foregroundStyle(PQColor.mutedInk)
                            }
                        }

                        PlantFactSection(title: "叶片", symbol: "leaf.fill", text: plant.leaf)
                        PlantFactSection(title: "树皮", symbol: "tree.fill", text: plant.bark)
                        PlantFactSection(title: "季节变化", symbol: "calendar", text: plant.season)
                        PlantFactSection(title: "校园生境", symbol: "location.fill", text: plant.habitat)
                        PlantFactSection(title: "相似植物比较", symbol: "square.on.square", text: plant.comparison)
                        PlantFactSection(title: "观察建议", symbol: "eye.fill", text: plant.observationTip)
                    }
                    .padding(PQSpacing.lg)
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

private struct PlantFactSection: View {
    let title: String
    let symbol: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(PQColor.forest)
            Text(text)
                .font(.body)
                .foregroundStyle(PQColor.mutedInk)
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .paperCard()
    }
}
