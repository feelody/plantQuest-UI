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
                    Label("记录", systemImage: "camera.macro")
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
    @State private var selectedObservation: PlantObservationRecord?
    @State private var observationFlowRequest: ObservationFlowRequest?

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        PlantQuestPageIntro(
                            title: "植物观察",
                            subtitle: "任务之外也能记录一株植物，让每次复访都有迹可循。",
                            symbol: "camera.macro",
                            accent: PQColor.terracotta,
                            kicker: "我的自然手账"
                        )

                        Button {
                            observationFlowRequest = ObservationFlowRequest(revisitRecord: nil)
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "plus.viewfinder")
                                    .font(.title2.bold())
                                    .foregroundStyle(.white)
                                    .frame(width: 54, height: 54)
                                    .background(PQColor.terracotta, in: RoundedRectangle(cornerRadius: 17))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("记录一株植物")
                                        .font(.title3.bold())
                                        .foregroundStyle(PQColor.ink)
                                    Text("拍照、AR 标记或只写现场观察")
                                        .font(.caption)
                                        .foregroundStyle(PQColor.mutedInk)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "arrow.right.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(PQColor.terracotta)
                            }
                            .padding(15)
                            .background(
                                LinearGradient(
                                    colors: [
                                        PQColor.sunlight.opacity(0.18),
                                        PQColor.sprout.opacity(0.12)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ),
                                in: RoundedRectangle(cornerRadius: 24)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 24)
                                    .stroke(PQColor.terracotta.opacity(0.18), lineWidth: 1)
                            }
                        }
                        .buttonStyle(.plain)

                        PlantQuestSectionHeading(
                            title: "我的植物档案",
                            subtitle: "同一株植物可以在每个季节反复观察",
                            trailingText: "\(appState.plantObservationSeries.count) 株"
                        )

                        if appState.plantObservations.isEmpty {
                            FreeObservationEmptyState()
                        } else {
                            ForEach(appState.plantObservationSeries) { series in
                                PlantObservationRecordCard(
                                    record: series.latest,
                                    visitCount: series.observations.count
                                ) {
                                    selectedObservation = series.latest
                                }
                            }
                        }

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
            .sheet(item: $selectedObservation) { observation in
                PlantObservationDetailView(
                    record: observation,
                    records: appState.observationTimeline(containing: observation),
                    onRevisit: { selectedRecord in
                        selectedObservation = nil
                        Task { @MainActor in
                            await Task.yield()
                            observationFlowRequest = ObservationFlowRequest(
                                revisitRecord: selectedRecord
                            )
                        }
                    },
                    onDelete: { selectedRecord in
                        appState.deletePlantObservation(id: selectedRecord.id)
                        selectedObservation = nil
                    }
                )
            }
            .fullScreenCover(item: $observationFlowRequest) { request in
                PlantObservationFlowView(revisitRecord: request.revisitRecord)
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
        StatCard(value: "\(appState.plantObservations.count)", label: "观察次数")
        StatCard(value: "\(appState.completedQuestCount)", label: "调查档案")
        StatCard(value: "\(appState.discoveredPlantCount)", label: "发现植物")
    }
}

private struct ObservationFlowRequest: Identifiable {
    let id = UUID()
    let revisitRecord: PlantObservationRecord?
}

