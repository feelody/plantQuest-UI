import SwiftUI
import UIKit

struct TeacherAppShellView: View {
    private enum Tab: Hashable {
        case classroom
        case tasks
        case submissions
        case profile
    }

    @State private var selection: Tab = .classroom

    var body: some View {
        TabView(selection: $selection) {
            TeacherClassroomView(openTasks: { selection = .tasks })
                .tag(Tab.classroom)
                .tabItem { Label("课堂", systemImage: "person.3.fill") }

            TeacherTasksView()
                .tag(Tab.tasks)
                .tabItem { Label("任务", systemImage: "square.and.pencil") }

            TeacherSubmissionsView()
                .tag(Tab.submissions)
                .tabItem { Label("作品", systemImage: "tray.full.fill") }

            TeacherProfileView()
                .tag(Tab.profile)
                .tabItem { Label("我的", systemImage: "person.crop.circle.fill") }
        }
        .tint(PQColor.forest)
    }
}

private struct TeacherClassroomView: View {
    @EnvironmentObject private var classroomStore: ClassroomStore
    @EnvironmentObject private var profileStore: InvestigatorProfileStore
    @AppStorage("demoModeEnabled") private var demoModeEnabled = true
    let openTasks: () -> Void

    private var classroomAssignments: [ClassroomAssignment] {
        guard let classroomID = primaryClassroom?.id else { return [] }
        return classroomStore.assignments.filter { $0.classroomID == classroomID }
    }

    private var activeAssignments: [ClassroomAssignment] {
        classroomAssignments
            .filter { $0.status == .active }
            .sorted { $0.createdAt > $1.createdAt }
    }

    private var closedAssignments: [ClassroomAssignment] {
        classroomAssignments
            .filter { $0.status == .closed }
            .sorted { $0.createdAt > $1.createdAt }
    }

    private var submissionCount: Int {
        classroomAssignments.reduce(0) {
            $0 + classroomStore.submissions(for: $1.id).count
        }
    }

    private var teacherName: String {
        profileStore.teacherProfile?.displayName ?? "科学老师"
    }

    private var primaryClassroom: Classroom? {
        classroomStore.primaryClassroom(for: teacherName)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        PlantQuestPageIntro(
                            title: "我的课堂",
                            subtitle: "发布调查任务，查看学生参与和提交进度。",
                            symbol: "person.3.fill",
                            accent: PQColor.sky,
                            kicker: "教师工作台"
                        )

                        if let primaryClassroom {
                            TeacherClassroomAccessCard(classroom: primaryClassroom)
                        }

                        HStack(spacing: PQSpacing.sm) {
                            TeacherMetric(value: "\(activeAssignments.count)", label: "进行中")
                            TeacherMetric(
                                value: "\(primaryClassroom.map { classroomStore.participantCount(forClassroom: $0.id) } ?? 0)",
                                label: "已加入"
                            )
                            TeacherMetric(value: "\(submissionCount)", label: "已提交")
                        }

                        PlantQuestSectionHeading(
                            title: "进行中的任务",
                            subtitle: "发布后会自动出现在班级成员首页"
                        )

                        if activeAssignments.isEmpty {
                            TeacherEmptyCard(
                                symbol: "paperplane.fill",
                                title: "还没有发布任务",
                                detail: "从任务库选择调查并发布给当前班级。",
                                actionTitle: "选择任务",
                                action: openTasks
                            )
                            if demoModeEnabled {
                                Button {
                                    classroomStore.seedDemoClassroom(
                                        teacherName: teacherName,
                                        currentStudent: profileStore.profile
                                    )
                                    HapticFeedback.investigationCompleted()
                                } label: {
                                    Label("载入演示课堂", systemImage: "play.rectangle.fill")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .tint(PQColor.forest)
                            }
                        } else {
                            ForEach(activeAssignments) { assignment in
                                TeacherAssignmentCard(assignment: assignment)
                            }
                        }

                        if !closedAssignments.isEmpty {
                            PlantQuestSectionHeading(title: "已结束", trailingText: "可重新开放")
                            ForEach(closedAssignments) { assignment in
                                TeacherAssignmentCard(assignment: assignment)
                            }
                        }
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(PQSpacing.md)
                    .padding(.bottom, PQSpacing.xl)
                }
            }
            .onAppear {
                _ = classroomStore.ensurePrimaryClassroom(for: teacherName)
            }
        }
    }
}

