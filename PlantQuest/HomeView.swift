import SwiftUI

private struct QuestLaunch: Identifiable {
    let id = UUID()
    let quest: Quest
    let session: QuestSession
}

struct HomeView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @State private var activeQuest: QuestLaunch?
    @State private var pendingQuestStart: Quest?
    @State private var pendingResumeQuest: Quest?
    @State private var isSettingsPresented = false
    @State private var isMapPresented = false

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
        if let session = appState.activeSession(for: quest.id) {
            return "进度已保存：\(session.stage.resumeDescription)。可以从上次离开的地方继续。"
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
        if appState.activeSession(for: quest.id) != nil {
            return "继续调查"
        }
        return hasAcceptedQuest ? "开始调查" : "接受委托"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Image("PaperTexture")
                    .resizable(resizingMode: .tile)
                    .ignoresSafeArea()
                    .overlay(
                        colorScheme == .dark
                            ? Color.black.opacity(0.68)
                            : PQColor.fieldPaper.opacity(0.2)
                    )

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        header
                        heroCaseFile
                        explorationMapEntry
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
            .fullScreenCover(item: $activeQuest) { launch in
                QuestFlowView(
                    quest: launch.quest,
                    initialSession: launch.session
                ) { completedSession in
                    appState.recordCompletion(
                        of: launch.quest.id,
                        evidenceCount: launch.quest.evidence.count,
                        photoPaths: completedSession.evidencePhotoPaths,
                        session: completedSession
                    )
                }
            }
            .sheet(isPresented: $isSettingsPresented) {
                SettingsView()
            }
            .sheet(item: $pendingQuestStart) { selectedQuest in
                QuestStartReminderSheet(
                    quest: selectedQuest,
                    onContinue: {
                        pendingQuestStart = nil
                        Task {
                            try? await Task.sleep(for: .milliseconds(220))
                            activeQuest = QuestLaunch(
                                quest: selectedQuest,
                                session: QuestSession(questID: selectedQuest.id)
                            )
                        }
                    },
                    onCancel: {
                        pendingQuestStart = nil
                    }
                )
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
                .presentationBackground(PQColor.fieldPaper)
            }
            .sheet(item: $pendingResumeQuest) { selectedQuest in
                QuestResumeChoiceSheet(
                    quest: selectedQuest,
                    latestSession: appState.activeSession(for: selectedQuest.id),
                    preservedSessions: appState.preservedSessions(
                        for: selectedQuest.id
                    ),
                    onContinueLatest: { latestSession in
                        launchQuest(selectedQuest, session: latestSession)
                    },
                    onStartNew: {
                        appState.preserveActiveSession(for: selectedQuest.id)
                        launchQuest(
                            selectedQuest,
                            session: QuestSession(questID: selectedQuest.id)
                        )
                    },
                    onLoadPreserved: { preservedSession in
                        appState.preserveActiveSession(for: selectedQuest.id)
                        launchQuest(selectedQuest, session: preservedSession)
                    },
                    onCancel: {
                        pendingResumeQuest = nil
                    }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
                .presentationBackground(PQColor.fieldPaper)
            }
            .sheet(isPresented: $isMapPresented) {
                CampusMapExplorerView { selectedQuest in
                    appState.accept(selectedQuest.id)
                    isMapPresented = false
                    Task {
                        try? await Task.sleep(for: .milliseconds(320))
                        requestQuestStart(selectedQuest)
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            PlantQuestBrandLockup(width: 170)

            Spacer(minLength: 4)

            Text("LV.\(appState.investigatorProgress.level)")
                .font(.caption.bold().monospacedDigit())
                .foregroundStyle(PQColor.forest)
                .padding(.horizontal, 10)
                .frame(minHeight: 36)
                .background(PQColor.sprout.opacity(0.2), in: Capsule())
                .accessibilityLabel(
                    "调查员等级 \(appState.investigatorProgress.level)"
                )

            Button {
                isSettingsPresented = true
            } label: {
                Label("设置", systemImage: "gearshape.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PQColor.forest)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 48)
                    .background(PQColor.fieldPaper.opacity(0.9), in: Capsule())
                    .overlay {
                        Capsule()
                            .stroke(PQColor.forest.opacity(0.22), lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .contentShape(Capsule())
            .zIndex(1)
            .accessibilityLabel("打开调查员设置")
            .accessibilityHint("调整声音、触觉、调查体验和隐私选项")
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
                        .background(PQColor.forestSolid.opacity(0.88), in: Capsule())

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
                    requestQuestStart(quest)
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
        .shadow(color: .black.opacity(0.15), radius: 18, y: 10)
    }

    private var explorationMapEntry: some View {
        Button {
            isMapPresented = true
        } label: {
            HStack(spacing: 15) {
                Image(systemName: "map.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(PQColor.forestSolid, in: RoundedRectangle(cornerRadius: 16))

                VStack(alignment: .leading, spacing: 4) {
                    Text("校园探索地图")
                        .font(.headline)
                        .foregroundStyle(PQColor.ink)
                    Text("4 个调查点 · 状态随案件进度更新")
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                }

                Spacer()
                Image(systemName: "chevron.right")
                    .font(.subheadline.bold())
                    .foregroundStyle(PQColor.moss)
            }
            .padding(14)
            .background(PQColor.parchment.opacity(0.76), in: RoundedRectangle(cornerRadius: 20))
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .stroke(PQColor.forest.opacity(0.10), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("查看校园调查点和案件状态")
    }

    private var secondaryCases: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .firstTextBaseline) {
                Text("后续委托")
                    .font(.title3.bold())
                    .foregroundStyle(PQColor.ink)
                Spacer()
                Text("\(appState.completedQuestCount) / \(SampleContent.allQuests.count) 已结案")
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
            }

            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 12) {
                    secondaryCaseButtons
                }
            } else {
                HStack(spacing: 12) {
                    secondaryCaseButtons
                }
            }
        }
    }

    @ViewBuilder
    private var secondaryCaseButtons: some View {
        ForEach(Array(SampleContent.allQuests.dropFirst())) { secondaryQuest in
            Button {
                appState.accept(secondaryQuest.id)
                requestQuestStart(secondaryQuest)
            } label: {
                SecondaryCaseFile(
                    quest: secondaryQuest,
                    isAccepted: appState.hasAccepted(secondaryQuest.id),
                    isCompleted: appState.hasCompleted(secondaryQuest.id)
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func requestQuestStart(_ selectedQuest: Quest) {
        if appState.activeSession(for: selectedQuest.id) != nil {
            pendingResumeQuest = selectedQuest
        } else {
            pendingQuestStart = selectedQuest
        }
    }

    private func launchQuest(_ quest: Quest, session: QuestSession) {
        pendingResumeQuest = nil
        Task {
            try? await Task.sleep(for: .milliseconds(220))
            activeQuest = QuestLaunch(quest: quest, session: session)
        }
    }
}

private struct QuestResumeChoiceSheet: View {
    let quest: Quest
    let latestSession: QuestSession?
    let preservedSessions: [QuestSession]
    let onContinueLatest: (QuestSession) -> Void
    let onStartNew: () -> Void
    let onLoadPreserved: (QuestSession) -> Void
    let onCancel: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            if reduceTransparency {
                PQColor.fieldPaper
            } else {
                Image("PaperTexture")
                    .resizable(resizingMode: .tile)
                    .overlay(PQColor.fieldPaper.opacity(0.18))
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: "tray.full.fill")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .frame(width: 54, height: 54)
                            .background(
                                PQColor.forestSolid,
                                in: RoundedRectangle(cornerRadius: 17)
                            )

                        VStack(alignment: .leading, spacing: 4) {
                            Text(quest.caseNumber)
                                .font(.caption.bold().monospacedDigit())
                                .foregroundStyle(PQColor.terracotta)
                            Text("选择一份调查记录")
                                .font(.system(.title2, design: .serif, weight: .bold))
                                .foregroundStyle(PQColor.ink)
                            Text("新建调查会单独保存，不会覆盖旧记录。")
                                .font(.subheadline)
                                .foregroundStyle(PQColor.mutedInk)
                        }
                    }

                    if let latestSession {
                        Button {
                            onContinueLatest(latestSession)
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                Label(
                                    "继续上次调查",
                                    systemImage: "arrow.turn.down.right"
                                )
                                .font(.headline)
                                Text(latestSession.stage.resumeDescription)
                                    .font(.subheadline)
                                    .foregroundStyle(PQColor.mutedInk)
                                Text(sessionTimestamp(latestSession))
                                    .font(.caption)
                                    .foregroundStyle(PQColor.forest)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                        }
                        .buttonStyle(.plain)
                        .background(
                            PQColor.sprout.opacity(0.16),
                            in: RoundedRectangle(cornerRadius: 18)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 18)
                                .stroke(PQColor.forest.opacity(0.18), lineWidth: 1)
                        }
                    }

                    Button(action: onStartNew) {
                        Label("新建一份调查", systemImage: "plus.circle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(PrimaryActionButtonStyle())

                    if !preservedSessions.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("较早的存档")
                                .font(.headline)
                                .foregroundStyle(PQColor.ink)

                            ForEach(
                                Array(preservedSessions.enumerated()),
                                id: \.offset
                            ) { index, preservedSession in
                                Button {
                                    onLoadPreserved(preservedSession)
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "archivebox.fill")
                                            .foregroundStyle(PQColor.terracotta)
                                            .frame(width: 34, height: 34)
                                            .background(
                                                PQColor.terracotta.opacity(0.12),
                                                in: Circle()
                                            )
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text("存档 \(index + 1)")
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(PQColor.ink)
                                            Text(
                                                "\(preservedSession.stage.resumeDescription) · \(sessionTimestamp(preservedSession))"
                                            )
                                            .font(.caption)
                                            .foregroundStyle(PQColor.mutedInk)
                                            .lineLimit(2)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption.bold())
                                            .foregroundStyle(PQColor.moss)
                                    }
                                    .padding(14)
                                    .background(
                                        PQColor.parchment.opacity(0.72),
                                        in: RoundedRectangle(cornerRadius: 16)
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(
                                    "载入存档 \(index + 1)，\(preservedSession.stage.resumeDescription)"
                                )
                            }
                        }
                    }

                    Button("暂不进入", action: onCancel)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PQColor.forest)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 22)
                .padding(.vertical, 20)
            }
        }
    }

    private func sessionTimestamp(_ session: QuestSession) -> String {
        guard let startedAt = session.startedAt else {
            return "尚未进入现场"
        }
        return startedAt.formatted(date: .abbreviated, time: .shortened)
    }
}

private struct QuestStartReminderSheet: View {
    let quest: Quest
    let onContinue: () -> Void
    let onCancel: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            if reduceTransparency {
                PQColor.fieldPaper
            } else {
                Image("PaperTexture")
                    .resizable(resizingMode: .tile)
                    .overlay(PQColor.fieldPaper.opacity(0.18))
            }

            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: "leaf.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 52)
                        .background(PQColor.forestSolid, in: RoundedRectangle(cornerRadius: 16))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(quest.caseNumber)
                            .font(.caption.bold().monospacedDigit())
                            .foregroundStyle(PQColor.terracotta)
                        Text("出发前，先看一眼")
                            .font(.system(.title2, design: .serif, weight: .bold))
                            .foregroundStyle(PQColor.ink)
                    }

                    Spacer()

                    Button(action: onCancel) {
                        Image(systemName: "xmark")
                            .font(.subheadline.bold())
                            .frame(width: 44, height: 44)
                            .background(PQColor.forest.opacity(0.09), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(PQColor.forest)
                    .accessibilityLabel("稍后再开始")
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("先别急着下结论")
                        .font(.headline)
                        .foregroundStyle(PQColor.ink)
                    Text("到现场看看叶片、背面和周围环境，再决定哪种解释更合理。")
                        .font(.body)
                        .foregroundStyle(PQColor.mutedInk)
                        .lineSpacing(3)
                }

                HStack(spacing: 10) {
                    ReminderFact(symbol: "clock.fill", text: "约 \(quest.duration) 分钟")
                    ReminderFact(symbol: "location.fill", text: quest.location)
                    ReminderFact(symbol: "lock.fill", text: "记录留在本机")
                }

                Button("查看案件档案", action: onContinue)
                    .buttonStyle(PrimaryActionButtonStyle())
                    .accessibilityHint("进入\(quest.title)任务说明")

                Button("稍后再去", action: onCancel)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PQColor.forest)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 22)
            .padding(.vertical, 20)
        }
        .accessibilityElement(children: .contain)
    }
}