private struct FreeObservationEmptyState: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "leaf.circle.fill")
                .font(.system(size: 34))
                .foregroundStyle(PQColor.moss)
                .frame(width: 58, height: 58)
                .background(PQColor.sprout.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
            VStack(alignment: .leading, spacing: 4) {
                Text("还没有自由观察")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text("下次经过一株好奇的植物，不接任务也可以把它记下来。")
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
            }
            Spacer(minLength: 0)
        }
        .paperCard()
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
                    SectionEyebrow(text: "最近探索")
                    Text(quest.title)
                        .font(.title3.bold())
                        .foregroundStyle(PQColor.ink)
                    Text("\(recordedJudgementCount) 条判断 · \(quest.evidence.count) 次现场观察 · 过程可回看")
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

            Label(recordedConclusion, systemImage: "checkmark.seal.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(PQColor.mutedInk)

            if let recordedHostPlant {
                VStack(alignment: .leading, spacing: 4) {
                    Label("知识印记 · 下次复访", systemImage: "arrow.clockwise.circle.fill")
                        .font(.caption.bold())
                        .foregroundStyle(PQColor.terracotta)
                    Text("找到另一株\(recordedHostPlant.name)，先不看名称，尝试说出两个身份特征。提示：\(recordedHostPlant.observationTip)")
                        .font(.caption2)
                        .foregroundStyle(PQColor.mutedInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PQColor.sageSurface.opacity(0.56), in: RoundedRectangle(cornerRadius: 15))
            }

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

private enum CodexFilter: String, CaseIterable, Identifiable {
    case all
    case seen
    case learning
    case unseen

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "全部"
        case .seen: "已遇见"
        case .learning: "学习中"
        case .unseen: "未遇见"
        }
    }
}

private struct PlantLibraryView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedPlant: PlantProfile?
    @State private var searchText = ""
    @State private var showsSearch = false
    @State private var filter: CodexFilter = .all

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        codexHeader

                        PlantLibraryProgressCard(
                            unlocked: appState.discoveredPlantCount,
                            total: SampleContent.plants.count
                        )

                        if showsSearch {
                            HStack(spacing: 9) {
                                Image(systemName: "magnifyingglass")
                                    .foregroundStyle(PQColor.moss)
                                TextField("搜索校园植物", text: $searchText)
                                    .textInputAutocapitalization(.never)
                                if !searchText.isEmpty {
                                    Button {
                                        searchText = ""
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(PQColor.mutedInk)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 13)
                            .frame(minHeight: 44)
                            .background(PQColor.parchment.opacity(0.84), in: Capsule())
                            .overlay {
                                Capsule().stroke(PQColor.forest.opacity(0.10), lineWidth: 1)
                            }
                        }

                        HStack(alignment: .firstTextBaseline) {
                            Text("图鉴墙")
                                .font(.title2.bold())
                                .foregroundStyle(PQColor.ink)
                            Spacer(minLength: 8)
                            Text("\(visiblePlants.count) / \(SampleContent.plants.count)")
                                .font(.caption.bold().monospacedDigit())
                                .foregroundStyle(PQColor.mutedInk)
                        }

                        if visiblePlants.isEmpty {
                            CodexEmptyState()
                        } else {
                            LazyVGrid(
                                columns: [
                                    GridItem(.flexible(minimum: 0), spacing: 12),
                                    GridItem(.flexible(minimum: 0), spacing: 12)
                                ],
                                spacing: 12
                            ) {
                                ForEach(visiblePlants) { plant in
                                    let progress = codexProgress(for: plant)
                                    Button {
                                        selectedPlant = plant
                                        HapticFeedback.selection()
                                    } label: {
                                        CodexPlantCard(
                                            plant: plant,
                                            progress: progress
                                        )
                                    }
                                    .buttonStyle(CodexPlantCardButtonStyle())
                                    .transition(
                                        reduceMotion
                                            ? .opacity
                                            : .asymmetric(
                                                insertion: .opacity.combined(with: .scale(scale: 0.97)),
                                                removal: .opacity
                                            )
                                    )
                                    .accessibilityIdentifier("codex-plant-card-\(plant.id)")
                                }
                            }
                        }
                    }
                    .frame(maxWidth: PQLayout.contentMaxWidth)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, PQLayout.screenPadding)
                    .padding(.vertical, PQSpacing.lg)
                }
            }
            .sheet(item: $selectedPlant) { plant in
                PlantDetailView(
                    plant: plant,
                    evidencePhotoPaths: appState.evidencePhotoPaths,
                    observationRecords: appState.plantObservations.filter {
                        $0.hypothesisPlantID == plant.id
                    },
                    legacyIdentityConfirmed: appState.hasDiscoveredPlant(plant.id)
                )
                .presentationDetents([.height(560), .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(30)
                .presentationBackground(PQColor.fieldPaper)
            }
        }
    }

    private var visiblePlants: [PlantProfile] {
        SampleContent.plants.filter { plant in
            let matchesSearch = searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || plant.name.localizedCaseInsensitiveContains(searchText)
                || plant.scientificName.localizedCaseInsensitiveContains(searchText)
            let progress = codexProgress(for: plant)
            let matchesFilter: Bool = switch filter {
            case .all: true
            case .seen: progress.hasBeenSeen
            case .learning: progress.isConfirmed && progress.learnedCount < CodexKnowledgeTopic.allCases.count
            case .unseen: !progress.hasBeenSeen
            }
            return matchesSearch && matchesFilter
        }
    }

    private var codexHeader: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("植物图鉴")
                    .font(.system(.largeTitle, design: .serif, weight: .bold))
                    .tracking(-0.5)
                    .foregroundStyle(PQColor.ink)
                HStack(spacing: 7) {
                    Image(systemName: "leaf.fill")
                        .font(.caption.bold())
                    Text("遇见先记录")
                    Text("·")
                    Image(systemName: "lock.open.fill")
                        .font(.caption.bold())
                    Text("逐步解锁习性")
                }
                .font(.caption)
                .foregroundStyle(PQColor.moss)
            }
            Spacer(minLength: 0)
            HStack(spacing: 9) {
                Button {
                    withAnimation(reduceMotion ? nil : PQMotion.selection) {
                        showsSearch.toggle()
                    }
                    HapticFeedback.selection()
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.headline.bold())
                        .foregroundStyle(PQColor.ink)
                        .frame(width: 44, height: 44)
                        .background(PQColor.parchment.opacity(0.86), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("搜索植物")

                Menu {
                    Picker("筛选图鉴", selection: $filter) {
                        ForEach(CodexFilter.allCases) { filter in
                            Text(filter.title).tag(filter)
                        }
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.headline.bold())
                        .foregroundStyle(PQColor.ink)
                        .frame(width: 44, height: 44)
                        .background(PQColor.parchment.opacity(0.86), in: Circle())
                }
                .accessibilityLabel("筛选图鉴")
            }
        }
    }

    private func codexProgress(for plant: PlantProfile) -> PlantCodexProgress {
        let records = appState.plantObservations.filter {
            $0.hypothesisPlantID == plant.id
        }
        let confirmedRecords = records.filter(\.identityConfirmed)
        let legacyConfirmed = appState.hasDiscoveredPlant(plant.id)
        let confirmedCount = max(confirmedRecords.count, legacyConfirmed ? 1 : 0)
        let learnedTopics = learnedKnowledgeTopics(
            from: confirmedRecords,
            legacyConfirmed: legacyConfirmed
        )
        return PlantCodexProgress(
            observationCount: max(records.count, legacyConfirmed ? 1 : 0),
            confirmedCount: confirmedCount,
            learnedTopics: learnedTopics,
            hasBeenSeen: !records.isEmpty || legacyConfirmed
        )
    }
}

