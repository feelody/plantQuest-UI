import SwiftUI
import UIKit

struct JournalCaseDetailView: View {
    let quest: Quest
    let session: QuestSession?
    let legacyPhotoPaths: [String: String]

    @AppStorage("saveLocationWithEvidence") private var saveLocationWithEvidence = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var selectedPhoto: JournalPhotoSelection?

    var body: some View {
        ZStack {
            PaperBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: PQSpacing.lg) {
                    dossierHero
                    conclusionSection
                    evidenceSection
                    reasoningSection

                    if quest.template == .seasonalRevisit {
                        seasonalComparisonSection
                    }
                    if quest.template == .lookalikeComparison {
                        traitComparisonSection
                    }

                    growthSection
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, PQSpacing.md)
                .padding(.bottom, PQSpacing.xl)
            }
        }
        .navigationTitle("调查档案")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selectedPhoto) { selection in
            JournalPhotoViewer(selection: selection)
        }
    }

    private var dossierHero: some View {
        ZStack(alignment: .bottomLeading) {
            JournalHeroImage(
                photoPath: firstPhotoPath,
                fallbackImageName: fallbackImageName,
                symbol: quest.symbol
            )

            LinearGradient(
                colors: [.clear, PQColor.ink.opacity(0.90)],
                startPoint: .center,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(quest.caseNumber)
                        .font(.caption.bold().monospacedDigit())
                    Spacer()
                    Label("已归档", systemImage: "checkmark.seal.fill")
                        .font(.caption.bold())
                }
                .foregroundStyle(.white.opacity(0.88))

                Spacer()

                Text(quest.title)
                    .font(.system(.largeTitle, design: .serif, weight: .bold))
                Text(quest.hook)
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.86))
            }
            .foregroundStyle(.white)
            .padding(PQSpacing.md)
        }
        .frame(height: 300)
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .overlay(alignment: .bottomTrailing) {
            Text("调查完成")
                .font(.caption.bold())
                .foregroundStyle(PQColor.terracotta)
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(PQColor.parchment, in: Capsule())
                .rotationEffect(.degrees(-5))
                .padding(PQSpacing.md)
        }
        .accessibilityElement(children: .combine)
    }

    private var conclusionSection: some View {
        JournalSection(title: "档案结论", eyebrow: "CASE FINDING") {
            VStack(alignment: .leading, spacing: PQSpacing.md) {
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: selectedSuspect?.symbol ?? "questionmark")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 58, height: 58)
                        .background(PQColor.forestSolid, in: Circle())

                    VStack(alignment: .leading, spacing: 4) {
                        Text("最可能：\(selectedSuspect?.name ?? "仍需调查")")
                            .font(.title3.bold())
                            .foregroundStyle(PQColor.ink)
                        Text(confidenceText)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(PQColor.forest)
                        Text("这是当前证据支持的最合理解释，后续观察仍可以修正。")
                            .font(.caption)
                            .foregroundStyle(PQColor.mutedInk)
                    }
                }

                Divider()

                LazyVGrid(
                    columns: detailColumns,
                    alignment: .leading,
                    spacing: 12
                ) {
                    JournalMetadata(
                        symbol: "calendar",
                        title: completedDateText,
                        caption: "归档时间"
                    )
                    JournalMetadata(
                        symbol: investigationModeSymbol,
                        title: investigationModeText,
                        caption: "调查方式"
                    )
                    if saveLocationWithEvidence {
                        JournalMetadata(
                            symbol: "mappin.and.ellipse",
                            title: quest.location,
                            caption: "调查地点"
                        )
                    }
                    if let hostPlant {
                        JournalMetadata(
                            symbol: "leaf.fill",
                            title: hostPlant.name,
                            caption: quest.template == .identityAndDamage
                                ? "受害植物"
                                : "观察植物"
                        )
                    }
                }
            }
        }
    }

    private var evidenceSection: some View {
        JournalSection(title: "现场证据", eyebrow: "EVIDENCE") {
            LazyVGrid(columns: evidenceColumns, spacing: PQSpacing.sm) {
                ForEach(quest.evidence) { evidence in
                    JournalEvidenceCard(
                        evidence: evidence,
                        photoPath: photoPath(for: evidence.id),
                        observation: session?.evidenceObservation(for: evidence.id),
                        relation: relation(for: evidence.id)
                    ) {
                        guard let path = photoPath(for: evidence.id) else { return }
                        selectedPhoto = JournalPhotoSelection(
                            id: evidence.id,
                            title: evidence.title,
                            finding: session?.evidenceObservation(for: evidence.id)
                                ?? evidence.finding,
                            path: path
                        )
                    }
                }
            }
        }
    }

    private var reasoningSection: some View {
        JournalSection(title: "推理过程", eyebrow: "REASONING") {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(quest.suspects.enumerated()), id: \.element.id) { index, suspect in
                    JournalSuspectRow(
                        suspect: suspect,
                        disposition: session?.disposition(for: suspect.id)
                            ?? .needsMoreEvidence,
                        isConclusion: suspect.id == session?.selectedSuspectID
                    )

                    if index < quest.suspects.count - 1 {
                        Divider()
                            .padding(.leading, 48)
                    }
                }
            }
            .padding(.horizontal, PQSpacing.md)
            .background(
                PQColor.paper.opacity(0.55),
                in: RoundedRectangle(cornerRadius: 20)
            )
        }
    }

    private var seasonalComparisonSection: some View {
        JournalSection(title: "季节变化", eyebrow: "SEASONAL REVISIT") {
            VStack(alignment: .leading, spacing: PQSpacing.sm) {
                HStack(spacing: PQSpacing.sm) {
                    JournalComparisonPhoto(
                        imageName: "SpringBudBaseline",
                        photoPath: nil,
                        label: "上次记录"
                    )
                    JournalComparisonPhoto(
                        imageName: nil,
                        photoPath: firstPhotoPath,
                        label: "本次观察"
                    )
                }

                Label(
                    "使用同一株植物的芽位、芽鳞和光照线索进行前后对照",
                    systemImage: "arrow.left.and.right"
                )
                .font(.caption)
                .foregroundStyle(PQColor.mutedInk)

                if let finding = session?.seasonalChangeFinding {
                    HStack(alignment: .top, spacing: 11) {
                        Image(systemName: finding.symbol)
                            .foregroundStyle(finding.color)
                            .frame(width: 30, height: 30)
                            .background(finding.color.opacity(0.12), in: Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text("叠层发现：\(finding.title)")
                                .font(.headline)
                                .foregroundStyle(PQColor.ink)
                            Text(finding.detail)
                                .font(.caption)
                                .foregroundStyle(PQColor.mutedInk)
                        }
                    }
                    .padding(12)
                    .background(
                        finding.color.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 16)
                    )
                }
            }
        }
    }

    private var traitComparisonSection: some View {
        JournalSection(title: "样本对照记录", eyebrow: "COMPARE BOARD") {
            VStack(spacing: 0) {
                ForEach(Array(quest.evidence.enumerated()), id: \.element.id) { index, evidence in
                    HStack(spacing: 11) {
                        Image(systemName: evidence.symbol)
                            .foregroundStyle(PQColor.forest)
                            .frame(width: 34, height: 34)
                            .background(PQColor.sprout.opacity(0.16), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(evidence.title)
                                .font(.subheadline.bold())
                                .foregroundStyle(PQColor.ink)
                            Text(traitFinding(for: evidence.id).title)
                                .font(.caption)
                                .foregroundStyle(traitFinding(for: evidence.id).color)
                        }
                        Spacer()
                        Image(systemName: traitFinding(for: evidence.id).symbol)
                            .foregroundStyle(traitFinding(for: evidence.id).color)
                    }
                    .padding(.vertical, 11)

                    if index < quest.evidence.count - 1 {
                        Divider()
                            .padding(.leading, 45)
                    }
                }
            }
        }
    }

    private var growthSection: some View {
        JournalSection(title: "本次成长", eyebrow: "FIELD PROGRESS") {
            HStack(spacing: PQSpacing.md) {
                AchievementMedallion(
                    achievement: completionAchievement,
                    isUnlocked: true,
                    size: 82
                )

                VStack(alignment: .leading, spacing: 5) {
                    Text(completionAchievement.title)
                        .font(.title3.bold())
                        .foregroundStyle(PQColor.ink)
                    Text(completionAchievement.description)
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                    Label(
                        "+\(session?.awardedExperience ?? estimatedExperience) XP",
                        systemImage: "sparkles"
                    )
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(PQColor.terracotta)
                }
            }
        }
    }

    private var detailColumns: [GridItem] {
        dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible()), GridItem(.flexible())]
    }

    private var evidenceColumns: [GridItem] {
        horizontalSizeClass == .regular && !dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible()), GridItem(.flexible())]
            : [GridItem(.flexible())]
    }

    private var selectedSuspect: Suspect? {
        let suspectID = session?.selectedSuspectID ?? quest.recommendedSuspectID
        return quest.suspects.first { $0.id == suspectID }
    }

    private var hostPlant: PlantProfile? {
        guard let plantID = session?.selectedHostPlantID ?? quest.recommendedHostPlantID else {
            return nil
        }
        return SampleContent.plants.first { $0.id == plantID }
    }

    private var confidenceText: String {
        session?.selectedSuspectID == quest.recommendedSuspectID
            ? "判断可信度：\(quest.confidence)"
            : "判断可信度：待补充证据"
    }

    private var completedDateText: String {
        guard let completedAt = session?.completedAt else { return "已完成" }
        return completedAt.formatted(date: .abbreviated, time: .shortened)
    }

    private var investigationModeText: String {
        switch session?.investigationMode {
        case .augmentedReality: "现场 AR"
        case .camera: "镜头观察"
        case .demo, nil: "预置现场"
        }
    }

    private var investigationModeSymbol: String {
        switch session?.investigationMode {
        case .augmentedReality: "arkit"
        case .camera: "camera.fill"
        case .demo, nil: "play.rectangle.fill"
        }
    }

    private var completionAchievement: Achievement {
        AchievementCatalog.all.first { $0.id == quest.completionAchievementID }
            ?? AchievementCatalog.all[0]
    }

    private var estimatedExperience: Int {
        quest.evidence.count * 20
            + 120
            + (quest.template == .seasonalRevisit ? 60 : 0)
    }

    private var firstPhotoPath: String? {
        quest.evidence.lazy.compactMap { photoPath(for: $0.id) }.first
    }

    private var fallbackImageName: String? {
        guard
            let plantID = quest.plantIDs.first,
            let plant = SampleContent.plants.first(where: { $0.id == plantID })
        else { return nil }
        return plant.imageName
    }

    private func photoPath(for evidenceID: String) -> String? {
        JournalArchive.photoPath(
            questID: quest.id,
            evidenceID: evidenceID,
            session: session,
            legacyPhotoPaths: legacyPhotoPaths
        )
    }

    private func relation(for evidenceID: String) -> EvidenceRelation? {
        guard let suspectID = session?.selectedSuspectID else { return nil }
        return session?.assessment(evidenceID: evidenceID, suspectID: suspectID)
    }

    private func traitFinding(for evidenceID: String) -> TraitComparisonFinding {
        session?.traitComparisonFindings?[evidenceID] ?? .needsMoreObservation
    }
}

