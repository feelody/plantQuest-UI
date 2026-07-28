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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    let onComplete: () -> Void

    @State private var isSettingsPresented = false
    @State private var currentPage = 0
    @State private var animationToken = 0

    private let quest = SampleContent.flagshipQuest
    private let pageCount = 4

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
            if reduceTransparency {
                PQColor.fieldPaper
                    .ignoresSafeArea()
            } else {
                Image("PaperTexture")
                    .resizable(resizingMode: .tile)
                    .ignoresSafeArea()
                    .overlay(
                        colorScheme == .dark
                            ? Color.black.opacity(0.68)
                            : PQColor.fieldPaper.opacity(0.22)
                    )
            }

            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 20)
                    .padding(.top, 6)

                TabView(selection: $currentPage) {
                    OnboardingStoryPage(
                        eyebrow: "欢迎加入自然调查局",
                        title: "把校园变成\n自然调查现场",
                        description: "探植记不是拍照识图工具。你会从一个真实问题出发，亲自观察、寻找线索，再给出有依据的判断。",
                        symbol: "magnifyingglass",
                        accent: PQColor.forest,
                        points: [
                            StoryPoint(symbol: "location.fill", text: "任务发生在真实校园"),
                            StoryPoint(symbol: "questionmark.bubble.fill", text: "每次从一个自然问题开始")
                        ],
                        isActive: currentPage == 0,
                        animationToken: animationToken,
                        reduceMotion: reduceMotion
                    )
                    .tag(0)

                    OnboardingStoryPage(
                        eyebrow: "观察 · 取证",
                        title: "先看见细节，\n再寻找答案",
                        description: "根据任务提示拍下叶缘、叶背、地面环境或对照对象。证据会进入案件档案，帮助你排除干扰。",
                        symbol: "camera.macro",
                        accent: PQColor.terracotta,
                        points: [
                            StoryPoint(symbol: "eye.fill", text: "观察形状、痕迹与环境"),
                            StoryPoint(symbol: "square.stack.3d.up.fill", text: "收集多条证据形成证据链")
                        ],
                        isActive: currentPage == 1,
                        animationToken: animationToken,
                        reduceMotion: reduceMotion
                    )
                    .tag(1)

                    OnboardingStoryPage(
                        eyebrow: "推理 · 成长",
                        title: "答案不只要对，\n还要说得明白",
                        description: "比较不同解释，用证据支持结论。每次结案都会积累经验、解锁植物档案和调查徽章。",
                        symbol: "lightbulb.max.fill",
                        accent: PQColor.sunlight,
                        points: [
                            StoryPoint(symbol: "point.3.connected.trianglepath.dotted", text: "比较假设并建立推理"),
                            StoryPoint(symbol: "book.closed.fill", text: "记录发现，提升调查员等级")
                        ],
                        isActive: currentPage == 2,
                        animationToken: animationToken,
                        reduceMotion: reduceMotion
                    )
                    .tag(2)

                    firstCommissionPage
                        .tag(3)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                bottomNavigation
                    .padding(.horizontal, 20)
                    .padding(.bottom, 14)
            }
        }
        .sheet(isPresented: $isSettingsPresented) {
            SettingsView()
        }
        .onAppear {
            animationToken += 1
        }
        .onChange(of: currentPage) {
            animationToken += 1
            HapticFeedback.selection()
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            PlantQuestBrandLockup(width: 176)

            Spacer(minLength: 8)

            if currentPage < pageCount - 1 {
                Button("跳过") {
                    HapticFeedback.selection()
                    onComplete()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PQColor.forest)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityHint("跳过介绍，前往建立本机调查员身份")
            } else {
                Text("\(currentPage + 1) / \(pageCount)")
                    .font(.caption.bold().monospacedDigit())
                    .foregroundStyle(PQColor.mutedInk)
                    .frame(minWidth: 44, minHeight: 44)
            }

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
        .frame(minHeight: 62)
    }

    private var firstCommissionPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(presentation.statusTitle)
                        .font(.caption.weight(.bold))
                        .tracking(2)
                        .foregroundStyle(PQColor.terracotta)

                    Text(quest.title)
                        .font(.system(.largeTitle, design: .serif, weight: .black))
                        .foregroundStyle(PQColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)

                    Text(quest.hook)
                        .font(.system(.headline, design: .serif, weight: .medium))
                        .foregroundStyle(PQColor.ink.opacity(0.88))
                }

                caseComposition
                    .padding(.top, 14)
                investigatorStamp
                    .padding(.top, 16)
                privacyNote
                    .padding(.top, 12)
                    .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 14)
        }
        .scrollIndicators(.hidden)
    }

    private var caseComposition: some View {
        ZStack(alignment: .bottomLeading) {
            Image("CaseLeafHero")
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 246)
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
            .frame(width: 218)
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
        .frame(height: 270)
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

    private var bottomNavigation: some View {
        VStack(spacing: 12) {
            HStack(spacing: 7) {
                ForEach(0..<pageCount, id: \.self) { index in
                    Capsule()
                        .fill(index == currentPage ? PQColor.forest : PQColor.forest.opacity(0.16))
                        .frame(width: index == currentPage ? 28 : 8, height: 7)
                        .animation(
                            reduceMotion ? nil : PQMotion.selection,
                            value: currentPage
                        )
                }
            }

            Button {
                if currentPage < pageCount - 1 {
                    withAnimation(reduceMotion ? nil : PQMotion.page) {
                        currentPage += 1
                    }
                } else {
                    appState.accept(quest.id)
                    HapticFeedback.investigationCompleted()
                    onComplete()
                }
            } label: {
                HStack(spacing: 12) {
                    Text(currentPage == pageCount - 1 ? presentation.actionTitle : "继续了解")
                        .font(.headline.weight(.bold))
                        .tracking(1.2)
                    Spacer()
                    Image(systemName: currentPage == pageCount - 1 ? "checkmark.circle.fill" : "arrow.right.circle.fill")
                        .font(.title2)
                }
                .padding(.horizontal, 22)
            }
            .buttonStyle(CommissionButtonStyle())
            .accessibilityHint(
                currentPage == pageCount - 1
                    ? "接受\(quest.title)并进入自然调查局"
                    : "前往第 \(currentPage + 2) 页介绍"
            )
        }
    }

    private var privacyNote: some View {
        Label(
            "可建立本机探员身份 · 无需手机号或真实姓名",
            systemImage: "hand.raised.fill"
        )
        .font(.caption.weight(.semibold))
        .foregroundStyle(PQColor.forest.opacity(0.76))
        .multilineTextAlignment(.center)
    }
}

