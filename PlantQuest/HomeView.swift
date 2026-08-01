import SwiftUI

private struct QuestLaunch: Identifiable {
    let id = UUID()
    let quest: Quest
    let session: QuestSession
}

private enum HomeSheetRoute: Identifiable {
    case questStart(Quest)
    case questResume(Quest)
    case map

    var id: String {
        switch self {
        case let .questStart(quest):
            "start-\(quest.id)"
        case let .questResume(quest):
            "resume-\(quest.id)"
        case .map:
            "map"
        }
    }
}

struct HomeView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var classroomStore: ClassroomStore
    @EnvironmentObject private var profileStore: InvestigatorProfileStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("hasDismissedHomeGuide") private var hasDismissedHomeGuide = false
    @State private var activeQuest: QuestLaunch?
    @State private var sheetRoute: HomeSheetRoute?
    @State private var pendingQuestLaunch: QuestLaunch?
    @State private var pendingQuestStart: Quest?
    @State private var showsClassroomJoin = false
    @State private var classroomToLeave: Classroom?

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
                PaperBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        header
                        if !hasDismissedHomeGuide && !hasAcceptedQuest {
                            homeGuidance
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                        classroomTasks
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
            .sheet(item: $sheetRoute, onDismiss: handleSheetDismiss) { route in
                homeSheet(for: route)
            }
            .fullScreenCover(isPresented: $showsClassroomJoin) {
                ClassroomJoinView()
            }
            .alert(item: $classroomToLeave) { classroom in
                Alert(
                    title: Text("退出\(classroom.name)？"),
                    message: Text("退出后，这个班级的任务会从首页隐藏；重新输入班级码即可再次加入。已提交的作品不会删除。"),
                    primaryButton: .destructive(Text("退出班级")) {
                        guard let studentID = profileStore.profile?.id else { return }
                        classroomStore.leaveClassroom(
                            classroomID: classroom.id,
                            studentProfileID: studentID
                        )
                    },
                    secondaryButton: .cancel(Text("取消"))
                )
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
    }

    private var joinedClassroomAssignments: [ClassroomAssignment] {
        guard let studentID = profileStore.profile?.id else { return [] }
        return classroomStore.assignments(for: studentID)
    }

    private var joinedClassrooms: [Classroom] {
        guard let studentID = profileStore.profile?.id else { return [] }
        return classroomStore.classrooms(for: studentID)
    }

    @ViewBuilder
    private var classroomTasks: some View {
        VStack(alignment: .leading, spacing: 12) {
            if joinedClassrooms.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 14) {
                        Image(systemName: "number.square.fill")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .frame(width: 50, height: 50)
                            .background(PQColor.sky, in: RoundedRectangle(cornerRadius: 15))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("先加入你的班级")
                                .font(.headline)
                                .foregroundStyle(PQColor.ink)
                            Text("输入老师给你的六位班级码。加入后，老师发布的任务会自动出现。")
                                .font(.caption)
                                .foregroundStyle(PQColor.mutedInk)
                        }
                        Spacer()
                    }

                    Button {
                        showsClassroomJoin = true
                    } label: {
                        Label("输入班级码", systemImage: "person.3.fill")
                    }
                    .buttonStyle(PrimaryActionButtonStyle())
                    .accessibilityIdentifier("home.classroom.enterCode")
                }
                .paperCard(padding: 14)
            } else {
                ForEach(joinedClassrooms) { classroom in
                    HStack(spacing: 12) {
                        Image(systemName: "person.3.fill")
                            .foregroundStyle(.white)
                            .frame(width: 42, height: 42)
                            .background(PQColor.sky, in: RoundedRectangle(cornerRadius: 13))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(classroom.name)
                                .font(.headline)
                                .foregroundStyle(PQColor.ink)
                            Text("\(classroom.teacherName) · 已加入")
                                .font(.caption)
                                .foregroundStyle(PQColor.mutedInk)
                        }
                        Spacer()
                        Menu {
                            Button(role: .destructive) {
                                classroomToLeave = classroom
                            } label: {
                                Label("退出班级", systemImage: "rectangle.portrait.and.arrow.right")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .foregroundStyle(PQColor.forest)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("管理\(classroom.name)")
                    }
                    .paperCard(padding: 12)
                }

                PlantQuestSectionHeading(
                    title: "老师布置的任务",
                    trailingText: "\(joinedClassroomAssignments.count) 个"
                )
                if joinedClassroomAssignments.isEmpty {
                    HStack(spacing: 12) {
                        Image(systemName: "clock.badge.questionmark")
                            .font(.title2)
                            .foregroundStyle(PQColor.terracotta)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("暂时没有新任务")
                                .font(.headline)
                                .foregroundStyle(PQColor.ink)
                            Text("老师发布后会自动显示在这里。")
                                .font(.caption)
                                .foregroundStyle(PQColor.mutedInk)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .paperCard(padding: 14)
                } else {
                    ForEach(joinedClassroomAssignments) { assignment in
                        StudentClassroomAssignmentCard(
                            assignment: assignment,
                            startQuest: {
                                guard let joinedQuest = SampleContent.quest(id: assignment.questID) else {
                                    return
                                }
                                if !appState.hasAccepted(joinedQuest.id) {
                                    appState.accept(joinedQuest.id)
                                }
                                requestQuestStart(joinedQuest)
                            }
                        )
                    }
                }

                Button {
                    showsClassroomJoin = true
                } label: {
                    Label("加入其他班级", systemImage: "person.badge.plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(PQColor.forest)
                .accessibilityIdentifier("home.classroom.enterAnotherCode")
            }
        }
    }

    private var homeGuidance: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("第一次调查，从这里开始")
                        .font(.headline)
                        .foregroundStyle(PQColor.ink)
                    Text("跟着三步走，不需要提前记住所有功能。")
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                }
                Spacer(minLength: 8)
                Button {
                    withAnimation(reduceMotion ? nil : PQMotion.selection) {
                        hasDismissedHomeGuide = true
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.bold())
                        .foregroundStyle(PQColor.mutedInk)
                        .frame(width: 44, height: 44)
                        .background(PQColor.fieldPaper.opacity(0.68), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭首次调查指引")
            }

            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 10) {
                        HomeGuideStep(number: 1, symbol: "doc.text.fill", text: "读委托")
                        HomeGuideStep(number: 2, symbol: "location.fill", text: "去现场")
                        HomeGuideStep(number: 3, symbol: "camera.macro", text: "找证据")
                    }
                } else {
                    HStack(alignment: .top, spacing: 8) {
                        HomeGuideStep(number: 1, symbol: "doc.text.fill", text: "读委托")
                        HomeGuideConnector()
                        HomeGuideStep(number: 2, symbol: "location.fill", text: "去现场")
                        HomeGuideConnector()
                        HomeGuideStep(number: 3, symbol: "camera.macro", text: "找证据")
                    }
                }
            }
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [
                    PQColor.skySurface.opacity(0.94),
                    PQColor.sproutSurface.opacity(0.94)
                ],
                startPoint: .leading,
                endPoint: .trailing
            ),
            in: RoundedRectangle(cornerRadius: 22)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .stroke(PQColor.forest.opacity(0.09), lineWidth: 1)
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
            sheetRoute = .map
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
        guard
            sheetRoute == nil,
            activeQuest == nil,
            pendingQuestLaunch == nil
        else { return }

        if appState.activeSession(for: selectedQuest.id) != nil {
            sheetRoute = .questResume(selectedQuest)
        } else {
            sheetRoute = .questStart(selectedQuest)
        }
    }

    private func launchQuest(_ quest: Quest, session: QuestSession) {
        guard pendingQuestLaunch == nil, activeQuest == nil else { return }
        pendingQuestLaunch = QuestLaunch(quest: quest, session: session)
        sheetRoute = nil
    }

    private func handleSheetDismiss() {
        if let pendingQuestLaunch {
            self.pendingQuestLaunch = nil
            activeQuest = pendingQuestLaunch
            return
        }

        if let pendingQuestStart {
            self.pendingQuestStart = nil
            requestQuestStart(pendingQuestStart)
        }
    }

    @ViewBuilder
    private func homeSheet(for route: HomeSheetRoute) -> some View {
        switch route {
        case let .questStart(selectedQuest):
            QuestStartReminderSheet(
                quest: selectedQuest,
                onContinue: {
                    launchQuest(
                        selectedQuest,
                        session: QuestSession(questID: selectedQuest.id)
                    )
                },
                onCancel: {
                    sheetRoute = nil
                }
            )
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(32)
            .presentationBackground(PQColor.fieldPaper)

        case let .questResume(selectedQuest):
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
                onDeleteLatest: {
                    appState.clearActiveSession(for: selectedQuest.id)
                },
                onDeletePreserved: { preservedSession in
                    appState.deletePreservedSession(
                        preservedSession,
                        for: selectedQuest.id
                    )
                },
                onCancel: {
                    sheetRoute = nil
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(32)
            .presentationBackground(PQColor.fieldPaper)

        case .map:
            CampusMapExplorerView { selectedQuest in
                guard pendingQuestStart == nil else { return }
                appState.accept(selectedQuest.id)
                pendingQuestStart = selectedQuest
                sheetRoute = nil
            }

        }
    }
}