private struct JournalSection<Content: View>: View {
    let title: String
    let eyebrow: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: PQSpacing.md) {
            VStack(alignment: .leading, spacing: 3) {
                SectionEyebrow(text: eyebrow)
                Text(title)
                    .font(.title2.bold())
                    .foregroundStyle(PQColor.ink)
            }
            content
        }
        .paperCard()
    }
}

private struct JournalHeroImage: View {
    let photoPath: String?
    let fallbackImageName: String?
    let symbol: String

    var body: some View {
        Group {
            if let photoPath, let image = UIImage(contentsOfFile: photoPath) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if let fallbackImageName {
                Image(fallbackImageName)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    PQColor.forestSolid
                    Image(systemName: symbol)
                        .font(.system(size: 112))
                        .foregroundStyle(.white.opacity(0.62))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }
}

private struct JournalMetadata: View {
    let symbol: String
    let title: String
    let caption: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(PQColor.forest)
                .frame(width: 24, height: 24)
                .background(PQColor.sprout.opacity(0.22), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PQColor.ink)
                Text(caption)
                    .font(.caption2)
                    .foregroundStyle(PQColor.mutedInk)
            }
        }
    }
}

private struct JournalEvidenceCard: View {
    let evidence: Evidence
    let photoPath: String?
    let observation: String?
    let relation: EvidenceRelation?
    let onOpenPhoto: () -> Void