private struct StoryPoint: Identifiable {
    let symbol: String
    let text: String

    var id: String {
        "\(symbol)-\(text)"
    }
}

private struct OnboardingStoryPage: View {
    let eyebrow: String
    let title: String
    let description: String
    let symbol: String
    let accent: Color
    let points: [StoryPoint]
    let isActive: Bool
    let animationToken: Int
    let reduceMotion: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Spacer(minLength: 12)

                OnboardingStoryArtwork(
                    symbol: symbol,
                    accent: accent,
                    supportingSymbols: points.map(\.symbol),
                    isActive: isActive,
                    reduceMotion: reduceMotion
                )
                .frame(maxWidth: .infinity)
                .offset(y: isActive ? 0 : 20)
                .opacity(isActive ? 1 : 0.35)

                VStack(alignment: .leading, spacing: 10) {
                    Text(eyebrow)
                        .font(.caption.bold())
                        .tracking(2)
                        .foregroundStyle(accent)
                    Text(title)
                        .font(.system(.largeTitle, design: .serif, weight: .black))
                        .foregroundStyle(PQColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(description)
                        .font(.body)
                        .foregroundStyle(PQColor.mutedInk)
                        .lineSpacing(5)
                }
                .offset(y: isActive ? 0 : 18)
                .opacity(isActive ? 1 : 0)

                VStack(spacing: 10) {
                    ForEach(Array(points.enumerated()), id: \.element.id) { index, point in
                        HStack(spacing: 13) {
                            Image(systemName: point.symbol)
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(accent)
                                .frame(width: 38, height: 38)
                                .background(accent.opacity(0.11), in: Circle())
                            Text(point.text)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(PQColor.ink)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(
                            PQColor.parchment.opacity(reduceTransparency ? 1 : 0.72),
                            in: RoundedRectangle(cornerRadius: 16)
                        )
                        .offset(x: isActive ? 0 : 28)
                        .opacity(isActive ? 1 : 0)
                        .animation(
                            reduceMotion
                                ? nil
                                : PQMotion.page
                                    .delay(0.10 + Double(index) * 0.08),
                            value: animationToken
                        )
                    }
                }
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .animation(
            reduceMotion ? nil : PQMotion.page,
            value: animationToken
        )
        .accessibilityElement(children: .contain)
    }
}

private struct OnboardingStoryArtwork: View {
    let symbol: String
    let accent: Color
    let supportingSymbols: [String]
    let isActive: Bool
    let reduceMotion: Bool