private struct ReminderFact: View {
    let symbol: String
    let text: String

    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PQColor.forest)
            Text(text)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(PQColor.mutedInk)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.78)
        }
        .frame(maxWidth: .infinity, minHeight: 68)
        .padding(.horizontal, 6)
        .background(PQColor.sprout.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
    }
}

private extension QuestStage {
    var resumeDescription: String {
        switch self {
        case .briefing: "案件档案尚未阅读完成"
        case .locating: "正在前往调查现场"
        case .investigating: "现场证据尚未收集完成"
        case .reviewingEvidence: "证据正在等待复核"
        case .reasoning: "推理工作台尚未完成"
        case .spatialConclusion: "空间证据链等待生成档案"
        case .conclusion: "调查结论等待归档"
        case .completed: "案件已经完成"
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
    let quest: Quest
    let isAccepted: Bool
    let isCompleted: Bool

    private var accent: Color {
        quest.template == .seasonalRevisit ? PQColor.sunlight : PQColor.moss
    }

    private var status: String {
        if isCompleted { return "已结案" }
        return isAccepted ? "继续调查" : "可接受"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: quest.symbol)
                    .font(.headline)
                    .foregroundStyle(PQColor.forest)
                    .frame(width: 38, height: 38)
                    .background(accent.opacity(0.26), in: Circle())
                Spacer()
                Image(systemName: isCompleted ? "checkmark.circle.fill" : "arrow.up.right")
                    .font(.caption.bold())
                    .foregroundStyle(isCompleted ? PQColor.forest : PQColor.mutedInk)
            }

            Spacer(minLength: 8)

            Text(quest.caseNumber)
                .font(.caption2.bold().monospacedDigit())
                .foregroundStyle(PQColor.terracotta)
            Text(quest.title)
                .font(.headline)
                .foregroundStyle(PQColor.ink)
                .lineLimit(2)
            Text(status)
                .font(.caption)
                .foregroundStyle(isCompleted ? PQColor.forest : PQColor.mutedInk)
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
        .shadow(color: .black.opacity(0.08), radius: 9, y: 5)
        .accessibilityElement(children: .combine)
        .accessibilityHint("打开\(quest.title)")
    }
}