private struct TeacherTasksView: View {
    @EnvironmentObject private var classroomStore: ClassroomStore
    @EnvironmentObject private var profileStore: InvestigatorProfileStore
    @State private var publishedAssignment: ClassroomAssignment?

    private var teacherName: String {
        profileStore.teacherProfile?.displayName ?? "科学老师"
    }

    private var primaryClassroom: Classroom? {
        classroomStore.primaryClassroom(for: teacherName)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        PlantQuestPageIntro(
                            title: "任务库",
                            subtitle: "选择任务并发布到\(primaryClassroom?.name ?? "当前班级")。",
                            symbol: "square.and.pencil",
                            accent: PQColor.terracotta,
                            kicker: "发布给学生"
                        )

                        ForEach(SampleContent.allQuests) { quest in
                            let existingAssignment = primaryClassroom.flatMap { classroom in
                                classroomStore.activeAssignment(
                                    questID: quest.id,
                                    classroomID: classroom.id
                                )
                            }
                            TeacherQuestCard(
                                quest: quest,
                                isPublished: existingAssignment != nil
                            ) {
                                publishedAssignment = classroomStore.publish(
                                    questID: quest.id,
                                    teacherName: teacherName,
                                    classroomID: primaryClassroom?.id
                                )
                                HapticFeedback.investigationCompleted()
                            }
                        }
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(PQSpacing.md)
                    .padding(.bottom, PQSpacing.xl)
                }
            }
            .sheet(item: $publishedAssignment) { assignment in
                PublishedAssignmentSheet(assignment: assignment)
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.visible)
            }
            .onAppear {
                _ = classroomStore.ensurePrimaryClassroom(for: teacherName)
            }
        }
    }
}

private struct TeacherSubmissionsView: View {
    @EnvironmentObject private var classroomStore: ClassroomStore
    @State private var selectedSubmission: ClassroomSubmission?

    private var sortedSubmissions: [ClassroomSubmission] {
        classroomStore.submissions.sorted { $0.submittedAt > $1.submittedAt }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        PlantQuestPageIntro(
                            title: "学生作品",
                            subtitle: "每次提交都会保留，新的版本不会覆盖旧记录。",
                            symbol: "tray.full.fill",
                            accent: PQColor.iris,
                            kicker: "观察与反馈"
                        )

                        if sortedSubmissions.isEmpty {
                            TeacherEmptyCard(
                                symbol: "tray",
                                title: "暂时没有提交",
                                detail: "学生完成调查并主动提交后，作品会出现在这里。"
                            )
                        } else {
                            ForEach(sortedSubmissions) { submission in
                                Button {
                                    selectedSubmission = submission
                                } label: {
                                    SubmissionCard(submission: submission)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(PQSpacing.md)
                    .padding(.bottom, PQSpacing.xl)
                }
            }
            .sheet(item: $selectedSubmission) { submission in
                TeacherReviewSheet(submission: submission)
            }
        }
    }
}