private struct ClassroomJoinView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var classroomStore: ClassroomStore
    @EnvironmentObject private var profileStore: InvestigatorProfileStore
    @AppStorage("demoModeEnabled") private var demoModeEnabled = true
    @State private var code = ""
    @State private var message: String?
    @FocusState private var isCodeFieldFocused: Bool

    var body: some View {
        ZStack {
            PaperBackground()
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        SectionEyebrow(text: "加入班级")
                        Text("输入班级码")
                            .font(.largeTitle.bold())
                            .foregroundStyle(PQColor.ink)
                    }
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .frame(width: 44, height: 44)
                            .background(PQColor.parchment, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("关闭")
                }

                TextField("六位数字", text: codeBinding)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .focused($isCodeFieldFocused)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 32, weight: .bold, design: .monospaced))
                    .tracking(8)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 68)
                    .background(PQColor.parchment, in: RoundedRectangle(cornerRadius: 18))
                    .accessibilityLabel("班级码")
                    .accessibilityIdentifier("classroom.join.code")
                    .onSubmit {
                        guard code.count == 6 else { return }
                        join(code: code)
                    }

                if demoModeEnabled {
                    Button {
                        join(code: "381726")
                    } label: {
                        Label("直接加入演示班级", systemImage: "play.rectangle.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .tint(PQColor.forest)
                }

                if let message {
                    Label(message, systemImage: "exclamationmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(PQColor.terracotta)
                }

                Button("加入班级") {
                    join(code: code)
                }
                .buttonStyle(PrimaryActionButtonStyle())
                .disabled(code.count != 6)
                .opacity(code.count == 6 ? 1 : 0.48)
                .accessibilityIdentifier("classroom.join.confirm")
            }
            .padding(PQSpacing.md)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(250))
            isCodeFieldFocused = true
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    isCodeFieldFocused = false
                }
            }
        }
    }

    private var codeBinding: Binding<String> {
        Binding(
            get: { code },
            set: { newValue in
                code = String(newValue.filter(\.isNumber).prefix(6))
                message = nil
            }
        )
    }

    private func join(code: String) {
        guard let student = profileStore.profile else {
            message = "请先完成学生资料。"
            return
        }
        if demoModeEnabled, code == "381726", classroomStore.classroom(code: code) == nil {
            classroomStore.seedDemoClassroom(
                teacherName: "林老师",
                currentStudent: student
            )
        }
        switch classroomStore.joinClassroom(code: code, student: student) {
        case .joined, .alreadyJoined:
            isCodeFieldFocused = false
            HapticFeedback.investigationCompleted()
            dismiss()
        case .invalidCode:
            message = "没有找到这个班级，请检查数字。"
            isCodeFieldFocused = true
            HapticFeedback.warning()
        }
    }
}

