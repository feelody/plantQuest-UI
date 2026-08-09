import SwiftUI
import UIKit

struct PlantRecognitionPrompt: View {
    let isLiveAR: Bool
    let onCapture: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 11) {
                Image(systemName: "leaf.fill")
                    .font(.title2.bold())
                    .foregroundStyle(PQColor.forest)
                    .frame(width: 46, height: 46)
                    .background(PQColor.sprout, in: RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 3) {
                    Text("先认识它，再调查它")
                        .font(.title3.bold())
                    Text(isLiveAR ? "对准整株植物，建立第一条观察记录" : "拍下整株植物和一片清楚的叶子")
                        .font(.subheadline)
                        .foregroundStyle(PQColor.mutedInk)
                }
            }

            Label(
                "拍照后，从校园常见植物中逐项比较",
                systemImage: "camera.viewfinder"
            )
            .font(.caption.weight(.semibold))
            .foregroundStyle(PQColor.moss)

            Button(action: onCapture) {
                Label(
                    isLiveAR ? "拍下这株植物" : "拍下整株植物",
                    systemImage: "camera.fill"
                )
            }
            .buttonStyle(PrimaryActionButtonStyle())
        }
        .padding(18)
        .background(PQColor.elevated.opacity(0.96), in: RoundedRectangle(cornerRadius: 26))
        .overlay {
            RoundedRectangle(cornerRadius: 26)
                .stroke(.white.opacity(0.30), lineWidth: 1)
        }
    }
}

struct PlantRecognitionWorkbench: View {
    let plants: [PlantProfile]
    let selectedPlantID: String?
    let observations: [String: String]
    let photoPath: String?
    let showsDemoPhoto: Bool
    let onSelectPlant: (String) -> Void
    let onRecordTrait: (PlantRecognitionTrait, String) -> Void
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var activeTrait: PlantRecognitionTrait?
    @State private var showsCandidatePicker = false
    @State private var comparisonPlantID: String?

    private var identification: AdaptivePlantIdentification {
        AdaptivePlantIdentification(
            candidates: plants,
            observations: observations,
            selectedPlantID: selectedPlantID
        )
    }

    private var isReady: Bool {
        identification.canConfirmSelection
    }

    private var completedTraitCount: Int {
        identification.observedTraits.count
    }