private struct TeacherProfileView: View {
    @EnvironmentObject private var profileStore: InvestigatorProfileStore
    @EnvironmentObject private var classroomStore: ClassroomStore
    @State private var showsDeleteConfirmation = false
    @State private var showsSettings = false

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        if let teacher = profileStore.teacherProfile {
                            HStack(spacing: 16) {
                                Image(systemName: "person.fill")
                                    .font(.title.bold())
                                    .foregroundStyle(.white)
                                    .frame(width: 64, height: 64)
                                    .background(PQColor.sky, in: RoundedRectangle(cornerRadius: 20))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(teacher.displayName)
                                        .font(.title2.bold())
                                        .foregroundStyle(PQColor.ink)
                                    Text(teacher.schoolDisplayName)
                                        .foregroundStyle(PQColor.mutedInk)
                                    Text(teacher.subject)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(PQColor.moss)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .paperCard()
                        }

                        VStack(spacing: 0) {
                            TeacherProfileAction(
                                symbol: "arrow.triangle.2.circlepath",
                                title: "切换身份",
                                detail: profileStore.hasStudentProfile ? "切换到学生端" : "返回身份选择"
                            ) {
                                if !profileStore.switchRole(to: .student) {
                                    profileStore.signOut()
                                }
                            }
                            Divider().padding(.leading, 54)
                            TeacherProfileAction(
                                symbol: "gearshape.fill",
                                title: "应用设置",
                                detail: "声音、触觉与演示模式"
                            ) { showsSettings = true }
                        }
                        .paperCard(padding: 0)

                        VStack(alignment: .leading, spacing: 14) {
                            Label("本机教师数据", systemImage: "externaldrive.fill")
                                .font(.headline)
                                .foregroundStyle(PQColor.ink)

                            Text("删除后会清除这台设备上的教师资料、课堂任务、学生提交和评价；学生身份不会受到影响。")
                                .font(.footnote)
                                .foregroundStyle(PQColor.mutedInk)
                                .fixedSize(horizontal: false, vertical: true)

                            Divider()

                            Button(role: .destructive) {
                                showsDeleteConfirmation = true
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "trash")
                                    Text("删除教师资料与课堂记录")
                                        .fontWeight(.semibold)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 8)
                                    Image(systemName: "chevron.right")
                                        .font(.caption.bold())
                                }
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .padding(.horizontal, 14)
                                .background(
                                    Color.red.opacity(0.09),
                                    in: RoundedRectangle(cornerRadius: 16)
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: 16)
                                        .stroke(Color.red.opacity(0.22), lineWidth: 1)
                                }
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.red)
                        }
                        .paperCard()
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(PQSpacing.md)
                    .padding(.bottom, PQSpacing.xl)
                }
            }
            .confirmationDialog(
                "删除教师资料？",
                isPresented: $showsDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("删除教师资料和课堂记录", role: .destructive) {
                    classroomStore.deleteAllClassroomData()
                    profileStore.deleteTeacherProfile()
                }
                Button("取消", role: .cancel) { }
            } message: {
                Text("此操作无法撤销，学生身份不会受到影响。")
            }
            .sheet(isPresented: $showsSettings) {
                TeacherSettingsView()
            }
        }
    }
}

private struct TeacherSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("soundEnabled") private var soundEnabled = true
    @AppStorage("ambientNatureEnabled") private var ambientNatureEnabled = false
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true
    @AppStorage("demoModeEnabled") private var demoModeEnabled = true

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        PlantQuestPageIntro(
                            title: "应用设置",
                            subtitle: "这些选项会同时作用于学生端和教师端。",
                            symbol: "gearshape.fill",
                            accent: PQColor.moss
                        )
                        VStack(spacing: 0) {
                            TeacherSettingToggle(
                                title: "操作音效",
                                symbol: "speaker.wave.2.fill",
                                isOn: $soundEnabled
                            )
                            Divider().padding(.leading, 54)
                            TeacherSettingToggle(
                                title: "自然环境声",
                                symbol: "bird.fill",
                                isOn: $ambientNatureEnabled
                            )
                            .disabled(!soundEnabled)
                            .opacity(soundEnabled ? 1 : 0.45)
                            Divider().padding(.leading, 54)
                            TeacherSettingToggle(
                                title: "触觉反馈",
                                symbol: "hand.tap.fill",
                                isOn: $hapticsEnabled
                            )
                        }
                        .paperCard(padding: 0)

                        VStack(alignment: .leading, spacing: 12) {
                            Toggle(isOn: $demoModeEnabled) {
                                Label("演示模式", systemImage: "play.rectangle.fill")
                                    .font(.headline)
                                    .foregroundStyle(PQColor.ink)
                            }
                            Text("开启后可载入演示课堂，并在核心案件的预置现场使用示例照片。关闭后，这些演示内容不会出现。")
                                .font(.caption)
                                .foregroundStyle(PQColor.mutedInk)
                        }
                        .paperCard()
                    }
                    .padding(PQSpacing.md)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

private struct TeacherSettingToggle: View {
    let title: String
    let symbol: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(PQColor.ink)
        }
        .tint(PQColor.forest)
        .padding(16)
    }
}