    var body: some View {
        Group {
            if photoPath != nil {
                Button(action: onOpenPhoto) {
                    cardContent
                }
                .buttonStyle(.plain)
                .accessibilityHint("打开证据照片大图")
            } else {
                cardContent
            }
        }
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if let photoPath, let image = UIImage(contentsOfFile: photoPath) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        PQColor.sproutSurface
                        Image(systemName: evidence.symbol)
                            .font(.system(size: 42))
                            .foregroundStyle(PQColor.forest)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 170)
            .clipped()

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(evidence.title)
                        .font(.headline)
                        .foregroundStyle(PQColor.ink)
                    Spacer()
                    JournalRelationBadge(relation: relation)
                }

                Text(observation ?? evidence.finding)
                    .font(.subheadline)
                    .foregroundStyle(PQColor.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)

                if photoPath != nil {
                    Label("查看原始证据", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(PQColor.forest)
                } else {
                    Label("本次记录未附照片", systemImage: "text.badge.xmark")
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                }
            }
            .padding(14)
        }
        .background(PQColor.fieldPaper, in: RoundedRectangle(cornerRadius: 20))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .stroke(PQColor.forest.opacity(0.12), lineWidth: 1)
        }
    }
}

private struct JournalRelationBadge: View {
    let relation: EvidenceRelation?

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.caption2.bold())
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(color.opacity(0.10), in: Capsule())
    }

    private var title: String {
        switch relation {
        case .supports: "支持"
        case .conflicts: "冲突"
        case .uncertain: "待确认"
        case nil: "未记录"
        }
    }

    private var symbol: String {
        switch relation {
        case .supports: "checkmark"
        case .conflicts: "minus"
        case .uncertain: "questionmark"
        case nil: "circle.dashed"
        }
    }

    private var color: Color {
        switch relation {
        case .supports: PQColor.forest
        case .conflicts: PQColor.terracotta
        case .uncertain: PQColor.moss
        case nil: PQColor.mutedInk
        }
    }
}