    var body: some View {
        ScrollView(showsIndicators: true) {
            workbenchContent
                .padding(.bottom, 6)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(PQColor.elevated.opacity(0.98), in: RoundedRectangle(cornerRadius: 28))
        .overlay {
            RoundedRectangle(cornerRadius: 28)
                .stroke(PQColor.forest.opacity(0.18), lineWidth: 1)
        }
        .shadow(color: PQColor.forest.opacity(0.12), radius: 14, y: 7)
        .onAppear {
            showsCandidatePicker = selectedPlantID == nil
            activeTrait = identification.nextTrait
        }
    }

    private var workbenchContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if selectedPlantID == nil || showsCandidatePicker {
                candidateProgressNote
                candidateStrip
                candidatePickerFooter
            } else {
                if isReady {
                    candidateComparison
                    confirmation
                } else {
                    selectedCandidateSummary
                    observationRows
                }
            }
        }
        .padding(17)
    }

    private var candidateProgressNote: some View {
        HStack(spacing: 8) {
            Label("\(plants.count) 个候选", systemImage: "square.stack.3d.up.fill")
            Image(systemName: "arrow.right")
                .font(.caption2.bold())
                .foregroundStyle(PQColor.mutedInk)
            Label(
                completedTraitCount == 0 ? "等待第一条观察" : "已留下 \(completedTraitCount) 条观察",
                systemImage: "eye.fill"
            )
        }
        .font(.caption2.bold().monospacedDigit())
        .foregroundStyle(PQColor.forest)
        .frame(maxWidth: .infinity, minHeight: 40)
        .background(PQColor.sageSurface.opacity(0.58), in: RoundedRectangle(cornerRadius: 13))
        .accessibilityElement(children: .combine)
    }

    private var selectedCandidateSummary: some View {
        HStack(spacing: 10) {
            Image(systemName: "questionmark.circle.fill")
                .font(.title3)
                .foregroundStyle(PQColor.sunlight)
                .frame(width: 36, height: 36)
                .background(PQColor.forestSolid, in: RoundedRectangle(cornerRadius: 11))

            VStack(alignment: .leading, spacing: 2) {
                Text("当前假设")
                    .font(.caption2.bold())
                    .foregroundStyle(PQColor.terracotta)
                Text(plants.first(where: { $0.id == selectedPlantID })?.name ?? "待选择")
                    .font(.subheadline.bold())
                    .foregroundStyle(PQColor.ink)
            }

            Spacer(minLength: 0)

            Text("\(completedTraitCount) 条观察")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(PQColor.mutedInk)

            Button("更换") {
                withAnimation(
                    PQMotion.respectingReduceMotion(
                        reduceMotion,
                        preferred: PQMotion.selection
                    )
                ) {
                    showsCandidatePicker = true
                }
            }
            .font(.caption.bold())
            .buttonStyle(.plain)
            .foregroundStyle(PQColor.forest)
        }
        .padding(10)
        .background(PQColor.sunlight.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                SectionEyebrow(text: "第一步 · 确认植物")
                Text(isReady ? "可以确认它了" : "它可能是哪一种？")
                    .font(.title2.bold())
                    .foregroundStyle(PQColor.ink)
                Text(identification.statusText)
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            if showsDemoPhoto || photoPath != nil {
                Label("照片已载入", systemImage: "photo.fill")
                    .font(.caption2.bold())
                    .foregroundStyle(PQColor.forest)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(PQColor.sprout.opacity(0.18), in: Capsule())
            }
        }
    }

    private var candidateStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("暂时假设")
                .font(.subheadline.bold())
                .foregroundStyle(PQColor.ink)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 9) {
                    ForEach(plants) { plant in
                        candidateButton(for: plant)
                            .frame(width: 166)
                    }
                }
                .scrollTargetLayout()
            }
            .frame(height: 150)
            .scrollTargetBehavior(.viewAligned)
            .accessibilityIdentifier("plantCandidateStrip")
        }
    }

    private func candidateButton(for plant: PlantProfile) -> some View {
        let isSelected = selectedPlantID == plant.id

        return Button {
            // Choosing a hypothesis and leaving the picker are separate
            // decisions. Keeping the cards anchored prevents a tap from
            // unexpectedly replacing the whole panel.
            onSelectPlant(plant.id)
            HapticFeedback.hypothesisChanged()
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                PlantArtwork(plant: plant)
                    .frame(maxWidth: .infinity, minHeight: 68, maxHeight: 82)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(plant.name)
                        .font(.subheadline.bold())
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                    }
                }
                Text(candidateStatus(for: plant))
                    .font(.caption2)
                    .foregroundStyle(isSelected ? .white.opacity(0.78) : PQColor.mutedInk)
            }
            .foregroundStyle(isSelected ? Color.white : PQColor.ink)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? PQColor.forestSolid : PQColor.sageSurface.opacity(0.52),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(
                        isSelected ? PQColor.sunlight.opacity(0.64) : PQColor.forest.opacity(0.10),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("plantCandidate-\(plant.id)")
        .accessibilityLabel("选择\(plant.name)作为暂时假设")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var candidatePickerFooter: some View {
        if let selectedPlant {
            let conflicts = identification.conflictingTraits(for: selectedPlant)

            VStack(alignment: .leading, spacing: 9) {
                if let firstConflict = conflicts.first {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(PQColor.terracotta)
                        Text("有 \(conflicts.count) 项观察与\(selectedPlant.name)不一致")
                            .font(.caption.bold())
                            .foregroundStyle(PQColor.ink)
                        Spacer(minLength: 0)
                    }

                    Button {
                        activeTrait = firstConflict
                        showsCandidatePicker = false
                        HapticFeedback.selection()
                    } label: {
                        Label(
                            "重新核对\(firstConflict.title)",
                            systemImage: "arrow.uturn.backward.circle.fill"
                        )
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(PQColor.terracotta)
                    .accessibilityIdentifier("review-conflicting-trait")
                } else {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(PQColor.moss)
                        Text("\(selectedPlant.name)与已记录特征没有冲突")
                            .font(.caption.bold())
                            .foregroundStyle(PQColor.ink)
                        Spacer(minLength: 0)
                    }

                    Button {
                        activeTrait = identification.nextTrait
                        showsCandidatePicker = false
                        HapticFeedback.selection()
                    } label: {
                        Label(
                            isReady ? "查看对照并确认" : "用这个假设继续",
                            systemImage: "arrow.right.circle.fill"
                        )
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(PQColor.forest)
                    .accessibilityIdentifier("continue-with-hypothesis")
                }
            }
            .padding(11)
            .background(
                (conflicts.isEmpty ? PQColor.sprout : PQColor.terracotta)
                    .opacity(0.10),
                in: RoundedRectangle(cornerRadius: 16)
            )
        } else {
            Label("先选择一个暂时假设", systemImage: "hand.tap.fill")
                .font(.subheadline.bold())
                .foregroundStyle(PQColor.mutedInk)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(
                    PQColor.sageSurface.opacity(0.45),
                    in: RoundedRectangle(cornerRadius: 16)
                )
                .accessibilityIdentifier("choose-hypothesis-prompt")
        }
    }

    private var selectedPlant: PlantProfile? {
        guard let selectedPlantID else { return nil }
        return plants.first { $0.id == selectedPlantID }
    }

    private var observationRows: some View {
        let trait = activeTrait ?? identification.nextTrait ?? .leafShape

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("现在看 \(trait.title)", systemImage: trait.symbol)
                    .font(.subheadline.bold())
                    .foregroundStyle(PQColor.ink)
                Spacer()
                Text("\(identification.viableCandidates.count) 个可能")
                    .font(.caption.monospacedDigit().bold())
                    .foregroundStyle(PQColor.moss)
            }

            if !identification.observedTraits.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(identification.observedTraits) { item in
                            Button {
                                withAnimation(PQMotion.selection) {
                                    activeTrait = item
                                }
                            } label: {
                                Label(item.title, systemImage: "checkmark.circle.fill")
                                    .font(.caption2.bold())
                                    .foregroundStyle(
                                        activeTrait == item ? PQColor.forest : PQColor.moss
                                    )
                                    .padding(.horizontal, 9)
                                    .frame(minHeight: 30)
                                    .background(
                                        activeTrait == item
                                            ? PQColor.sunlight.opacity(0.18)
                                            : PQColor.sprout.opacity(0.12),
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("重新查看\(item.title)观察")
                        }
                    }
                }
            }

            PlantTraitObservationRow(
                trait: trait,
                options: identification.options(for: trait),
                selection: observations[trait.rawValue],
                onSelect: { option in
                    // Trait selection is a high-frequency input. Keep the
                    // options anchored; only the selected state should change.
                    onRecordTrait(trait, option)
                    HapticFeedback.selection()
                }
            )

            Group {
                if let recordedValue = observations[trait.rawValue] {
                    HStack(spacing: 8) {
                        Label(recordedValue, systemImage: "checkmark.circle.fill")
                            .font(.caption.bold())
                            .foregroundStyle(PQColor.forest)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Label("\(remainingCandidateCount) 个候选", systemImage: "square.stack.3d.up.fill")
                            .font(.caption2.bold().monospacedDigit())
                            .foregroundStyle(PQColor.forest)
                    }
                    .padding(.horizontal, 11)
                    .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
                    .background(
                        LinearGradient(
                            colors: [
                                PQColor.sunlight.opacity(0.12),
                                PQColor.sprout.opacity(0.10)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        in: RoundedRectangle(cornerRadius: 14)
                    )
                } else {
                    Color.clear
                        .frame(maxWidth: .infinity, minHeight: 38)
                }
            }

            if observations[trait.rawValue] != nil, !isReady {
                Button {
                    if let nextTrait = identification.nextTrait, nextTrait != trait {
                        activeTrait = nextTrait
                    } else {
                        // All useful traits have been recorded but the current
                        // hypothesis conflicts. Return to the candidate strip
                        // instead of leaving the student at a dead end.
                        showsCandidatePicker = true
                    }
                    HapticFeedback.selection()
                } label: {
                    Label(
                        identification.nextTrait.map { "再看 \($0.title)" } ?? "比较候选",
                        systemImage: identification.nextTrait == nil
                            ? "square.stack.3d.up.fill"
                            : "arrow.right.circle.fill"
                    )
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(.borderedProminent)
                .tint(identification.nextTrait == nil ? PQColor.terracotta : PQColor.moss)
            }
        }
    }

    private func candidateStatus(for plant: PlantProfile) -> String {
        guard completedTraitCount > 0 else {
            return selectedPlantID == plant.id ? "当前假设 · 等待核对" : "先观察再比较"
        }
        let match = identification.match(for: plant)
        if match.conflictingTraits > 0 {
            return "\(match.conflictingTraits) 条冲突"
        }
        return "\(match.matchingTraits) 条吻合"
    }

    private var confirmation: some View {
        VStack(alignment: .leading, spacing: 7) {
            Button(action: onContinue) {
                Label(
                    "确认是\(selectedPlantName)",
                    systemImage: "checkmark.seal.fill"
                )
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .disabled(!isReady)
            .opacity(isReady ? 1 : 0.48)

        }
        .padding(.top, 3)
    }

    private var candidateComparison: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Spacer()
                Text("\(comparisonIndex + 1) / \(rankedCandidates.count)")
                    .font(.caption2.bold().monospacedDigit())
                    .foregroundStyle(PQColor.forest)
            }

            TabView(selection: comparisonSelection) {
                ForEach(Array(rankedCandidates.enumerated()), id: \.element.id) { rank, plant in
                    comparisonCard(for: plant, rank: rank)
                        .tag(plant.id)
                        .padding(.horizontal, 1)
                }
            }
            .frame(height: 184)
            .tabViewStyle(.page(indexDisplayMode: .never))

            HStack(spacing: 6) {
                ForEach(rankedCandidates) { plant in
                    Capsule()
                        .fill(
                            comparisonPlantID == plant.id
                                ? PQColor.forestSolid
                                : PQColor.forest.opacity(0.14)
                        )
                        .frame(
                            width: 22,
                            height: 7
                        )
                        .scaleEffect(
                            x: comparisonPlantID == plant.id ? 1 : 7 / 22,
                            y: 1,
                            anchor: .leading
                        )
                }
            }
            .frame(maxWidth: .infinity)
            .animation(
                reduceMotion ? nil : PQMotion.selection,
                value: comparisonPlantID
            )
            .accessibilityHidden(true)
        }
        .padding(10)
        .background(PQColor.sprout.opacity(0.09), in: RoundedRectangle(cornerRadius: 18))
        .onAppear {
            if comparisonPlantID == nil {
                comparisonPlantID = selectedPlantID ?? rankedCandidates.first?.id
            }
        }
    }

    private var comparisonSelection: Binding<String> {
        Binding(
            get: {
                comparisonPlantID
                    ?? selectedPlantID
                    ?? rankedCandidates.first?.id
                    ?? ""
            },
            set: { newValue in
                comparisonPlantID = newValue
                HapticFeedback.selection()
            }
        )
    }

    private var rankedCandidates: [PlantProfile] {
        identification.rankedCandidates.map(\.plant)
    }

    private var comparisonIndex: Int {
        rankedCandidates.firstIndex { $0.id == comparisonPlantID } ?? 0
    }

    private func comparisonCard(for plant: PlantProfile, rank: Int) -> some View {
        let isSelected = selectedPlantID == plant.id
        let match = identification.match(for: plant)

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 10) {
                PlantArtwork(plant: plant)
                    .frame(width: 50, height: 42)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 11))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(plant.name)
                            .font(.subheadline.bold())
                            .foregroundStyle(PQColor.ink)
                        if rank == 0 {
                            Text("吻合最多")
                                .font(.caption2.bold())
                                .foregroundStyle(PQColor.forest)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(PQColor.leafAccent.opacity(0.30), in: Capsule())
                        }
                    }
                    Text("\(match.matchingTraits) 条吻合 · \(match.conflictingTraits) 条冲突")
                        .font(.caption2.bold().monospacedDigit())
                        .foregroundStyle(PQColor.mutedInk)
                }
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.seal.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? PQColor.forest : PQColor.mutedInk)
            }

            LazyVGrid(
                columns: [GridItem(.flexible()), GridItem(.flexible())],
                spacing: 5
            ) {
                ForEach(identification.observedTraits) { trait in
                    comparisonTraitChip(trait, plant: plant)
                }
            }

            if isSelected {
                Label("当前假设", systemImage: "checkmark.circle.fill")
                    .font(.caption.bold())
                    .foregroundStyle(PQColor.forest)
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .background(
                        PQColor.sprout.opacity(0.18),
                        in: RoundedRectangle(cornerRadius: 11)
                    )
            } else {
                Button {
                    onSelectPlant(plant.id)
                    HapticFeedback.hypothesisChanged()
                } label: {
                    Label("选它", systemImage: "plus.circle.fill")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 34)
                }
                .buttonStyle(.borderedProminent)
                .tint(PQColor.forest)
            }
        }
        .padding(9)
        .background(PQColor.parchment.opacity(0.82), in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(
                    isSelected ? PQColor.forest.opacity(0.45) : PQColor.forest.opacity(0.10),
                    lineWidth: isSelected ? 1.5 : 1
                )
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("candidate-comparison-\(plant.id)")
        .accessibilityLabel(
            "候选\(plant.name)，吻合\(match.matchingTraits)项，冲突\(match.conflictingTraits)项"
        )
    }

    private func comparisonTraitChip(
        _ trait: PlantRecognitionTrait,
        plant: PlantProfile
    ) -> some View {
        let observed = observations[trait.rawValue] ?? "未记录"
        let candidateValue = trait.value(for: plant)
        let matches = observed == candidateValue

        return HStack(spacing: 5) {
            Image(systemName: matches ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.caption.bold())
                .foregroundStyle(matches ? PQColor.moss : PQColor.terracotta)
            Text(trait.title)
                .font(.caption2.bold())
                .foregroundStyle(PQColor.ink)
            Spacer(minLength: 2)
            Text(matches ? "吻合" : "冲突")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(matches ? PQColor.moss : PQColor.terracotta)
        }
        .padding(.horizontal, 7)
        .frame(maxWidth: .infinity, minHeight: 28)
        .background(
            (matches ? PQColor.sprout : PQColor.terracotta)
                .opacity(0.10),
            in: RoundedRectangle(cornerRadius: 9)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("comparison-trait-\(trait.rawValue)-\(plant.id)")
        .accessibilityLabel(
            "\(trait.title)，你的记录是\(observed)，候选特征是\(candidateValue)，\(matches ? "吻合" : "有冲突")"
        )
    }

    private var remainingCandidateCount: Int {
        identification.viableCandidates.count
    }

    private var selectedPlantName: String {
        plants.first { $0.id == selectedPlantID }?.name ?? "这株植物"
    }
}