enum CodexKnowledgeTopic: String, CaseIterable, Hashable {
    case identity
    case leaf
    case bark
    case flowerFruit
    case season
    case habitat
    case comparison

    var title: String {
        switch self {
        case .identity: "身份"
        case .leaf: "叶片"
        case .bark: "树皮"
        case .flowerFruit: "花果"
        case .season: "季节"
        case .habitat: "生境"
        case .comparison: "比较"
        }
    }
}

private func learnedKnowledgeTopics(
    from records: [PlantObservationRecord],
    legacyConfirmed: Bool
) -> Set<CodexKnowledgeTopic> {
    guard legacyConfirmed || records.contains(where: \.identityConfirmed) else {
        return []
    }

    var topics: Set<CodexKnowledgeTopic> = [.identity]
    let observedTraits = Set(records.flatMap { $0.traitObservations.keys })
    let leafTraits = Set([
        PlantRecognitionTrait.leafShape.rawValue,
        PlantRecognitionTrait.leafMargin.rawValue,
        PlantRecognitionTrait.leafArrangement.rawValue,
        PlantRecognitionTrait.leafVein.rawValue
    ])

    if observedTraits.intersection(leafTraits).count >= 2 {
        topics.insert(.leaf)
    }
    if observedTraits.contains(PlantRecognitionTrait.bark.rawValue) {
        topics.insert(.bark)
    }
    if records.contains(where: { record in
        record.recordedPhenologyMarkers.contains { $0.category == .flowerAndFruit }
    }) {
        topics.insert(.flowerFruit)
    }
    if records.contains(where: { !$0.recordedPhenologyMarkers.isEmpty }) {
        topics.insert(.season)
    }
    if records.contains(where: {
        !$0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && $0.note != "完成植物身份判断"
    }) {
        topics.insert(.habitat)
    }
    if observedTraits.intersection(leafTraits).count >= 3 {
        topics.insert(.comparison)
    }
    return topics
}

