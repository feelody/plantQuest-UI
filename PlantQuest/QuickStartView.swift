import SwiftUI

struct QuickStartPresentation: Equatable {
    let quest: Quest
    let progress: InvestigatorProgress
    let hasAcceptedQuest: Bool
    let hasCompletedQuest: Bool

    var statusTitle: String {
        if hasCompletedQuest {
            return "已完成案件"
        }
        return hasAcceptedQuest ? "委托已接受" : "今日委托"
    }

    var evidenceSummary: String {
        if hasCompletedQuest {
            return "\(quest.evidence.count) 条证据已归档，完整结论保存在本机"
        }
        if hasAcceptedQuest {
            return "委托已加入调查局，等待前往现场收集 \(quest.evidence.count) 条证据"
        }
        return "叶片边缘发现多处缺口，原因尚待调查"
    }

    var actionTitle: String {
        hasAcceptedQuest || hasCompletedQuest ? "进入调查局" : "接受委托"
    }

    var caseCode: String {
        let digits = quest.caseNumber.filter(\.isNumber)
        let number = Int(digits) ?? 1
        return String(format: "CASE %03d", number)
    }
}

struct QuickStartView: View {
    @EnvironmentObject private var appState: AppState

    let onComplete: () -> Void

    @State private var isSettingsPresented = false

    private let quest = SampleContent.flagshipQuest

    private var presentation: QuickStartPresentation {
        QuickStartPresentation(
            quest: quest,
            progress: appState.investigatorProgress,
            hasAcceptedQuest: appState.hasAccepted(quest.id),
            hasCompletedQuest: appState.hasCompleted(quest.id)
        )
    }

    var body: some View {
        ZStack {
            Image("PaperTexture")
                .resizable(resizingMode: .tile)
                .ignoresSafeArea()
                .overlay(PQColor.fieldPaper.opacity(0.22))

            ScrollView {
                VStack(spacing: 0) {
                    header
                    titleBlock
                        .padding(.top, 16)
                    caseComposition
                        .padding(.top, 18)
                    investigatorStamp
                        .padding(.top, 20)
                    acceptButton
                        .padding(.top, 16)
                    privacyNote
                        .padding(.top, 14)
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .sheet(isPresented: $isSettingsPresented) {
            SettingsView()
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            BrandReferenceLockup()

            Spacer(minLength: 8)

            Button {
                isSettingsPresented = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(PQColor.forest)
                    .frame(width: 46, height: 46)
                    .background(PQColor.fieldPaper.opacity(0.82), in: Circle())
                    .overlay {
                        Circle()
                            .stroke(PQColor.forest.opacity(0.22), lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("打开设置")
            .accessibilityHint("调整声音、触觉、演示模式和隐私选项")
        }
        .frame(minHeight: 72)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(presentation.statusTitle)
                .font(.headline.weight(.bold))
                .tracking(2.2)
                .foregroundStyle(PQColor.forest)
                .overlay(alignment: .bottomLeading) {
                    Capsule()
                        .fill(PQColor.moss.opacity(0.72))
                        .frame(width: 118, height: 3)
                        .offset(y: 7)
                }

            Text(quest.title)
                .font(.system(size: 48, weight: .black, design: .serif))
                .tracking(-1.1)
                .foregroundStyle(PQColor.ink)
                .minimumScaleFactor(0.72)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)

            Text(quest.hook)
                .font(.system(.title3, design: .serif, weight: .medium))
                .foregroundStyle(PQColor.ink.opacity(0.88))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var caseComposition: some View {
        ZStack(alignment: .bottomLeading) {
            Image("CaseLeafHero")
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 318)
                .clipShape(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 42,
                        bottomLeadingRadius: 18,
                        bottomTrailingRadius: 52,
                        topTrailingRadius: 16
                    )
                )
                .overlay(alignment: .topTrailing) {
                    EvidenceSeal()
                        .padding(14)
                }
                .overlay {
                    UnevenRoundedRectangle(
                        topLeadingRadius: 42,
                        bottomLeadingRadius: 18,
                        bottomTrailingRadius: 52,
                        topTrailingRadius: 16
                    )
                    .stroke(PQColor.fieldPaper.opacity(0.8), lineWidth: 5)
                }

            EvidenceDossierCard(
                summary: presentation.evidenceSummary,
                isCompleted: presentation.hasCompletedQuest
            )
            .frame(width: 226)
            .rotationEffect(.degrees(-2.2))
            .offset(x: 2, y: 14)

            HStack {
                Spacer()
                CaseNumberTag(code: presentation.caseCode)
                    .rotationEffect(.degrees(5))
            }
            .padding(.trailing, 12)
            .offset(y: 20)
        }
        .frame(height: 342)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(quest.title)，\(presentation.evidenceSummary)")
    }

    private var investigatorStamp: some View {
        let progress = presentation.progress

        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("LV.\(progress.level)")
                    .font(.title3.bold().monospacedDigit())
                    .foregroundStyle(PQColor.forest)
                Text(progress.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PQColor.ink)
            }

            Rectangle()
                .fill(PQColor.forest.opacity(0.18))
                .frame(width: 1, height: 38)

            VStack(alignment: .leading, spacing: 7) {
                ProgressView(value: progress.fractionToNextLevel)
                    .tint(PQColor.commissionOrange)

                Text("\(progress.currentLevelExperience) / \(progress.nextLevelExperience) XP · 还差 \(progress.remainingExperience) XP 升级")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(PQColor.mutedInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(PQColor.fieldPaper.opacity(0.78))
        .overlay {
            RoundedRectangle(cornerRadius: 7)
                .stroke(
                    PQColor.forest.opacity(0.46),
                    style: StrokeStyle(lineWidth: 1.4, dash: [5, 3])
                )
        }
        .rotationEffect(.degrees(-0.6))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "调查员等级 \(progress.level)，\(progress.title)，当前 \(progress.currentLevelExperience) 经验值"
        )
    }

    private var acceptButton: some View {
        Button {
            appState.accept(quest.id)
            HapticFeedback.investigationCompleted()
            onComplete()
        } label: {
            HStack(spacing: 12) {
                Text(presentation.actionTitle)
                    .font(.title3.weight(.bold))
                    .tracking(1.6)
                Spacer()
                Image(systemName: "arrow.right.circle.fill")
                    .font(.title2)
            }
            .padding(.horizontal, 22)
        }
        .buttonStyle(CommissionButtonStyle())
        .accessibilityHint(
            presentation.hasCompletedQuest
                ? "进入自然调查局首页"
                : "接受叶缘失踪案并进入自然调查局"
        )
    }

    private var privacyNote: some View {
        Label(
            "无需账号 · 照片与调查进度默认保存在本机",
            systemImage: "hand.raised.fill"
        )
        .font(.caption.weight(.semibold))
        .foregroundStyle(PQColor.forest.opacity(0.76))
        .multilineTextAlignment(.center)
    }
}

private struct BrandReferenceLockup: View {
    var body: some View {
        ZStack {
            Image("PlantQuestBrandReference")
                .resizable()
                .frame(width: 210, height: 210)
                .offset(y: 25)
        }
        .frame(width: 210, height: 72)
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("探植记 PlantQuest")
    }
}

private struct EvidenceDossierCard: View {
    let summary: String
    let isCompleted: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(PQColor.paperBoard)
                .offset(x: 7, y: 8)

            Image("PaperTexture")
                .resizable(resizingMode: .tile)
                .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Label(
                        isCompleted ? "归档记录" : "线索记录",
                        systemImage: isCompleted ? "checkmark.seal.fill" : "doc.text.magnifyingglass"
                    )
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isCompleted ? PQColor.moss : PQColor.terracotta)
                    Spacer()
                }

                Rectangle()
                    .fill(PQColor.moss.opacity(0.38))
                    .frame(height: 1)

                Text(summary)
                    .font(.system(.body, design: .serif, weight: .semibold))
                    .foregroundStyle(PQColor.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text(isCompleted ? "调查局档案 · 已结案" : "调查局档案 · 待核实")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(PQColor.mutedInk)
            }
            .padding(17)
        }
        .frame(height: 166)
        .overlay(alignment: .topLeading) {
            Image(systemName: "paperclip")
                .font(.title3.weight(.medium))
                .foregroundStyle(PQColor.mutedInk.opacity(0.75))
                .offset(x: 14, y: -8)
        }
        .shadow(color: PQColor.ink.opacity(0.16), radius: 12, y: 8)
    }
}