private struct PlantTraitObservationRow: View {
    let trait: PlantRecognitionTrait
    let options: [String]
    let selection: String?
    let onSelect: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: trait.symbol)
                    .font(.headline.bold())
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(
                        LinearGradient(
                            colors: [PQColor.mossSolid, PQColor.forestSolid],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: RoundedRectangle(cornerRadius: 14)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text("观察挑战 · \(trait.title)")
                        .font(.headline.bold())
                        .foregroundStyle(PQColor.ink)
                    Text(trait.prompt)
                        .font(.caption2)
                        .foregroundStyle(PQColor.mutedInk)
                    Text(trait.shortHint)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(PQColor.moss)
                }
                Spacer(minLength: 0)
            }

            VStack(spacing: 5) {
                ForEach(options, id: \.self) { option in
                    Button {
                        onSelect(option)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: selection == option ? "checkmark.circle.fill" : "circle")
                                .font(.subheadline.bold())
                            Text(option)
                                .font(.caption.weight(.semibold))
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(selection == option ? .white : PQColor.forest)
                        .padding(.horizontal, 11)
                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                        .background(
                            selection == option
                                ? PQColor.forestSolid
                                : PQColor.parchment.opacity(0.74),
                            in: RoundedRectangle(cornerRadius: 12)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            if selection != nil {
                VStack(alignment: .leading, spacing: 4) {
                    Label("解锁一条植物观察法", systemImage: "sparkles")
                        .font(.caption2.bold())
                    Text(trait.learningNote)
                        .font(.caption2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(PQColor.forest)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PQColor.sunlight.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            } else {
                Color.clear
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
        }
        .padding(11)
        .background(
            LinearGradient(
                colors: [PQColor.paper.opacity(0.90), PQColor.sprout.opacity(0.10)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 18)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(PQColor.forest.opacity(0.10), lineWidth: 1)
        }
    }
}

struct PlantRecognitionTopBar: View {
    let isLiveAR: Bool
    let hasPhoto: Bool
    let onBack: () -> Void
    let onReset: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.28), in: Circle())
            }
            .foregroundStyle(.white)
            .accessibilityLabel("返回现场地图")

            VStack(alignment: .leading, spacing: 2) {
                Text("认识植物")
                    .font(.headline.bold())
                Text(isLiveAR ? "现场取景" : (hasPhoto ? "照片已载入" : "准备取景"))
                    .font(.caption)
                    .opacity(0.76)
            }
            .foregroundStyle(.white)

            Spacer()

            Button(action: onReset) {
                Image(systemName: "arrow.counterclockwise")
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.28), in: Circle())
            }
            .foregroundStyle(.white)
            .accessibilityLabel("重新认识植物")

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.28), in: Circle())
            }
            .foregroundStyle(.white)
            .accessibilityLabel("离开案件")
        }
        .padding(.horizontal, PQSpacing.md)
        .safeAreaPadding(.top, 8)
    }
}