private struct JournalSuspectRow: View {
    let suspect: Suspect
    let disposition: SuspectDisposition
    let isConclusion: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: suspect.symbol)
                .font(.headline)
                .foregroundStyle(isConclusion ? .white : dispositionColor)
                .frame(width: 36, height: 36)
                .background(
                    isConclusion ? PQColor.forestSolid : dispositionColor.opacity(0.10),
                    in: Circle()
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(suspect.name)
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text(suspect.subtitle)
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    .lineLimit(2)
            }

            Spacer(minLength: 8)

            Label(dispositionTitle, systemImage: dispositionSymbol)
                .font(.caption2.bold())
                .foregroundStyle(dispositionColor)
        }
        .padding(.vertical, 12)
    }

    private var dispositionTitle: String {
        if isConclusion { return "最终假设" }
        return switch disposition {
        case .retained: "保留嫌疑"
        case .excluded: "已排除"
        case .needsMoreEvidence: "证据不足"
        }
    }

    private var dispositionSymbol: String {
        if isConclusion { return "checkmark.seal.fill" }
        return switch disposition {
        case .retained: "bookmark.fill"
        case .excluded: "minus.circle.fill"
        case .needsMoreEvidence: "questionmark.circle"
        }
    }

    private var dispositionColor: Color {
        if isConclusion { return PQColor.forest }
        return switch disposition {
        case .retained: PQColor.forest
        case .excluded: PQColor.mutedInk
        case .needsMoreEvidence: PQColor.moss
        }
    }
}

private struct JournalComparisonPhoto: View {
    let imageName: String?
    let photoPath: String?
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Group {
                if let photoPath, let image = UIImage(contentsOfFile: photoPath) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else if let imageName {
                    Image(imageName)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        PQColor.sproutSurface
                        Image(systemName: "camera.macro")
                            .foregroundStyle(PQColor.forest)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 150)
            .clipShape(RoundedRectangle(cornerRadius: 16))

            Text(label)
                .font(.caption.bold())
                .foregroundStyle(PQColor.ink)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct JournalPhotoSelection: Identifiable {
    let id: String
    let title: String
    let finding: String
    let path: String
}

private struct JournalPhotoViewer: View {
    let selection: JournalPhotoSelection

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                VStack(spacing: PQSpacing.md) {
                    Spacer()
                    if let image = UIImage(contentsOfFile: selection.path) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .accessibilityLabel("\(selection.title)证据照片")
                    }
                    Spacer()
                    VStack(alignment: .leading, spacing: 5) {
                        Text(selection.title)
                            .font(.headline)
                        Text(selection.finding)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(PQSpacing.md)
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        dismiss()
                    }
                }
            }
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
        .presentationBackground(.black)
    }
}