private struct StudentClassroomAssignmentCard: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var classroomStore: ClassroomStore
    @EnvironmentObject private var profileStore: InvestigatorProfileStore

    let assignment: ClassroomAssignment
    let startQuest: () -> Void

    private var quest: Quest? { SampleContent.quest(id: assignment.questID) }

    private var classroomName: String {
        assignment.classroomID
            .flatMap(classroomStore.classroom)
            .map(\.name) ?? "课堂任务"
    }

    private var completedSession: QuestSession? {
        appState.completedSession(for: assignment.questID)
    }

    private var latestSubmission: ClassroomSubmission? {
        guard let studentID = profileStore.profile?.id else { return nil }
        return classroomStore.latestSubmission(
            assignmentID: assignment.id,
            studentProfileID: studentID
        )
    }

    private var hasUnsubmittedWork: Bool {
        guard let completedSession else { return false }
        return latestSubmission?.session != completedSession
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 13) {
                Image(systemName: quest?.symbol ?? "leaf.fill")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .frame(width: 50, height: 50)
                    .background(PQColor.terracotta, in: RoundedRectangle(cornerRadius: 15))
                VStack(alignment: .leading, spacing: 3) {
                    Text(quest?.title ?? "课堂调查")
                        .font(.headline)
                        .foregroundStyle(PQColor.ink)
                    Text("\(classroomName) · \(assignment.teacherName) 发布")
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                }
                Spacer(minLength: 0)
                Text(assignment.status == .active ? "进行中" : "已结束")
                    .font(.caption2.bold())
                    .foregroundStyle(assignment.status == .active ? PQColor.forest : PQColor.mutedInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(PQColor.sproutSurface, in: Capsule())
            }

            if let review = latestSubmission?.review {
                VStack(alignment: .leading, spacing: 5) {
                    Label("老师已评价", systemImage: "checkmark.seal.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(PQColor.forest)
                    Text(review.comment.isEmpty ? "打开作品查看评价结果。" : review.comment)
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(PQColor.sproutSurface, in: RoundedRectangle(cornerRadius: 14))
            }

            if assignment.status == .active {
                if hasUnsubmittedWork {
                    Button {
                        submitCompletedWork()
                    } label: {
                        Label("提交给老师", systemImage: "paperplane.fill")
                    }
                    .buttonStyle(PrimaryActionButtonStyle())
                } else if let latestSubmission {
                    HStack {
                        Label("已提交第 \(latestSubmission.version) 版", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(PQColor.forest)
                        Spacer()
                        Button("再次调查") { startQuest() }
                            .font(.subheadline.bold())
                            .foregroundStyle(PQColor.forest)
                    }
                    .frame(minHeight: 44)
                } else {
                    Button(action: startQuest) {
                        Label(
                            appState.activeSession(for: assignment.questID) == nil
                                ? "开始课堂调查"
                                : "继续课堂调查",
                            systemImage: "arrow.right.circle.fill"
                        )
                    }
                    .buttonStyle(PrimaryActionButtonStyle())
                }
            } else if latestSubmission == nil {
                Text("任务已结束，当前没有可提交的作品。")
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
            }
        }
        .paperCard()
    }

    private func submitCompletedWork() {
        guard
            let student = profileStore.profile,
            let completedSession
        else { return }
        if classroomStore.submit(
            assignment: assignment,
            student: student,
            session: completedSession
        ) != nil {
            HapticFeedback.investigationCompleted()
        }
    }
}

private struct HomeGuideStep: View {
    let number: Int
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 9) {
            ZStack {
                Circle()
                    .fill(PQColor.forest)
                Image(systemName: symbol)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
            }
            .frame(width: 36, height: 36)

            Text("\(number). \(text)")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(PQColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct HomeGuideConnector: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.caption2.bold())
            .foregroundStyle(PQColor.moss.opacity(0.56))
            .padding(.top, 12)
    }
}