struct HostPlantIdentificationWorkbench: View {
    let plants: [PlantProfile]
    let selectedPlantID: String?
    let excludedPlantIDs: Set<String>
    let recommendedPlantID: String?
    let isCompleted: Bool
    let onSelect: (String) -> Void
    let onToggleExclusion: (String) -> Void
    let onComplete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isReady: Bool {
        guard let selectedPlantID else { return false }
        let alternatives = Set(plants.map(\.id)).subtracting([selectedPlantID])
        return alternatives.isSubset(of: excludedPlantIDs)
    }

    private var selectedPlant: PlantProfile? {
        plants.first { $0.id == selectedPlantID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PQSpacing.md) {
            VStack(alignment: .leading, spacing: 4) {
                SectionEyebrow(text: "第一步 · 认识宿主植物")
                Text("先确认受害植物")
                    .font(.title2.bold())
                    .foregroundStyle(PQColor.ink)
                Text("损伤会改变叶缘，却不会改变叶脉、叶序与整株树皮。逐项排除，再调查是谁留下痕迹。")
                    .font(.subheadline)
                    .foregroundStyle(PQColor.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(plants) { plant in
                        HostPlantCandidateCard(
                            plant: plant,
                            isSelected: selectedPlantID == plant.id,
                            isExcluded: excludedPlantIDs.contains(plant.id),
                            onSelect: {
                                withAnimation(
                                    PQMotion.respectingReduceMotion(
                                        reduceMotion,
                                        preferred: PQMotion.selection
                                    )
                                ) {
                                    onSelect(plant.id)
                                }
                                HapticFeedback.hypothesisChanged()
                            },
                            onToggleExclusion: {
                                withAnimation(
                                    PQMotion.respectingReduceMotion(
                                        reduceMotion,
                                        preferred: PQMotion.selection
                                    )
                                ) {
                                    onToggleExclusion(plant.id)
                                }
                                HapticFeedback.selection()
                            }
                        )
                    }
                }
                .padding(.vertical, 3)
            }

            if let selectedPlant {
                HStack(alignment: .top, spacing: 11) {
                    Image(systemName: "lightbulb.fill")
                        .foregroundStyle(PQColor.sunlight)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("当前宿主假设：\(selectedPlant.name)")
                            .font(.headline)
                            .foregroundStyle(PQColor.ink)
                        Text(hostFeedback(for: selectedPlant))
                            .font(.caption)
                            .foregroundStyle(PQColor.mutedInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(13)
                .background(PQColor.sunlight.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            HStack {
                Label(
                    "\(excludedPlantIDs.count) 个候选已排除",
                    systemImage: "pencil.line"
                )
                Spacer()
                Text(isReady ? "证据链可继续" : "还需选定 1 个并排除其余候选")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(isReady ? PQColor.forest : PQColor.mutedInk)

            Button {
                onComplete()
                HapticFeedback.evidenceFound()
            } label: {
                Label(
                    isCompleted ? "宿主身份已记录" : "确认身份判断",
                    systemImage: isCompleted ? "checkmark.seal.fill" : "leaf.fill"
                )
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .disabled(!isReady)
            .opacity(isReady ? 1 : 0.48)
        }
        .padding(PQSpacing.md)
        .background(PQColor.parchment.opacity(0.80), in: RoundedRectangle(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24)
                .stroke(PQColor.forest.opacity(0.18), lineWidth: 1)
        }
    }

    private func hostFeedback(for plant: PlantProfile) -> String {
        if plant.id == recommendedPlantID {
            return "这个假设与卵形叶、不对称叶基和锯齿叶缘相互支持；仍要用完整对照叶再次核对。"
        }
        return "可以暂时保留，但不要只看残缺轮廓。再比较叶脉、叶序和树皮，判断是否需要修正。"
    }
}

private struct HostPlantCandidateCard: View {
    let plant: PlantProfile
    let isSelected: Bool
    let isExcluded: Bool
    let onSelect: () -> Void
    let onToggleExclusion: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topTrailing) {
                PlantArtwork(plant: plant)
                    .frame(width: 208, height: 132)
                    .clipped()
                    .saturation(isExcluded ? 0.12 : 1)
                    .opacity(isExcluded ? 0.58 : 1)

                Label(statusTitle, systemImage: statusSymbol)
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(statusColor, in: Capsule())
                    .padding(8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 17))

            VStack(alignment: .leading, spacing: 4) {
                Text(plant.name)
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text(plant.scientificName)
                    .font(.caption2.italic())
                    .foregroundStyle(PQColor.moss)
                Text("\(plant.leafShape) · \(plant.leafVein)")
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    .lineLimit(2)
            }

            HStack(spacing: 7) {
                Button(isExcluded ? "撤销排除" : "排除", action: onToggleExclusion)
                    .font(.caption.bold())
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(
                        isExcluded
                            ? PQColor.mutedInk.opacity(0.15)
                            : PQColor.terracotta.opacity(0.10),
                        in: RoundedRectangle(cornerRadius: 11)
                    )
                    .foregroundStyle(isExcluded ? PQColor.mutedInk : PQColor.terracotta)
                    .accessibilityLabel("\(isExcluded ? "撤销排除" : "排除")\(plant.name)")

                Button(isSelected ? "已确认" : "确认为宿主", action: onSelect)
                    .font(.caption.bold())
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(
                        isSelected ? PQColor.forestSolid : PQColor.sprout.opacity(0.14),
                        in: RoundedRectangle(cornerRadius: 11)
                    )
                    .foregroundStyle(isSelected ? .white : PQColor.forest)
                    .accessibilityLabel("确认\(plant.name)为宿主")
            }
            .buttonStyle(.plain)
        }
        .padding(11)
        .frame(width: 232)
        .background(
            isSelected
                ? PQColor.sprout.opacity(0.13)
                : PQColor.fieldPaper.opacity(0.50),
            in: RoundedRectangle(cornerRadius: 21)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 21)
                .stroke(
                    isSelected ? PQColor.forest : PQColor.forest.opacity(0.09),
                    lineWidth: isSelected ? 1.6 : 1
                )
        }
        .opacity(isExcluded ? 0.78 : 1)
    }

    private var statusTitle: String {
        if isSelected { return "宿主假设" }
        if isExcluded { return "已排除" }
        return "待核对"
    }

    private var statusSymbol: String {
        if isSelected { return "pin.fill" }
        if isExcluded { return "pencil.line" }
        return "questionmark"
    }

    private var statusColor: Color {
        if isSelected { return PQColor.forestSolid }
        if isExcluded { return PQColor.mutedInk.opacity(0.82) }
        return PQColor.terracotta
    }
}

struct SeasonalRevisitWorkbench: View {
    let currentPhotoPath: String?
    let reviewedKeys: Set<String>
    let opacity: Double
    let changeFinding: SeasonalChangeFinding?
    let isCompleted: Bool
    let onToggle: (String) -> Void
    let onOpacityChange: (Double) -> Void
    let onSelectChange: (SeasonalChangeFinding) -> Void
    let onComplete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let checkpoints = [
        WorkbenchCheckpoint(
            id: "same-species",
            symbol: "leaf.fill",
            title: "确认是同种植物",
            detail: "先排除物种差异造成的萌芽时间不同"
        ),
        WorkbenchCheckpoint(
            id: "similar-viewpoint",
            symbol: "viewfinder",
            title: "对齐相近拍摄角度",
            detail: "比较同一段枝条和芽体位置"
        ),
        WorkbenchCheckpoint(
            id: "light-direction",
            symbol: "sun.max.fill",
            title: "核对光照方向",
            detail: "记录南侧、遮阴与无遮挡位置"
        )
    ]

    private var isReady: Bool {
        isCompleted || (
            checkpoints.allSatisfy { reviewedKeys.contains($0.id) }
                && changeFinding != nil
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PQSpacing.md) {
            VStack(alignment: .leading, spacing: 4) {
                SectionEyebrow(text: "季节重访")
                Text("季节重访叠层")
                    .font(.title2.bold())
                    .foregroundStyle(PQColor.ink)
                Text("把上次观察与本次记录对齐，再判断变化来自哪里。")
                    .font(.subheadline)
                    .foregroundStyle(PQColor.mutedInk)
            }

            ZStack {
                Image("SpringBudBaseline")
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()

                currentObservationLayer
                    .opacity(opacity)

                alignmentGuide

                VStack {
                    HStack {
                        WorkbenchPhotoLabel(
                            title: "上次观察",
                            subtitle: "预置基准 · 芽鳞闭合"
                        )
                        Spacer()
                        WorkbenchPhotoLabel(
                            title: "本次现场",
                            subtitle: currentPhotoPath == nil ? "演示观察标记" : "用户照片"
                        )
                    }
                    Spacer()
                }
                .padding(12)
            }
            .frame(height: 280)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay {
                RoundedRectangle(cornerRadius: 22)
                    .stroke(PQColor.forest.opacity(0.14), lineWidth: 1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("上次芽鳞闭合照片与本次现场观察叠层")

            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Label("本次观察透明度", systemImage: "circle.lefthalf.filled")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(Int(opacity * 100))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(PQColor.mutedInk)
                }
                Slider(
                    value: Binding(
                        get: { opacity },
                        set: onOpacityChange
                    ),
                    in: 0.15...0.90
                )
                .tint(PQColor.terracotta)
            }

            VStack(alignment: .leading, spacing: 9) {
                Text("你从叠层中看到了什么？")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)

                ForEach(SeasonalChangeFinding.allCases, id: \.self) { finding in
                    SeasonalChangeOption(
                        finding: finding,
                        isSelected: changeFinding == finding
                    ) {
                        withAnimation(
                            PQMotion.respectingReduceMotion(
                                reduceMotion,
                                preferred: PQMotion.selection
                            )
                        ) {
                            onSelectChange(finding)
                        }
                        HapticFeedback.hypothesisChanged()
                    }
                }
            }

            VStack(spacing: 8) {
                ForEach(checkpoints) { checkpoint in
                    WorkbenchCheckpointRow(
                        checkpoint: checkpoint,
                        isSelected: reviewedKeys.contains(checkpoint.id)
                    ) {
                        withAnimation(
                            PQMotion.respectingReduceMotion(
                                reduceMotion,
                                preferred: PQMotion.selection
                            )
                        ) {
                            onToggle(checkpoint.id)
                        }
                        HapticFeedback.selection()
                    }
                }
            }

            Button {
                onComplete()
                HapticFeedback.evidenceFound()
            } label: {
                Label(
                    isCompleted ? "叠层比较已记录" : "确认本次对齐",
                    systemImage: isCompleted ? "checkmark.seal.fill" : "viewfinder"
                )
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .disabled(!isReady)
            .opacity(isReady ? 1 : 0.48)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PQSpacing.md)
        .background(PQColor.parchment.opacity(0.80), in: RoundedRectangle(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24)
                .stroke(PQColor.terracotta.opacity(0.18), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var currentObservationLayer: some View {
        if
            let currentPhotoPath,
            let image = UIImage(contentsOfFile: currentPhotoPath)
        {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        } else {
            ZStack {
                PQColor.sprout.opacity(0.28)
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 120, weight: .ultraLight))
                    .foregroundStyle(PQColor.sunlight.opacity(0.72))
                    .offset(x: 72, y: -34)
                Image(systemName: "camera.macro")
                    .font(.system(size: 78, weight: .light))
                    .foregroundStyle(.white.opacity(0.72))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var alignmentGuide: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18)
                .stroke(
                    Color.white.opacity(0.84),
                    style: StrokeStyle(lineWidth: 1.5, dash: [9, 7])
                )
                .frame(width: 178, height: 178)
            Image(systemName: "plus")
                .font(.headline)
                .foregroundStyle(.white.opacity(0.82))
        }
        .shadow(color: .black.opacity(0.18), radius: 5)
        .accessibilityHidden(true)
    }
}

struct LookalikeComparisonWorkbench: View {
    let evidence: [Evidence]
    let reviewedKeys: Set<String>
    let findings: [String: TraitComparisonFinding]
    let isCompleted: Bool
    let onSelectFinding: (String, TraitComparisonFinding) -> Void
    let onComplete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isReady: Bool {
        isCompleted || evidence.allSatisfy {
            findings[$0.id] != nil || reviewedKeys.contains($0.id)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PQSpacing.md) {
            VStack(alignment: .leading, spacing: 4) {
                SectionEyebrow(text: "相似叶对照")
                Text("相似叶对照板")
                    .font(.title2.bold())
                    .foregroundStyle(PQColor.ink)
                Text("不要只看“都是绿色”。逐项比较，差异才会浮现。")
                    .font(.subheadline)
                    .foregroundStyle(PQColor.mutedInk)
            }

            HStack(spacing: 10) {
                LeafSampleCard(
                    label: "样本 A",
                    subtitle: "香樟候选 · 互生",
                    imageName: "PlantCamphor",
                    accent: PQColor.forest
                )
                LeafSampleCard(
                    label: "样本 B",
                    subtitle: "桂花候选 · 对生",
                    imageName: "PlantOsmanthus",
                    accent: PQColor.moss
                )
            }

            VStack(spacing: 8) {
                ForEach(evidence) { item in
                    VStack(alignment: .leading, spacing: 11) {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: item.symbol)
                                .font(.headline)
                                .foregroundStyle(PQColor.forest)
                                .frame(width: 38, height: 38)
                                .background(PQColor.sprout.opacity(0.16), in: Circle())
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title)
                                    .font(.subheadline.bold())
                                    .foregroundStyle(PQColor.ink)
                                Text(item.finding)
                                    .font(.caption)
                                    .foregroundStyle(PQColor.mutedInk)
                                    .multilineTextAlignment(.leading)
                            }
                        }

                        HStack(spacing: 7) {
                            ForEach(TraitComparisonFinding.allCases, id: \.self) { finding in
                                TraitFindingButton(
                                    finding: finding,
                                    isSelected: findings[item.id] == finding
                                ) {
                                    withAnimation(
                                        PQMotion.respectingReduceMotion(
                                            reduceMotion,
                                            preferred: PQMotion.selection
                                        )
                                    ) {
                                        onSelectFinding(item.id, finding)
                                    }
                                    HapticFeedback.selection()
                                }
                            }
                        }
                    }
                    .padding(12)
                    .background(
                        findings[item.id] != nil || reviewedKeys.contains(item.id)
                            ? PQColor.sprout.opacity(0.12)
                            : Color.clear,
                        in: RoundedRectangle(cornerRadius: 15)
                    )
                }
            }

            Button {
                onComplete()
                HapticFeedback.evidenceFound()
            } label: {
                Label(
                    isCompleted ? "对照板已归档" : "完成四项对照",
                    systemImage: isCompleted ? "checkmark.seal.fill" : "square.on.square"
                )
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .disabled(!isReady)
            .opacity(isReady ? 1 : 0.48)
        }
        .padding(PQSpacing.md)
        .background(PQColor.parchment.opacity(0.80), in: RoundedRectangle(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24)
                .stroke(PQColor.moss.opacity(0.18), lineWidth: 1)
        }
    }
}

