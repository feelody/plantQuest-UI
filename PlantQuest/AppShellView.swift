import SwiftUI
import UIKit

struct AppShellView: View {
    @EnvironmentObject private var profileStore: InvestigatorProfileStore

    var body: some View {
        if profileStore.currentRole == .teacher {
            TeacherAppShellView()
        } else {
            StudentAppShellView()
        }
    }
}

private struct StudentAppShellView: View {
    private enum AppTab: Hashable {
        case explore
        case journal
        case library
        case profile
    }

    @State private var selection: AppTab = .explore

    var body: some View {
        TabView(selection: $selection) {
            HomeView()
                .tag(AppTab.explore)
                .tabItem {
                    Label("探案", systemImage: "magnifyingglass")
                }

            JournalView()
                .tag(AppTab.journal)
                .tabItem {
                    Label("手账", systemImage: "book.closed.fill")
                }

            PlantLibraryView()
                .tag(AppTab.library)
                .tabItem {
                    Label("图鉴", systemImage: "leaf.fill")
                }

            ProfileView {
                selection = .explore
            }
            .tag(AppTab.profile)
            .tabItem {
                Label("我的", systemImage: "person.crop.circle.fill")
            }
        }
        .tint(PQColor.forest)
    }
}

private struct JournalView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectedAchievement: Achievement?

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        PlantQuestPageIntro(
                            title: "探植手账",
                            subtitle: "每一次认真观察，都会成为你的自然档案。",
                            symbol: "book.closed.fill",
                            accent: PQColor.terracotta,
                            kicker: "我的调查记录"
                        )

                        InvestigatorLevelCard(progress: appState.investigatorProgress)

                        Group {
                            if dynamicTypeSize.isAccessibilitySize {
                                VStack(spacing: PQSpacing.sm) {
                                    journalStats
                                }
                            } else {
                                HStack(spacing: PQSpacing.sm) {
                                    journalStats
                                }
                            }
                        }

                        PlantQuestSectionHeading(
                            title: "调查档案",
                            subtitle: "结论、证据链与现场照片",
                            trailingText: "\(completedQuests.count) 份"
                        )

                        if completedQuests.isEmpty {
                            JournalEmptyState()
                        } else {
                            ForEach(completedQuests) { quest in
                                let completedSession = appState.completedSession(for: quest.id)
                                NavigationLink {
                                    JournalCaseDetailView(
                                        quest: quest,
                                        session: completedSession,
                                        legacyPhotoPaths: appState.evidencePhotoPaths
                                    )
                                } label: {
                                    CompletedCaseCard(
                                        quest: quest,
                                        session: completedSession,
                                        photoPaths: appState.evidencePhotoPaths
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint("打开完整调查档案")
                            }
                        }

                        VStack(alignment: .leading, spacing: PQSpacing.md) {
                            PlantQuestSectionHeading(
                                title: "成就徽章",
                                subtitle: "成长来自真实观察，而不是签到与排名。",
                                trailingText: "\(unlockedAchievementCount) / \(AchievementCatalog.all.count)"
                            )

                            LazyVGrid(
                                columns: dynamicTypeSize.isAccessibilitySize
                                    ? [GridItem(.flexible())]
                                    : [GridItem(.flexible()), GridItem(.flexible())],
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

    private var completedQuests: [Quest] {
        SampleContent.allQuests.filter { appState.hasCompleted($0.id) }
    }

    @ViewBuilder
    private var journalStats: some View {
        StatCard(value: "\(appState.completedQuestCount)", label: "完成案件")
        StatCard(value: "\(appState.collectedEvidenceCount)", label: "收集证据")
        StatCard(value: "\(appState.discoveredPlantCount)", label: "发现植物")
    }
}

private struct JournalEmptyState: View {
    var body: some View {
        HStack(spacing: 15) {
            ZStack {
                Circle()
                    .fill(PQColor.sky.opacity(0.11))
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.title2)
                    .foregroundStyle(PQColor.sky)
            }
            .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 4) {
                Text("第一份档案正等你完成")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text("去“探案”接受委托，完成观察与推理后，完整记录会自动归档到这里。")
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .paperCard()
        .accessibilityElement(children: .combine)
    }
}

private struct CompletedCaseCard: View {
    @AppStorage("saveLocationWithEvidence") private var saveLocationWithEvidence = false

    let quest: Quest
    let session: QuestSession?
    let photoPaths: [String: String]

    var body: some View {
        VStack(alignment: .leading, spacing: PQSpacing.md) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    SectionEyebrow(text: "最近结案")
                    Text(quest.title)
                        .font(.title3.bold())
                        .foregroundStyle(PQColor.ink)
                    Text("\(recordedConclusion) · \(quest.confidence)")
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                }
                Spacer()
                Image(systemName: "checkmark.seal.fill")
                    .font(.title2)
                    .foregroundStyle(PQColor.terracotta)
            }

            HStack(spacing: PQSpacing.md) {
                if saveLocationWithEvidence {
                    Label(quest.location, systemImage: "mappin.and.ellipse")
                }
                if let completedAt = session?.completedAt {
                    Label(
                        completedAt.formatted(
                            date: .abbreviated,
                            time: .shortened
                        ),
                        systemImage: "calendar"
                    )
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(PQColor.moss)

            if let recordedHostPlant {
                Label(
                    "受害植物：\(recordedHostPlant.name) · \(recordedHostPlant.leafShape)",
                    systemImage: "leaf.fill"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(PQColor.forest)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(quest.evidence) { evidence in
                        JournalEvidenceThumbnail(
                            path: photoPath(for: evidence.id),
                            symbol: evidence.symbol
                        )
                        .frame(width: 74)
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "link")
                Text("\(recordedJudgementCount) 条判断组成了一条可解释的证据链")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(PQColor.forest)

            HStack {
                Label("查看完整调查档案", systemImage: "doc.text.magnifyingglass")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PQColor.ink)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(PQColor.forest)
            }
        }
        .paperCard()
    }

    private var recordedConclusion: String {
        let suspectID = session?.selectedSuspectID ?? quest.recommendedSuspectID
        guard let suspect = quest.suspects.first(where: { $0.id == suspectID }) else {
            return "调查结论已归档"
        }
        return "结论：\(suspect.name)"
    }

    private var recordedJudgementCount: Int {
        session?.evidenceJudgements.count ?? quest.evidence.count
    }

    private var recordedHostPlant: PlantProfile? {
        guard let plantID =
            session?.selectedHostPlantID
            ?? quest.recommendedHostPlantID
        else { return nil }
        return SampleContent.plants.first { $0.id == plantID }
    }

    private func photoPath(for evidenceID: String) -> String? {
        JournalArchive.photoPath(
            questID: quest.id,
            evidenceID: evidenceID,
            session: session,
            legacyPhotoPaths: photoPaths
        )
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
                        PlantQuestPageIntro(
                            title: "校园植物图鉴",
                            subtitle: "亲自调查后，完整档案才会解锁。",
                            symbol: "leaf.fill",
                            accent: PQColor.moss,
                            kicker: "我的自然收藏"
                        )
                        .padding(.bottom, PQSpacing.sm)

                        PlantLibraryProgressCard(
                            unlocked: appState.discoveredPlantCount,
                            total: SampleContent.plants.count
                        )

                        ForEach(SampleContent.plants) { plant in
                            let isUnlocked = appState.hasDiscoveredPlant(plant.id)

                            Button {
                                guard isUnlocked else { return }
                                selectedPlant = plant
                            } label: {
                                HStack(spacing: PQSpacing.md) {
                                    PlantArchiveThumbnail(
                                        plant: plant,
                                        isUnlocked: isUnlocked
                                    )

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
                PlantDetailView(
                    plant: plant,
                    evidencePhotoPaths: appState.evidencePhotoPaths
                )
            }
        }
    }
}

private struct PlantLibraryProgressCard: View {
    let unlocked: Int
    let total: Int

    private var progress: Double {
        guard total > 0 else { return 0 }
        return Double(min(unlocked, total)) / Double(total)
    }

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(PQColor.moss.opacity(0.12), lineWidth: 7)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        PQColor.moss,
                        style: StrokeStyle(lineWidth: 7, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                Text("\(unlocked)")
                    .font(.headline.bold().monospacedDigit())
                    .foregroundStyle(PQColor.ink)
            }
            .frame(width: 62, height: 62)

            VStack(alignment: .leading, spacing: 5) {
                Text("已解锁 \(unlocked) / \(total) 种植物")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text(
                    unlocked == 0
                        ? "完成第一份现场调查，开启你的植物收藏。"
                        : "继续观察叶形、叶缘与生境，补全校园自然档案。"
                )
                .font(.caption)
                .foregroundStyle(PQColor.mutedInk)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [
                    PQColor.sproutSurface.opacity(0.94),
                    PQColor.skySurface.opacity(0.86)
                ],
                startPoint: .leading,
                endPoint: .trailing
            ),
            in: RoundedRectangle(cornerRadius: 22)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .stroke(PQColor.moss.opacity(0.10), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("已解锁 \(unlocked) / \(total) 种植物")
    }
}

private struct PlantArchiveThumbnail: View {
    let plant: PlantProfile
    let isUnlocked: Bool

    var body: some View {
        ZStack {
            Image(plant.imageName)
                .resizable()
                .scaledToFill()
                .saturation(isUnlocked ? 1 : 0.12)
                .blur(radius: isUnlocked ? 0 : 7)

            if isUnlocked {
                LinearGradient(
                    colors: [.clear, PQColor.ink.opacity(0.36)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                Image(systemName: plant.symbol)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(7)
                    .background(PQColor.forestSolid.opacity(0.78), in: Circle())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(7)
            } else {
                PQColor.ink.opacity(0.18)
                Image(systemName: "lock.fill")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                    .frame(width: 42, height: 42)
                    .background(PQColor.parchment.opacity(0.92), in: Circle())
            }
        }
        .frame(width: 88, height: 88)
        .clipShape(RoundedRectangle(cornerRadius: 19))
        .overlay {
            RoundedRectangle(cornerRadius: 19)
                .stroke(.white.opacity(isUnlocked ? 0.34 : 0.15), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

private struct PlantDetailView: View {
    let plant: PlantProfile
    let evidencePhotoPaths: [String: String]

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        ZStack(alignment: .bottomLeading) {
                            Image(plant.imageName)
                                .resizable()
                                .scaledToFill()
                                .frame(maxWidth: .infinity)
                                .frame(height: 292)
                                .clipped()

                            LinearGradient(
                                colors: [.clear, PQColor.ink.opacity(0.82)],
                                startPoint: .center,
                                endPoint: .bottom
                            )

                            VStack(alignment: .leading, spacing: 5) {
                                Text("FIELD SPECIMEN")
                                    .font(.caption2.bold())
                                    .tracking(1.4)
                                    .foregroundStyle(PQColor.sunlight)
                                Text(plant.name)
                                    .font(.system(.largeTitle, design: .serif, weight: .bold))
                                    .foregroundStyle(.white)
                                Text(plant.scientificName)
                                    .font(.subheadline.italic())
                                    .foregroundStyle(.white.opacity(0.84))
                            }
                            .padding(PQSpacing.lg)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 30))
                        .overlay {
                            RoundedRectangle(cornerRadius: 30)
                                .stroke(.white.opacity(0.22), lineWidth: 1)
                        }
                        .shadow(color: .black.opacity(0.14), radius: 18, y: 10)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(plant.name)，\(plant.scientificName)")

                        Text(plant.summary)
                            .font(.headline)
                            .foregroundStyle(PQColor.forest)
                            .padding(.horizontal, 2)

                        PlantTraitGrid(plant: plant)
                        PlantObservationGallery(
                            plant: plant,
                            evidencePhotoPaths: evidencePhotoPaths
                        )
                        PlantFactSection(title: "叶片", symbol: "leaf.fill", text: plant.leaf)
                        PlantFactSection(title: "树皮", symbol: "tree.fill", text: plant.bark)
                        PlantFactSection(title: "花与果实", symbol: "camera.macro", text: plant.flowerFruit)
                        PlantFactSection(title: "季节变化", symbol: "calendar", text: plant.season)
                        PlantFactSection(title: "校园生境", symbol: "location.fill", text: plant.habitat)
                        PlantFactSection(title: "相似植物比较", symbol: "square.on.square", text: plant.comparison)
                        ObservationTipCard(text: plant.observationTip)
                        RelatedQuestSection(questIDs: plant.relatedQuestIDs)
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

private struct PlantTraitGrid: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let plant: PlantProfile

    private var traits: [(String, String, String)] {
        [
            ("叶形", plant.leafShape, "leaf.fill"),
            ("叶缘", plant.leafMargin, "waveform.path"),
            ("叶序", plant.leafArrangement, "point.3.connected.trianglepath.dotted"),
            ("叶脉", plant.leafVein, "lines.measurement.horizontal")
        ]
    }

    var body: some View {
        LazyVGrid(
            columns: dynamicTypeSize.isAccessibilitySize
                ? [GridItem(.flexible())]
                : [GridItem(.flexible()), GridItem(.flexible())],
            spacing: 10
        ) {
            ForEach(Array(traits.enumerated()), id: \.offset) { _, trait in
                HStack(spacing: 10) {
                    Image(systemName: trait.2)
                        .font(.headline)
                        .foregroundStyle(PQColor.forest)
                        .frame(width: 36, height: 36)
                        .background(PQColor.sprout.opacity(0.16), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(trait.0)
                            .font(.caption2.bold())
                            .foregroundStyle(PQColor.moss)
                        Text(trait.1)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(PQColor.ink)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
                .background(PQColor.parchment.opacity(0.78), in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct PlantObservationGallery: View {
    let plant: PlantProfile
    let evidencePhotoPaths: [String: String]

    private var relatedEvidence: [Evidence] {
        plant.relatedQuestIDs
            .compactMap { questID in
                SampleContent.quest(id: questID)
            }
            .flatMap(\.evidence)
    }

    private var capturedEvidence: [(Evidence, String)] {
        relatedEvidence.compactMap { evidence in
            guard let path = evidencePhotoPaths[evidence.id] else { return nil }
            return (evidence, path)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("我的观察照片", systemImage: "photo.on.rectangle.angled")
                    .font(.headline)
                    .foregroundStyle(PQColor.forest)
                Spacer()
                Text("\(capturedEvidence.count) 张")
                    .font(.caption.bold().monospacedDigit())
                    .foregroundStyle(PQColor.mutedInk)
            }

            if capturedEvidence.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "camera.fill")
                        .foregroundStyle(PQColor.terracotta)
                        .frame(width: 40, height: 40)
                        .background(PQColor.terracotta.opacity(0.10), in: Circle())
                    Text("完成真实镜头观察后，你拍下的相关证据会自动出现在这里。")
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(capturedEvidence.enumerated()), id: \.element.0.id) { _, item in
                            if let image = UIImage(contentsOfFile: item.1) {
                                VStack(alignment: .leading, spacing: 5) {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 156, height: 112)
                                        .clipShape(RoundedRectangle(cornerRadius: 14))
                                    Text(item.0.title)
                                        .font(.caption.bold())
                                        .foregroundStyle(PQColor.ink)
                                }
                            }
                        }
                    }
                }
            }
        }
        .paperCard()
    }
}

private struct ObservationTipCard: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: "eye.fill")
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(PQColor.terracotta, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text("小叶的观察提示")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text(text)
                    .font(.body)
                    .foregroundStyle(PQColor.mutedInk)
                    .lineSpacing(4)
            }
            Spacer()
        }
        .padding(PQSpacing.md)
        .background(PQColor.sunlight.opacity(0.13), in: RoundedRectangle(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .stroke(PQColor.terracotta.opacity(0.16), lineWidth: 1)
        }
    }
}

private struct RelatedQuestSection: View {
    let questIDs: [String]

    private var quests: [Quest] {
        questIDs.compactMap { questID in
            SampleContent.quest(id: questID)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("关联案件", systemImage: "folder.fill")
                .font(.headline)
                .foregroundStyle(PQColor.forest)

            ForEach(quests) { quest in
                HStack(spacing: 12) {
                    Image(systemName: quest.symbol)
                        .foregroundStyle(PQColor.forest)
                        .frame(width: 38, height: 38)
                        .background(PQColor.sprout.opacity(0.16), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(quest.title)
                            .font(.subheadline.bold())
                            .foregroundStyle(PQColor.ink)
                        Text("\(quest.caseNumber) · \(quest.location)")
                            .font(.caption)
                            .foregroundStyle(PQColor.mutedInk)
                    }
                    Spacer()
                }
            }
        }
        .paperCard()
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
