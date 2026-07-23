import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var appState: AppState
    @State private var isQuestPresented = false
    @State private var isSettingsPresented = false

    private let quest = SampleContent.flagshipQuest

    private var hasAcceptedQuest: Bool {
        appState.hasAccepted(quest.id)
    }

    private var hasCompletedQuest: Bool {
        appState.hasCompleted(quest.id)
    }

    private var caseStatus: String {
        if hasCompletedQuest {
            return "案件已归档"
        }
        return hasAcceptedQuest ? "已接受委托" : "今日案件"
    }

    private var caseSummary: String {
        if hasCompletedQuest {
            return "\(quest.evidence.count) 条现场证据已形成完整证据链，可再次调查验证。"
        }
        if hasAcceptedQuest {
            return "委托已登记。前往\(quest.location)，从叶缘、叶背和地面寻找证据。"
        }
        return "林荫道发现一片边缘残缺的叶子，等待调查员前往现场。"
    }

    private var actionTitle: String {
        if hasCompletedQuest {
            return "再次调查"
        }
        return hasAcceptedQuest ? "开始调查" : "接受委托"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Image("PaperTexture")
                    .resizable(resizingMode: .tile)
                    .ignoresSafeArea()
                    .overlay(PQColor.fieldPaper.opacity(0.2))

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        header
                        heroCaseFile
                        investigationPrinciple
                        secondaryCases
                    }
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 34)
                }
                .scrollIndicators(.hidden)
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
        HStack(spacing: 14) {
            PlantQuestBrandLockup(width: 170)

            Spacer(minLength: 4)

            Button {
                isSettingsPresented = true
            } label: {
                VStack(spacing: 2) {
                    Text("LV.\(appState.investigatorProgress.level)")
                        .font(.caption.bold().monospacedDigit())
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 17, weight: .semibold))
                }
                .foregroundStyle(PQColor.forest)
                .frame(width: 48, height: 48)
                .background(PQColor.fieldPaper.opacity(0.84), in: Circle())
                .overlay {
                    Circle()
                        .stroke(PQColor.forest.opacity(0.22), lineWidth: 1)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("打开调查员设置")
            .accessibilityValue(
                "等级 \(appState.investigatorProgress.level)，\(appState.investigatorProgress.title)"
            )
        }
        .frame(minHeight: 60)
    }

    private var heroCaseFile: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                Image("CaseLeafHero")
                    .resizable()
                    .scaledToFill()
                    .frame(height: 242)
                    .frame(maxWidth: .infinity)
                    .clipped()

                LinearGradient(
                    colors: [Color.black.opacity(0.42), Color.clear],
                    startPoint: .top,
                    endPoint: .center
                )

                HStack {
                    Label(caseStatus, systemImage: hasCompletedQuest ? "checkmark.seal.fill" : "seal.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(PQColor.forest.opacity(0.88), in: Capsule())

                    Spacer()

                    Text(quest.caseNumber)
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(.white)
                }
                .padding(16)

                Image(systemName: "seal.fill")
                    .font(.system(size: 66))
                    .foregroundStyle(PQColor.commissionOrange)
                    .overlay {
                        Image(systemName: "leaf.fill")
                            .font(.title3.bold())
                            .foregroundStyle(.white)
                    }
                    .shadow(color: .black.opacity(0.2), radius: 7, y: 4)
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            .frame(height: 242)

            VStack(alignment: .leading, spacing: 15) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(quest.title)
                        .font(.system(.largeTitle, design: .serif, weight: .bold))
                        .foregroundStyle(PQColor.ink)
                    Text(quest.hook)
                        .font(.headline)
                        .foregroundStyle(PQColor.forest)
                }

                Text(caseSummary)
                    .font(.subheadline)
                    .foregroundStyle(PQColor.mutedInk)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 14) {
                    CaseMetadata(symbol: "clock.fill", text: "约 \(quest.duration) 分钟")
                    CaseMetadata(symbol: "location.fill", text: quest.location)
                    CaseMetadata(symbol: "figure.walk", text: "户外任务")
                }

                Button {
                    if !hasAcceptedQuest {
                        appState.accept(quest.id)
                    }
                    isQuestPresented = true
                } label: {
                    HStack {
                        Text(actionTitle)
                            .font(.headline.bold())
                            .tracking(1.2)
                        Spacer()
                        Image(systemName: "arrow.right.circle.fill")
                            .font(.title2)
                    }
                    .padding(.horizontal, 21)
                }
                .buttonStyle(CommissionButtonStyle())
                .accessibilityHint("进入\(quest.title)调查流程")
            }
            .padding(20)
            .background {
                Image("PaperTexture")
                    .resizable(resizingMode: .tile)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(PQColor.forest.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: PQColor.ink.opacity(0.15), radius: 18, y: 10)
    }

    private var investigationPrinciple: some View {
        HStack(spacing: 15) {
            Image(systemName: "eye.fill")
                .font(.title2)
                .foregroundStyle(.white)
                .frame(width: 50, height: 50)
                .background(PQColor.commissionOrange, in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text("调查局守则")
                    .font(.caption.weight(.bold))
                    .tracking(1.4)
                    .foregroundStyle(PQColor.moss)
                Text("不要猜。去现场寻找证据。")
                    .font(.system(.headline, design: .serif, weight: .semibold))
                    .foregroundStyle(PQColor.ink)
            }

            Spacer()
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var secondaryCases: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .firstTextBaseline) {
                Text("后续委托")
                    .font(.title3.bold())
                    .foregroundStyle(PQColor.ink)
                Spacer()
                Text("完成首案后逐步开放")
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
            }

            HStack(spacing: 12) {
                SecondaryCaseFile(
                    caseNumber: "案件 02",
                    title: "提前到来的春天",
                    subtitle: "季节重访",
                    symbol: "sun.max.fill",
                    accent: PQColor.sunlight
                )
                SecondaryCaseFile(
                    caseNumber: "案件 03",
                    title: "长得很像的陌生人",
                    subtitle: "身份推理",
                    symbol: "square.on.square",
                    accent: PQColor.moss
                )
            }
        }
    }
}

private struct CaseMetadata: View {
    let symbol: String
    let text: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(PQColor.mutedInk)
            .lineLimit(1)
            .minimumScaleFactor(0.78)
    }
}

private struct SecondaryCaseFile: View {
    let caseNumber: String
    let title: String
    let subtitle: String
    let symbol: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: symbol)
                    .font(.headline)
                    .foregroundStyle(PQColor.forest)
                    .frame(width: 38, height: 38)
                    .background(accent.opacity(0.26), in: Circle())
                Spacer()
                Image(systemName: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk.opacity(0.55))
            }

            Spacer(minLength: 8)

            Text(caseNumber)
                .font(.caption2.bold().monospacedDigit())
                .foregroundStyle(PQColor.terracotta)
            Text(title)
                .font(.headline)
                .foregroundStyle(PQColor.ink)
                .lineLimit(2)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(PQColor.mutedInk)
        }
        .frame(maxWidth: .infinity, minHeight: 158, alignment: .topLeading)
        .padding(15)
        .background {
            Image("PaperTexture")
                .resizable(resizingMode: .tile)
        }
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(accent)
                .frame(width: 4)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(PQColor.forest.opacity(0.1), lineWidth: 1)
        }
        .shadow(color: PQColor.ink.opacity(0.08), radius: 9, y: 5)
        .accessibilityElement(children: .combine)
        .accessibilityHint("尚未解锁")
    }
}