private struct WorkbenchCheckpoint: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
}

private struct WorkbenchCheckpointRow: View {
    let checkpoint: WorkbenchCheckpoint
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: checkpoint.symbol)
                    .font(.headline)
                    .foregroundStyle(isSelected ? .white : PQColor.forest)
                    .frame(width: 40, height: 40)
                    .background(
                        isSelected ? PQColor.forestSolid : PQColor.sprout.opacity(0.16),
                        in: Circle()
                    )
                VStack(alignment: .leading, spacing: 3) {
                    Text(checkpoint.title)
                        .font(.subheadline.bold())
                        .foregroundStyle(PQColor.ink)
                    Text(checkpoint.detail)
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? PQColor.moss : PQColor.mutedInk.opacity(0.34))
            }
            .padding(11)
            .background(
                isSelected ? PQColor.sprout.opacity(0.11) : Color.clear,
                in: RoundedRectangle(cornerRadius: 15)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct WorkbenchPhotoLabel: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.caption.bold())
            Text(subtitle)
                .font(.caption2)
                .opacity(0.78)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct LeafSampleCard: View {
    let label: String
    let subtitle: String
    let imageName: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(imageName)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 118)
                .clipped()
                .overlay(alignment: .topLeading) {
                    Text(label)
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.46), in: Capsule())
                        .padding(8)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18))

            Text(label)
                .font(.headline)
                .foregroundStyle(PQColor.ink)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(PQColor.mutedInk)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity)
        .padding(10)
        .background(PQColor.fieldPaper.opacity(0.72), in: RoundedRectangle(cornerRadius: 20))
    }
}