    var body: some View {
        ZStack {
            UnevenRoundedRectangle(
                topLeadingRadius: 62,
                bottomLeadingRadius: 28,
                bottomTrailingRadius: 74,
                topTrailingRadius: 34
            )
            .fill(
                LinearGradient(
                    colors: [
                        accent.opacity(0.18),
                        PQColor.parchment.opacity(0.82)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: 246, height: 224)
            .rotationEffect(.degrees(isActive || reduceMotion ? -3 : -8))

            RoundedRectangle(cornerRadius: 42)
                .stroke(accent.opacity(0.20), lineWidth: 1.5)
                .frame(width: 188, height: 188)
                .rotationEffect(.degrees(8))

            Image(systemName: symbol)
                .font(.system(size: 72, weight: .semibold))
                .foregroundStyle(accent)
                .symbolRenderingMode(.hierarchical)
                .scaleEffect(isActive ? 1 : 0.82)
                .rotationEffect(.degrees(isActive || reduceMotion ? 0 : -6))

            if let first = supportingSymbols.first {
                StoryFloatingSymbol(symbol: first, accent: accent)
                    .offset(x: -102, y: 62)
                    .rotationEffect(.degrees(-7))
            }

            if supportingSymbols.count > 1 {
                StoryFloatingSymbol(symbol: supportingSymbols[1], accent: accent)
                    .offset(x: 102, y: -66)
                    .rotationEffect(.degrees(8))
            }

            Image(systemName: "sparkles")
                .font(.title2.bold())
                .foregroundStyle(PQColor.sunlight)
                .offset(x: 92, y: 70)
        }
        .frame(height: 254)
        .accessibilityHidden(true)
    }
}

private struct StoryFloatingSymbol: View {
    let symbol: String
    let accent: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.headline.bold())
            .foregroundStyle(.white)
            .frame(width: 48, height: 48)
            .background(accent, in: RoundedRectangle(cornerRadius: 15))
            .overlay {
                RoundedRectangle(cornerRadius: 15)
                    .stroke(.white.opacity(0.48), lineWidth: 1)
                    .padding(3)
            }
            .shadow(color: accent.opacity(0.20), radius: 9, y: 5)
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
        .shadow(color: .black.opacity(0.16), radius: 12, y: 8)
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
                .foregroundStyle(.white.opacity(0.92))
        }
        .shadow(color: .black.opacity(0.16), radius: 6, y: 4)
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
        .foregroundStyle(.white.opacity(0.92))
        .frame(width: 64, height: 112)
        .background(PQColor.forestSolid, in: RoundedRectangle(cornerRadius: 5))
        .overlay {
            RoundedRectangle(cornerRadius: 5)
                .stroke(PQColor.sunlight.opacity(0.52), lineWidth: 1)
                .padding(4)
        }
        .shadow(color: .black.opacity(0.18), radius: 8, y: 6)
        .accessibilityLabel(code)
    }
}

#Preview {
    QuickStartView {}
        .environmentObject(AppState())
}