private struct PlantCodexProgress: Equatable {
    let observationCount: Int
    let confirmedCount: Int
    let learnedTopics: Set<CodexKnowledgeTopic>
    let hasBeenSeen: Bool

    var isConfirmed: Bool { learnedTopics.contains(.identity) }
    var learnedCount: Int { learnedTopics.count }
    var progress: Double {
        Double(learnedCount) / Double(CodexKnowledgeTopic.allCases.count)
    }
}

private struct CodexEmptyState: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "leaf.circle")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(PQColor.moss)
            Text("还没有现场记录")
                .font(.headline)
                .foregroundStyle(PQColor.ink)
            Text("在探索里遇见一株植物，它会出现在这里。")
                .font(.caption)
                .foregroundStyle(PQColor.mutedInk)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .paperCard()
    }
}

private struct CodexBotanicalIllustration: View {
    let plant: PlantProfile

    private var accent: Color {
        switch plant.id {
        case "ginkgo":
            PQColor.sunlight
        case "cherry", "magnolia", "southern-magnolia", "crape-myrtle", "chinese-flowering-crabapple":
            PQColor.terracotta
        case "deodar-cedar", "dawn-redwood":
            PQColor.sky
        default:
            PQColor.moss
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    PQColor.sageSurface.opacity(0.88),
                    PQColor.parchment.opacity(0.94)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(accent.opacity(0.12))
                .frame(width: 150, height: 150)
                .offset(x: 54, y: -36)

            illustration
                .foregroundStyle(accent)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 136)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    @ViewBuilder
    private var illustration: some View {
        CodexVariantIllustration(
            accent: accent,
            variant: illustrationVariant
        )
    }

    private var illustrationVariant: Int {
        switch plant.id {
        case "chinese-elm": 0
        case "plane-tree": 1
        case "ginkgo": 2
        case "magnolia": 3
        case "camphor": 4
        case "osmanthus": 5
        case "privet": 6
        case "loquat": 7
        case "cherry": 8
        case "weeping-willow": 9
        case "goldenrain-tree": 10
        case "purpleleaf-plum": 11
        case "japanese-maple": 12
        case "deodar-cedar": 13
        case "dawn-redwood": 14
        case "southern-magnolia": 15
        case "chinese-flowering-crabapple": 16
        case "crape-myrtle": 17
        case "chinese-holly": 18
        case "oleander": 19
        default: 20
        }
    }
}

private struct CodexVariantIllustration: View {
    let accent: Color
    let variant: Int

    @ViewBuilder
    var body: some View {
        switch variant % 5 {
        case 0:
            CodexLeafSprigIllustration(accent: accent, variant: variant)
        case 1:
            CodexFanLeafIllustration(accent: accent, variant: variant)
        case 2:
            CodexFlowerBranchIllustration(accent: accent, variant: variant)
        case 3:
            CodexNeedleBranchIllustration(accent: accent, variant: variant)
        default:
            CodexBerryBranchIllustration(accent: accent, variant: variant)
        }
    }
}

private struct CodexLeafSprigIllustration: View {
    let accent: Color
    var variant: Int = 0