private struct EvidenceSeal: View {
    var body: some View {
        ZStack {
            Image(systemName: "seal.fill")
                .font(.system(size: 62))
                .foregroundStyle(PQColor.commissionOrange)
            Image(systemName: "leaf.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(PQColor.fieldPaper)
        }
        .shadow(color: PQColor.ink.opacity(0.16), radius: 6, y: 4)
        .accessibilityHidden(true)
    }
}

private struct CaseNumberTag: View {
    let code: String

    private var number: String {
        code.split(separator: " ").last.map(String.init) ?? "001"
    }

    var body: some View {
        VStack(spacing: 7) {
            Text("CASE")
                .font(.caption2.bold())
                .tracking(1.2)
            Text(number)
                .font(.title2.bold().monospacedDigit())
            Image(systemName: "leaf.fill")
                .font(.caption)
        }
        .foregroundStyle(PQColor.fieldPaper)
        .frame(width: 64, height: 112)
        .background(PQColor.forest, in: RoundedRectangle(cornerRadius: 5))
        .overlay {
            RoundedRectangle(cornerRadius: 5)
                .stroke(PQColor.sunlight.opacity(0.52), lineWidth: 1)
                .padding(4)
        }
        .shadow(color: PQColor.ink.opacity(0.18), radius: 8, y: 6)
        .accessibilityLabel(code)
    }
}

private struct CommissionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 60)
            .background(
                configuration.isPressed
                    ? PQColor.terracotta
                    : PQColor.commissionOrange,
                in: RoundedRectangle(cornerRadius: 8)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.white.opacity(0.26), lineWidth: 1)
                    .padding(4)
            }
            .shadow(
                color: PQColor.commissionOrange.opacity(configuration.isPressed ? 0.12 : 0.28),
                radius: configuration.isPressed ? 4 : 11,
                y: configuration.isPressed ? 2 : 7
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

#Preview {
    QuickStartView {}
        .environmentObject(AppState())
}