private struct TeacherClassroomAccessCard: View {
    let classroom: Classroom
    @State private var showsShare = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("当前班级")
                        .font(.caption.bold())
                        .foregroundStyle(PQColor.sky)
                    Text(classroom.name)
                        .font(.title3.bold())
                        .foregroundStyle(PQColor.ink)
                    Text("学生只需加入一次，之后发布的任务会自动出现。")
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                }
                Spacer()
                Image(systemName: "person.3.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(PQColor.sky, in: RoundedRectangle(cornerRadius: 15))
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("班级码")
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                    Text(classroom.code.map(String.init).joined(separator: " "))
                        .font(.system(.title2, design: .monospaced, weight: .bold))
                        .foregroundStyle(PQColor.forest)
                        .accessibilityLabel("班级码 \(classroom.code)")
                }
                Spacer()
                Button {
                    showsShare = true
                } label: {
                    Label("分享班级码", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.borderedProminent)
                .tint(PQColor.forest)
            }
        }
        .paperCard()
        .sheet(isPresented: $showsShare) {
            ShareSheet(
                items: ["加入探植记的\(classroom.name)\n班级码：\(classroom.code)"]
            )
        }
    }
}

private struct TeacherAssignmentCard: View {
    @EnvironmentObject private var classroomStore: ClassroomStore
    let assignment: ClassroomAssignment

    private var quest: Quest? { SampleContent.quest(id: assignment.questID) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(quest?.caseNumber ?? "调查任务")
                        .font(.caption.bold())
                        .foregroundStyle(PQColor.terracotta)
                    Text(quest?.title ?? "校园调查")
                        .font(.title3.bold())
                        .foregroundStyle(PQColor.ink)
                    Text(quest?.hook ?? "")
                        .font(.subheadline)
                        .foregroundStyle(PQColor.mutedInk)
                }
                Spacer()
                Text(assignment.status == .active ? "进行中" : "已结束")
                    .font(.caption.bold())
                    .foregroundStyle(assignment.status == .active ? PQColor.forest : PQColor.mutedInk)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(PQColor.sproutSurface, in: Capsule())
            }

            HStack(spacing: 16) {
                Label("\(classroomStore.participantCount(for: assignment.id)) 人", systemImage: "person.2.fill")
                Label("\(classroomStore.submissions(for: assignment.id).count) 份", systemImage: "tray.full.fill")
                Spacer()
                Button(assignment.status == .active ? "结束任务" : "重新开放") {
                    classroomStore.setStatus(
                        assignment.status == .active ? .closed : .active,
                        for: assignment.id
                    )
                }
                .buttonStyle(.bordered)
                .tint(PQColor.forest)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(PQColor.moss)
        }
        .paperCard()
    }
}

private struct TeacherQuestCard: View {
    let quest: Quest
    let isPublished: Bool
    let publish: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: quest.symbol)
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(PQColor.terracotta, in: RoundedRectangle(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 3) {
                    Text(quest.caseNumber)
                        .font(.caption.bold())
                        .foregroundStyle(PQColor.terracotta)
                    Text(quest.title)
                        .font(.headline)
                        .foregroundStyle(PQColor.ink)
                    Text(quest.hook)
                        .font(.subheadline)
                        .foregroundStyle(PQColor.mutedInk)
                }
                Spacer(minLength: 0)
            }
            HStack {
                Label("约 \(quest.duration) 分钟", systemImage: "clock")
                Label(quest.location, systemImage: "mappin.and.ellipse")
                Spacer()
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(PQColor.moss)
            Button(action: publish) {
                Label(
                    isPublished ? "已发布到当前班级" : "发布任务",
                    systemImage: isPublished ? "checkmark.circle.fill" : "paperplane.fill"
                )
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .disabled(isPublished)
            .opacity(isPublished ? 0.62 : 1)
        }
        .paperCard()
    }
}

private struct PublishedAssignmentSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var classroomStore: ClassroomStore
    let assignment: ClassroomAssignment

    private var classroomName: String {
        assignment.classroomID
            .flatMap(classroomStore.classroom)
            .map(\.name) ?? "当前班级"
    }

    var body: some View {
        ZStack {
            PaperBackground()
            VStack(spacing: 18) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(PQColor.forest)
                Text("任务已发布")
                    .font(.title2.bold())
                    .foregroundStyle(PQColor.ink)
                Text("已发布到\(classroomName)")
                    .foregroundStyle(PQColor.mutedInk)
                Text("已加入班级的学生会在首页看到这个任务。")
                    .font(.subheadline)
                    .foregroundStyle(PQColor.mutedInk)
                    .multilineTextAlignment(.center)
                Button("完成") { dismiss() }
                    .buttonStyle(PrimaryActionButtonStyle())
            }
            .padding(28)
        }
    }
}