    var body: some View {
        ZStack {
            Capsule()
                .fill(PQColor.deepCanopy.opacity(0.46))
                .frame(width: 132, height: 5)
                .rotationEffect(.degrees(Double(-20 + variant * 3)))

            Image(systemName: variant.isMultiple(of: 2) ? "leaf.fill" : "leaf")
                .font(.system(size: CGFloat(36 + variant % 8), weight: .medium))
                .offset(x: -34, y: -18)
                .rotationEffect(.degrees(Double(-52 + variant * 4)))
            Image(systemName: variant % 3 == 0 ? "leaf.fill" : "leaf")
                .font(.system(size: CGFloat(44 + variant % 7), weight: .medium))
                .offset(x: 2, y: -4)
                .rotationEffect(.degrees(Double(-16 - variant * 2)))
            Image(systemName: "leaf.fill")
                .font(.system(size: CGFloat(32 + variant % 9), weight: .medium))
                .offset(x: 35, y: 22)
                .rotationEffect(.degrees(Double(20 + variant * 3)))
            Image(systemName: "leaf.fill")
                .font(.system(size: CGFloat(26 + variant % 8), weight: .medium))
                .offset(x: -3, y: 32)
                .rotationEffect(.degrees(Double(150 - variant * 2)))
        }
        .frame(width: 180, height: 115)
    }
}

private struct CodexFanLeafIllustration: View {
    let accent: Color
    var variant: Int = 0

    var body: some View {
        ZStack {
            Capsule()
                .fill(PQColor.deepCanopy.opacity(0.46))
                .frame(width: 5, height: 108)
                .rotationEffect(.degrees(18))
                .offset(y: 18)

            ForEach([-42.0, -22.0, 0.0, 22.0, 42.0], id: \.self) { angle in
                Image(systemName: "leaf.fill")
                    .font(.system(size: CGFloat(34 + variant % 8), weight: .medium))
                    .rotationEffect(.degrees(angle - 90 + Double(variant * 2)))
                    .offset(y: CGFloat(-25 + variant % 7))
                    .rotationEffect(.degrees(angle * 0.18))
            }

            Circle()
                .fill(PQColor.sunlight)
                .frame(width: 15, height: 15)
                .offset(y: 25)
        }
        .frame(width: 180, height: 115)
    }
}

private struct CodexFlowerBranchIllustration: View {
    let accent: Color
    var variant: Int = 0

    var body: some View {
        ZStack {
            Capsule()
                .fill(PQColor.deepCanopy.opacity(0.46))
                .frame(width: 150, height: 5)
                .rotationEffect(.degrees(-14))

            flower(at: CGPoint(x: -48, y: -20 + CGFloat(variant % 6)), scale: 0.9)
            flower(at: CGPoint(x: 2, y: -2), scale: CGFloat(1.0 + Double(variant % 4) * 0.06))
            flower(at: CGPoint(x: 46, y: 22 - CGFloat(variant % 5)), scale: 0.78)
        }
        .frame(width: 180, height: 115)
    }

    private func flower(at point: CGPoint, scale: CGFloat) -> some View {
        ZStack {
            ForEach(0..<5, id: \.self) { index in
                Capsule()
                    .fill(accent.opacity(0.84))
                    .frame(width: 12, height: 28)
                    .offset(y: -14)
                    .rotationEffect(.degrees(Double(index) * 72))
            }
            Circle()
                .fill(PQColor.sunlight)
                .frame(width: 13, height: 13)
        }
        .scaleEffect(scale)
        .offset(x: point.x, y: point.y)
    }
}

private struct CodexNeedleBranchIllustration: View {
    let accent: Color
    var variant: Int = 0

    var body: some View {
        ZStack {
            Capsule()
                .fill(PQColor.deepCanopy.opacity(0.52))
                .frame(width: 148, height: 6)
                .rotationEffect(.degrees(-18))

            ForEach(0..<7, id: \.self) { index in
                Capsule()
                    .fill(accent.opacity(0.82))
                    .frame(width: CGFloat(4 + variant % 3), height: CGFloat(27 + variant % 9))
                    .rotationEffect(.degrees(Double(index % 2 == 0 ? -28 : 28) + Double(variant)))
                    .offset(x: CGFloat(index - 3) * 20, y: CGFloat(index - 3) * -7)
            }
        }
        .frame(width: 180, height: 115)
    }
}

private struct CodexBerryBranchIllustration: View {
    let accent: Color
    let variant: Int