private struct QuestResumeChoiceSheet: View {
    let quest: Quest
    let latestSession: QuestSession?
    let preservedSessions: [QuestSession]
    let onContinueLatest: (QuestSession) -> Void
    let onStartNew: () -> Void
    let onLoadPreserved: (QuestSession) -> Void
    let onDeleteLatest: () -> Void
    let onDeletePreserved: (QuestSession) -> Void
    let onCancel: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var pendingDeletion: PendingSaveDeletion?

    var body: some View {
        ZStack {
            sheetBackground

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    sheetHeader
                    latestSessionSection

                    Button(action: onStartNew) {
                        Label("新建一份调查", systemImage: "plus.circle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(PrimaryActionButtonStyle())

                    preservedSessionSection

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
        .alert(item: $pendingDeletion) { deletion in
            Alert(
                title: Text("删除这份存档？"),
                message: Text(
                    "「\(deletion.title)」删除后无法恢复，其他调查记录不会受影响。"
                ),
                primaryButton: .destructive(Text("删除")) {
                    if deletion.isLatest {
                        onDeleteLatest()
                    } else {
                        onDeletePreserved(deletion.session)
                    }
                },
                secondaryButton: .cancel(Text("取消"))
            )
        }
    }

    @ViewBuilder
    private var sheetBackground: some View {
        if reduceTransparency {
            PQColor.fieldPaper
        } else {
            Image("PaperTexture")
                .resizable(resizingMode: .tile)
                .overlay(PQColor.fieldPaper.opacity(0.18))
        }
    }

    private var sheetHeader: some View {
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
    }

    @ViewBuilder
    private var latestSessionSection: some View {
        if let latestSession {
            HStack(spacing: 4) {
                Button {
                    onContinueLatest(latestSession)
                } label: {
                    VStack(alignment: .leading, spacing: 7) {
                        Label("继续上次调查", systemImage: "arrow.turn.down.right")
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

                deleteButton(
                    label: "删除上次调查存档",
                    deletion: PendingSaveDeletion(
                        title: "上次调查",
                        session: latestSession,
                        isLatest: true
                    )
                )
                .padding(.trailing, 8)
            }
            .background(
                PQColor.sprout.opacity(0.16),
                in: RoundedRectangle(cornerRadius: 18)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .stroke(PQColor.forest.opacity(0.18), lineWidth: 1)
            }
        }
    }

    @ViewBuilder
    private var preservedSessionSection: some View {
        if !preservedSessions.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("较早的存档")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)

                ForEach(Array(preservedSessions.enumerated()), id: \.offset) {
                    index,
                    session in
                    preservedSessionRow(index: index, session: session)
                }
            }
        }
    }

    private func preservedSessionRow(
        index: Int,
        session: QuestSession
    ) -> some View {
        let title = "存档 \(index + 1)"
        let detail = "\(session.stage.resumeDescription) · \(sessionTimestamp(session))"

        return HStack(spacing: 4) {
            Button {
                onLoadPreserved(session)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "archivebox.fill")
                        .foregroundStyle(PQColor.terracotta)
                        .frame(width: 34, height: 34)
                        .background(PQColor.terracotta.opacity(0.12), in: Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(PQColor.ink)
                        Text(detail)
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
            }
            .buttonStyle(.plain)
            .accessibilityLabel("载入\(title)，\(session.stage.resumeDescription)")

            deleteButton(
                label: "删除\(title)",
                deletion: PendingSaveDeletion(
                    title: title,
                    session: session,
                    isLatest: false
                )
            )
            .padding(.trailing, 6)
        }
        .background(
            PQColor.parchment.opacity(0.72),
            in: RoundedRectangle(cornerRadius: 16)
        )
    }

    private func deleteButton(
        label: String,
        deletion: PendingSaveDeletion
    ) -> some View {
        Button {
            pendingDeletion = deletion
        } label: {
            Image(systemName: "trash")
                .font(.body.weight(.semibold))
                .foregroundStyle(.red)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func sessionTimestamp(_ session: QuestSession) -> String {
        guard let startedAt = session.startedAt else {
            return "尚未进入现场"
        }
        return startedAt.formatted(date: .abbreviated, time: .shortened)
    }
}

private struct PendingSaveDeletion: Identifiable {
    let id = UUID()
    let title: String
    let session: QuestSession
    let isLatest: Bool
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
                    .ignoresSafeArea()
            } else {
                Image("PaperTexture")
                    .resizable(resizingMode: .tile)
                    .overlay(PQColor.fieldPaper.opacity(0.18))
                    .ignoresSafeArea()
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

extension QuestStage {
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
