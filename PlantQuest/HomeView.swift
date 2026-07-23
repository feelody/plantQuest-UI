import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var appState: AppState
    @State private var isQuestPresented = false
    @State private var isSettingsPresented = false

    private let quest = SampleContent.flagshipQuest

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        header
                        heroCard
                        investigationPrinciple
                        secondaryCases
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, PQSpacing.md)
                    .padding(.bottom, PQSpacing.xl)
                }
            }
            .fullScreenCover(isPresented: $isQuestPresented) {
                QuestFlowView(quest: quest) { completedSession in
                    appState.recordCompletion(
                        of: quest.id,
                        evidenceCount: quest.evidence.count,
                        photoPaths: completedSession.evidencePhotoPaths
                    )
                }
            }
            .sheet(isPresented: $isSettingsPresented) {
                SettingsView()
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("自然调查局 · LV.\(appState.investigatorProgress.level)")
                    .font(.caption.weight(.semibold))
                    .tracking(1.1)
                    .foregroundStyle(PQColor.moss)
                Text("早上好，\(appState.investigatorProgress.title)")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(PQColor.ink)
                HStack(spacing: 7) {
                    ProgressView(value: appState.investigatorProgress.fractionToNextLevel)
                        .tint(PQColor.terracotta)
                        .frame(width: 88)
                    Text("\(appState.investigatorProgress.currentLevelExperience)/\(appState.investigatorProgress.nextLevelExperience) XP")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(PQColor.mutedInk)
                }
            }
            Spacer()
            Button {
                isSettingsPresented = true
            } label: {
                ZStack {
                    Circle()
                        .fill(PQColor.forest)
                    Image(systemName: "leaf.fill")
                        .foregroundStyle(.white)
                }
                .frame(width: 46, height: 46)
                .overlay(alignment: .bottomTrailing) {
                    Text("\(appState.investigatorProgress.level)")
                        .font(.caption2.bold().monospacedDigit())
                        .foregroundStyle(PQColor.ink)
                        .frame(width: 20, height: 20)
                        .background(PQColor.sunlight, in: Circle())
                        .offset(x: 3, y: 3)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("打开调查员设置")
        }
        .padding(.top, 4)
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                LinearGradient(
                    colors: [PQColor.forest, Color(red: 0.31, green: 0.45, blue: 0.22)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                BotanicalMark(size: 185, color: .white)
                    .offset(x: 175, y: 28)

                VStack(alignment: .leading, spacing: PQSpacing.md) {
                    HStack {
                        Label("今日案件", systemImage: "seal.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(PQColor.sunlight)
                        Spacer()
                        Text("约 \(quest.duration) 分钟")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.8))
                    }

                    Spacer(minLength: 26)

                    VStack(alignment: .leading, spacing: 7) {
                        Text(quest.caseNumber)
                            .font(.caption.weight(.bold))
                            .tracking(1.2)
                            .foregroundStyle(.white.opacity(0.72))
                        Text(quest.title)
                            .font(.system(.largeTitle, design: .serif, weight: .bold))
                            .foregroundStyle(.white)
                        Text(quest.hook)
                            .font(.title3.weight(.medium))
                            .foregroundStyle(.white.opacity(0.9))
                    }

                    Label(quest.location + " · 户外调查", systemImage: "location.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.78))
                }
                .padding(PQSpacing.lg)
            }
            .frame(height: 292)

            VStack(spacing: PQSpacing.md) {
                Text("现场没有目击者，只留下了几处不完整的痕迹。")
                    .font(.subheadline)
                    .foregroundStyle(PQColor.mutedInk)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    isQuestPresented = true
                } label: {
                    Label("开始调查", systemImage: "magnifyingglass")
                }
                .buttonStyle(PrimaryActionButtonStyle())
                .accessibilityHint("进入叶缘失踪案")
            }
            .padding(PQSpacing.md)
            .background(PQColor.parchment.opacity(0.96))
        }
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .overlay {
            RoundedRectangle(cornerRadius: 28)
                .stroke(PQColor.forest.opacity(0.1), lineWidth: 1)
        }
        .shadow(color: PQColor.ink.opacity(0.12), radius: 24, y: 12)
    }

    private var investigationPrinciple: some View {
        HStack(spacing: PQSpacing.md) {
            Image(systemName: "eye.fill")
                .font(.title2)
                .foregroundStyle(PQColor.terracotta)
                .frame(width: 48, height: 48)
                .background(PQColor.terracotta.opacity(0.1), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text("调查守则")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text("不要猜。去现场寻找证据。")
                    .font(.system(.body, design: .serif, weight: .semibold))
                    .foregroundStyle(PQColor.forest)
            }
            Spacer()
        }
        .paperCard()
    }

    private var secondaryCases: some View {
        VStack(alignment: .leading, spacing: PQSpacing.md) {
            Text("随后开放")
                .font(.title3.bold())
                .foregroundStyle(PQColor.ink)

            HStack(spacing: PQSpacing.sm) {
                SecondaryCaseCard(
                    title: "提前到来的春天",
                    subtitle: "季节重访",
                    symbol: "sun.max.fill"
                )
                SecondaryCaseCard(
                    title: "长得很像的陌生人",
                    subtitle: "身份推理",
                    symbol: "square.on.square"
                )
            }
        }
    }
}

private struct SecondaryCaseCard: View {
    let title: String
    let subtitle: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: PQSpacing.sm) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(PQColor.moss)
            Spacer()
            Text(title)
                .font(.headline)
                .foregroundStyle(PQColor.ink)
                .lineLimit(2)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(PQColor.mutedInk)
        }
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .leading)
        .paperCard()
    }
}
