import SwiftUI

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

                        HStack(spacing: PQSpacing.sm) {
                            StatCard(value: "\(appState.completedQuestCount)", label: "完成案件")
                            StatCard(value: "\(appState.collectedEvidenceCount)", label: "收集证据")
                            StatCard(
                                value: appState.hasCompleted(SampleContent.flagshipQuest.id) ? "1" : "0",
                                label: "发现植物"
                            )
                        }

                        VStack(alignment: .leading, spacing: PQSpacing.md) {
                            Text("调查员成长")
                                .font(.title3.bold())
                                .foregroundStyle(PQColor.ink)

                            ForEach(Array(SampleContent.journalEntries.enumerated()), id: \.offset) { index, entry in
                                let isUnlocked = index == 0
                                    ? appState.collectedEvidenceCount > 0
                                    : index == 1 && appState.hasCompleted(SampleContent.flagshipQuest.id)
                                HStack(spacing: PQSpacing.md) {
                                    Image(systemName: entry.2)
                                        .font(.title3)
                                        .foregroundStyle(isUnlocked ? PQColor.terracotta : PQColor.moss.opacity(0.45))
                                        .frame(width: 44, height: 44)
                                        .background(PQColor.paper, in: Circle())

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(entry.0)
                                            .font(.headline)
                                        Text(isUnlocked ? "已解锁" : entry.1)
                                            .font(.caption)
                                            .foregroundStyle(PQColor.mutedInk)
                                    }

                                    Spacer()
                                    Image(systemName: isUnlocked ? "checkmark.circle.fill" : "lock.fill")
                                        .foregroundStyle(isUnlocked ? PQColor.moss : PQColor.mutedInk.opacity(0.4))
                                }
                            }
                        }
                        .paperCard()
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(PQSpacing.md)
                    .padding(.bottom, PQSpacing.xl)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {} label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel("更多")
                }
            }
        }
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
        .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 18))
    }
}

private struct PlantLibraryView: View {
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

                        ForEach(Array(SampleContent.plants.enumerated()), id: \.offset) { index, plant in
                            HStack(spacing: PQSpacing.md) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 18)
                                        .fill(
                                            LinearGradient(
                                                colors: [PQColor.sprout.opacity(0.48), PQColor.forest.opacity(0.22)],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                    Image(systemName: plant.3)
                                        .font(.system(size: 34))
                                        .foregroundStyle(PQColor.forest)
                                }
                                .frame(width: 82, height: 82)

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(plant.0)
                                            .font(.title3.bold())
                                        if index > 0 {
                                            Image(systemName: "lock.fill")
                                                .font(.caption)
                                                .foregroundStyle(PQColor.mutedInk.opacity(0.55))
                                        }
                                    }
                                    Text(plant.1)
                                        .font(.caption.italic())
                                        .foregroundStyle(PQColor.moss)
                                    Text(index == 0 ? plant.2 : "完成相关调查后解锁")
                                        .font(.subheadline)
                                        .foregroundStyle(PQColor.mutedInk)
                                }

                                Spacer()
                            }
                            .paperCard(padding: 12)
                            .opacity(index == 0 ? 1 : 0.72)
                        }
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(PQSpacing.md)
                    .padding(.bottom, PQSpacing.xl)
                }
            }
        }
    }
}