private struct SeasonalChangeOption: View {
    let finding: SeasonalChangeFinding
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: finding.symbol)
                    .font(.headline)
                    .foregroundStyle(isSelected ? .white : finding.color)
                    .frame(width: 42, height: 42)
                    .background(
                        isSelected ? finding.color : finding.color.opacity(0.12),
                        in: Circle()
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(finding.title)
                        .font(.subheadline.bold())
                        .foregroundStyle(PQColor.ink)
                    Text(finding.detail)
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                        .multilineTextAlignment(.leading)
                }

                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(
                        isSelected ? finding.color : PQColor.mutedInk.opacity(0.34)
                    )
            }
            .padding(11)
            .background(
                isSelected ? finding.color.opacity(0.09) : Color.clear,
                in: RoundedRectangle(cornerRadius: 16)
            )
        }
        .buttonStyle(.plain)
        .accessibilityValue(isSelected ? "已选择" : "未选择")
    }
}

private struct TraitFindingButton: View {
    let finding: TraitComparisonFinding
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: finding.symbol)
                    .font(.caption.bold())
                Text(finding.shortTitle)
                    .font(.caption2.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
            .foregroundStyle(isSelected ? .white : finding.color)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(
                isSelected ? finding.color : finding.color.opacity(0.09),
                in: RoundedRectangle(cornerRadius: 12)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(finding.title)
        .accessibilityValue(isSelected ? "已选择" : "未选择")
    }
}