    var body: some View {
        ZStack {
            Capsule()
                .fill(PQColor.deepCanopy.opacity(0.48))
                .frame(width: 148, height: 5)
                .rotationEffect(.degrees(Double(-12 + variant)))

            ForEach(0..<4, id: \.self) { index in
                Image(systemName: index.isMultiple(of: 2) ? "leaf.fill" : "circle.fill")
                    .font(.system(size: CGFloat(26 + (variant + index) % 10), weight: .medium))
                    .foregroundStyle(index.isMultiple(of: 2) ? accent : PQColor.terracotta)
                    .offset(
                        x: CGFloat(index - 2) * 30,
                        y: CGFloat((index % 2) * 28 - 20)
                    )
                    .rotationEffect(.degrees(Double(variant * 3 + index * 14)))
            }
        }
        .frame(width: 180, height: 115)
    }
}

private struct CodexPlantCard: View {
    let plant: PlantProfile
    let progress: PlantCodexProgress

    private var accent: Color {
        if !progress.hasBeenSeen { return PQColor.mutedInk.opacity(0.42) }
        if !progress.isConfirmed { return PQColor.sky }
        return progress.learnedCount >= 4 ? PQColor.terracotta : PQColor.moss
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ZStack(alignment: .topTrailing) {
                CodexBotanicalIllustration(plant: plant)
                    .saturation(progress.isConfirmed ? 1 : 0.38)
                    .opacity(progress.hasBeenSeen ? 1 : 0.32)
                    .frame(maxWidth: .infinity)
                    .clipped()

                if !progress.hasBeenSeen {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(PQColor.parchment.opacity(0.56))
                    Image(systemName: "questionmark")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(PQColor.mutedInk.opacity(0.65))
                }

                Image(systemName: progress.isConfirmed ? "checkmark.seal.fill" : progress.hasBeenSeen ? "questionmark" : "lock.fill")
                    .font(.caption.bold())
                    .foregroundStyle(progress.isConfirmed ? .white : PQColor.ink.opacity(0.68))
                    .frame(width: 30, height: 30)
                    .background(
                        progress.isConfirmed ? accent : PQColor.parchment.opacity(0.88),
                        in: Circle()
                    )
                    .padding(9)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(progress.isConfirmed ? plant.name : progress.hasBeenSeen ? "待确认植物" : "未遇见")
                    .font(.headline.bold())
                    .foregroundStyle(PQColor.ink)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    if progress.isConfirmed {
                        Text("已学 \(progress.learnedCount)/\(CodexKnowledgeTopic.allCases.count)")
                            .monospacedDigit()
                    } else if progress.hasBeenSeen {
                        Text("已记录 · 待确认")
                    } else {
                        Text("遇见后解锁")
                    }
                    Spacer(minLength: 0)
                }
                .font(.caption2.bold())
                .foregroundStyle(accent)

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(accent.opacity(0.14))
                        Capsule()
                            .fill(accent)
                            .frame(width: proxy.size.width * progress.progress)
                    }
                }
                .frame(height: 5)
                .opacity(progress.isConfirmed ? 1 : 0.45)
            }
            .padding(.horizontal, 11)
            .padding(.bottom, 12)
        }
        .background(PQColor.fieldPaper.opacity(0.92), in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 23, style: .continuous)
                .stroke(accent.opacity(progress.hasBeenSeen ? 0.48 : 0.18), lineWidth: progress.isConfirmed ? 1.4 : 1)
        }
        .shadow(color: PQColor.ink.opacity(0.07), radius: 10, y: 5)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            progress.isConfirmed
                ? "\(plant.name)，已学习 \(progress.learnedCount) 个知识点"
                : progress.hasBeenSeen ? "待确认植物，已有现场记录" : "未遇见植物"
        )
    }
}