private struct SubmissionCard: View {
    let submission: ClassroomSubmission

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: submission.review == nil ? "doc.text.magnifyingglass" : "checkmark.seal.fill")
                .font(.title2)
                .foregroundStyle(submission.review == nil ? PQColor.terracotta : PQColor.forest)
                .frame(width: 48, height: 48)
                .background(PQColor.fieldPaper, in: RoundedRectangle(cornerRadius: 15))
            VStack(alignment: .leading, spacing: 4) {
                Text(submission.studentAlias)
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text("\(SampleContent.quest(id: submission.questID)?.title ?? "调查任务") · 第 \(submission.version) 版")
                    .font(.subheadline)
                    .foregroundStyle(PQColor.mutedInk)
                Text(submission.review == nil ? "待评价" : "已评价")
                    .font(.caption.bold())
                    .foregroundStyle(submission.review == nil ? PQColor.terracotta : PQColor.forest)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundStyle(PQColor.mutedInk)
        }
        .paperCard()
    }
}

private struct TeacherReviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var classroomStore: ClassroomStore
    let submission: ClassroomSubmission
    @State private var observation: ClassroomRubricLevel
    @State private var evidence: ClassroomRubricLevel
    @State private var reasoning: ClassroomRubricLevel
    @State private var comment: String

    init(submission: ClassroomSubmission) {
        self.submission = submission
        _observation = State(initialValue: submission.review?.observation ?? .strong)
        _evidence = State(initialValue: submission.review?.evidence ?? .strong)
        _reasoning = State(initialValue: submission.review?.reasoning ?? .strong)
        _comment = State(initialValue: submission.review?.comment ?? "")
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        Text(submission.studentAlias)
                            .font(.largeTitle.bold())
                            .foregroundStyle(PQColor.ink)
                        Text("\(SampleContent.quest(id: submission.questID)?.title ?? "调查任务") · 第 \(submission.version) 版")
                            .foregroundStyle(PQColor.mutedInk)

                        RubricPicker(title: "观察记录", selection: $observation)
                        RubricPicker(title: "证据使用", selection: $evidence)
                        RubricPicker(title: "推理表达", selection: $reasoning)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("给学生的话")
                                .font(.headline)
                                .foregroundStyle(PQColor.ink)
                            TextField("指出做得好的地方和下一步建议", text: $comment, axis: .vertical)
                                .lineLimit(3...6)
                                .padding(14)
                                .background(PQColor.fieldPaper, in: RoundedRectangle(cornerRadius: 16))
                        }

                        Button("保存评价") {
                            classroomStore.review(
                                submissionID: submission.id,
                                observation: observation,
                                evidence: evidence,
                                reasoning: reasoning,
                                comment: comment
                            )
                            dismiss()
                        }
                        .buttonStyle(PrimaryActionButtonStyle())
                    }
                    .padding(PQSpacing.md)
                }
            }
            .navigationTitle("评价作品")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }
}

private struct RubricPicker: View {
    let title: String
    @Binding var selection: ClassroomRubricLevel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
                .foregroundStyle(PQColor.ink)
            Picker(title, selection: $selection) {
                ForEach(ClassroomRubricLevel.allCases) { level in
                    Text(level.title).tag(level)
                }
            }
            .pickerStyle(.segmented)
        }
        .paperCard()
    }
}

private struct TeacherMetric: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.title2.bold())
                .foregroundStyle(PQColor.ink)
            Text(label)
                .font(.caption)
                .foregroundStyle(PQColor.mutedInk)
        }
        .frame(maxWidth: .infinity)
        .paperCard(padding: 12)
    }
}

private struct TeacherEmptyCard: View {
    let symbol: String
    let title: String
    let detail: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 30))
                .foregroundStyle(PQColor.terracotta)
            Text(title)
                .font(.headline)
                .foregroundStyle(PQColor.ink)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(PQColor.mutedInk)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .tint(PQColor.forest)
            }
        }
        .frame(maxWidth: .infinity)
        .paperCard()
    }
}

private struct TeacherProfileAction: View {
    let symbol: String
    let title: String
    let detail: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .foregroundStyle(PQColor.forest)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(PQColor.ink)
                    Text(detail).font(.caption).foregroundStyle(PQColor.mutedInk)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(PQColor.mutedInk)
            }
            .padding(16)
        }
        .buttonStyle(.plain)
    }
}

private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) { }
}