extension SeasonalChangeFinding {
    var title: String {
        switch self {
        case .budScalesOpening: "芽鳞明显张开"
        case .directionalGrowth: "向光一侧变化更快"
        case .noClearChange: "暂时看不出明显变化"
        }
    }

    var detail: String {
        switch self {
        case .budScalesOpening: "本次芽体比基准记录更饱满，内部嫩叶已经显露。"
        case .directionalGrowth: "变化集中在朝南或无遮挡一侧，需要结合光照继续判断。"
        case .noClearChange: "保留不确定性，换一个角度或下次重访再比较。"
        }
    }

    var symbol: String {
        switch self {
        case .budScalesOpening: "camera.macro"
        case .directionalGrowth: "sun.max.fill"
        case .noClearChange: "questionmark.circle"
        }
    }

    var color: Color {
        switch self {
        case .budScalesOpening: PQColor.forest
        case .directionalGrowth: PQColor.terracotta
        case .noClearChange: PQColor.moss
        }
    }
}

extension TraitComparisonFinding {
    var title: String {
        switch self {
        case .clearlyDifferent: "两个样本差异明确"
        case .appearsSimilar: "两个样本特征接近"
        case .needsMoreObservation: "还需要继续观察"
        }
    }

    var shortTitle: String {
        switch self {
        case .clearlyDifferent: "差异明确"
        case .appearsSimilar: "特征接近"
        case .needsMoreObservation: "需再观察"
        }
    }

    var symbol: String {
        switch self {
        case .clearlyDifferent: "arrow.left.and.right"
        case .appearsSimilar: "equal"
        case .needsMoreObservation: "questionmark"
        }
    }

    var color: Color {
        switch self {
        case .clearlyDifferent: PQColor.forest
        case .appearsSimilar: PQColor.moss
        case .needsMoreObservation: PQColor.terracotta
        }
    }
}