private struct CodexPlantCardButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .brightness(configuration.isPressed ? -0.018 : 0)
            .animation(reduceMotion ? nil : PQMotion.press, value: configuration.isPressed)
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
                Text("已遇见 \(unlocked) / \(total) 种植物")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text(
                    unlocked == 0
                        ? "从校园里遇见一株，图鉴就会为它留一页。"
                        : "每学会一个特征，植物卡就多亮起一格。"
                )
                .font(.caption)
                .foregroundStyle(PQColor.mutedInk)
                ProgressView(value: progress)
                    .tint(PQColor.moss)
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
        .accessibilityLabel("已现场记录 \(unlocked) / \(total) 种植物")
    }
}

private struct PlantArchiveThumbnail: View {
    let plant: PlantProfile
    let isObserved: Bool

    var body: some View {
        ZStack {
            PlantArtwork(plant: plant)
            LinearGradient(
                colors: [.clear, PQColor.ink.opacity(0.36)],
                startPoint: .center,
                endPoint: .bottom
            )
            Image(systemName: isObserved ? "checkmark.seal.fill" : "book.closed.fill")
                .font(.caption.bold())
                .foregroundStyle(.white)
                .padding(7)
                .background(
                    (isObserved ? PQColor.forestSolid : PQColor.sky).opacity(0.86),
                    in: Circle()
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(7)
        }
        .frame(width: 88, height: 88)
        .clipShape(RoundedRectangle(cornerRadius: 19))
        .overlay {
            RoundedRectangle(cornerRadius: 19)
                .stroke(.white.opacity(0.34), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

private struct PlantDetailView: View {
    let plant: PlantProfile
    let evidencePhotoPaths: [String: String]
    let observationRecords: [PlantObservationRecord]
    let legacyIdentityConfirmed: Bool

    @Environment(\.dismiss) private var dismiss

    private var confirmedRecords: [PlantObservationRecord] {
        observationRecords.filter { $0.identityConfirmed }
    }

    private var identityIsConfirmed: Bool {
        legacyIdentityConfirmed || !confirmedRecords.isEmpty
    }

    private var effectiveObservationCount: Int {
        max(observationRecords.count, legacyIdentityConfirmed ? 1 : 0)
    }

    private var effectiveConfirmedCount: Int {
        max(confirmedRecords.count, legacyIdentityConfirmed ? 1 : 0)
    }

    private var learnedTopics: Set<CodexKnowledgeTopic> {
        learnedKnowledgeTopics(
            from: confirmedRecords,
            legacyConfirmed: legacyIdentityConfirmed
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        ZStack(alignment: .bottomLeading) {
                            CodexBotanicalIllustration(plant: plant)
                                .frame(maxWidth: .infinity)
                                .frame(height: 292)
                                .clipped()

                            LinearGradient(
                                colors: [.clear, PQColor.ink.opacity(0.82)],
                                startPoint: .center,
                                endPoint: .bottom
                            )

                            VStack(alignment: .leading, spacing: 5) {
                                Text(identityIsConfirmed ? "FIELD SPECIMEN" : "FIELD NOTE")
                                    .font(.caption2.bold())
                                    .tracking(1.4)
                                    .foregroundStyle(PQColor.sunlight)
                                Text(identityIsConfirmed ? plant.name : "待确认植物")
                                    .font(.system(.largeTitle, design: .serif, weight: .bold))
                                    .foregroundStyle(.white)
                                Text(
                                    identityIsConfirmed
                                        ? plant.scientificName
                                        : "先记录，再确认身份"
                                )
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
                            .accessibilityLabel(
                                identityIsConfirmed
                                    ? "\(plant.name)，\(plant.scientificName)"
                                    : "待确认植物"
                            )

                        PlantKnowledgeProgressCard(
                            observationCount: effectiveObservationCount,
                            confirmedCount: effectiveConfirmedCount,
                            learnedCount: learnedTopics.count
                        )

                        Text(
                            identityIsConfirmed
                                ? plant.summary
                                : "这株植物已经留下现场记录。完成身份观察后，叶形与习性信息会逐步解锁。"
                        )
                            .font(.headline)
                            .foregroundStyle(PQColor.forest)
                            .padding(.horizontal, 2)

                        if learnedTopics.contains(.leaf) {
                            PlantTraitGrid(plant: plant)
                        } else {
                            PlantLockedKnowledgeCard(title: "叶片特征", level: "记录两项叶片特征后解锁")
                        }
                        PlantObservationGallery(
                            plant: plant,
                            evidencePhotoPaths: evidencePhotoPaths
                        )

                        knowledgeSection(
                            title: "叶片",
                            symbol: "leaf.fill",
                            text: plant.leaf,
                            topic: .leaf
                        )
                        knowledgeSection(
                            title: "树皮",
                            symbol: "tree.fill",
                            text: plant.bark,
                            topic: .bark
                        )
                        knowledgeSection(
                            title: "花与果实",
                            symbol: "camera.macro",
                            text: plant.flowerFruit,
                            topic: .flowerFruit
                        )
                        knowledgeSection(
                            title: "季节变化",
                            symbol: "calendar",
                            text: plant.season,
                            topic: .season
                        )
                        knowledgeSection(
                            title: "校园生境",
                            symbol: "location.fill",
                            text: plant.habitat,
                            topic: .habitat
                        )
                        knowledgeSection(
                            title: "相似植物比较",
                            symbol: "square.on.square",
                            text: plant.comparison,
                            topic: .comparison
                        )
                        if learnedTopics.contains(.season) {
                            ObservationTipCard(text: plant.observationTip)
                        }
                        if learnedTopics.contains(.comparison) {
                            RelatedQuestSection(questIDs: plant.relatedQuestIDs)
                        }
                    }
                        .frame(maxWidth: PQLayout.contentMaxWidth)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.horizontal, PQLayout.screenPadding)
                    .padding(.vertical, PQSpacing.lg)
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func knowledgeSection(
        title: String,
        symbol: String,
        text: String,
        topic: CodexKnowledgeTopic
    ) -> some View {
        if learnedTopics.contains(topic) {
            PlantFactSection(title: title, symbol: symbol, text: text)
        } else {
            PlantLockedKnowledgeCard(
                title: title,
                level: "学会\(topic.title)相关观察后解锁"
            )
        }
    }
}

private struct PlantKnowledgeProgressCard: View {
    let observationCount: Int
    let confirmedCount: Int
    let learnedCount: Int

    private var knowledgeTotal: Int { CodexKnowledgeTopic.allCases.count }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(PQColor.forest.opacity(0.12), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: CGFloat(learnedCount) / CGFloat(knowledgeTotal))
                    .stroke(
                        PQColor.terracotta,
                        style: StrokeStyle(lineWidth: 6, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                Text("\(learnedCount)")
                    .font(.caption.bold().monospacedDigit())
                    .foregroundStyle(PQColor.forest)
            }
            .frame(width: 54, height: 54)

            VStack(alignment: .leading, spacing: 3) {
                Text(
                    confirmedCount > 0
                        ? "已确认 · 学会 \(learnedCount) / \(knowledgeTotal) 个知识点"
                        : "暂时记录 · 等待确认"
                )
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text(
                    observationCount == 0
                        ? "第一次遇见 · 现场记录"
                        : "现场记录 \(observationCount) 条 · 可继续学习"
                )
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(
            LinearGradient(
                colors: [PQColor.sproutSurface, PQColor.skySurface.opacity(0.72)],
                startPoint: .leading,
                endPoint: .trailing
            ),
            in: RoundedRectangle(cornerRadius: 20)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .stroke(PQColor.forest.opacity(0.10), lineWidth: 1)
        }
    }
}

private struct PlantLockedKnowledgeCard: View {
    let title: String
    let level: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.fill")
                .font(.headline)
                .foregroundStyle(PQColor.mutedInk)
                .frame(width: 38, height: 38)
                .background(PQColor.mutedInk.opacity(0.10), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text(level)
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PQColor.parchment.opacity(0.72), in: RoundedRectangle(cornerRadius: 19))
        .overlay {
            RoundedRectangle(cornerRadius: 19)
                .stroke(PQColor.forest.opacity(0.08), lineWidth: 1)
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
