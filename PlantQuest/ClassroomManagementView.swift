import SwiftUI

struct ClassroomManagementView: View {
    @EnvironmentObject private var classroomStore: ClassroomStore
    @EnvironmentObject private var profileStore: InvestigatorProfileStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("demoModeEnabled") private var demoModeEnabled = true

    @State private var code = ""
    @State private var message: String?
    @State private var showsJoinForm = false
    @State private var classroomToLeave: Classroom?
    @FocusState private var isCodeFieldFocused: Bool

    private var student: InvestigatorProfile {
        profileStore.profile ?? .guest
    }

    private var joinedClassrooms: [Classroom] {
        classroomStore.classrooms(for: student.id)
    }

    var body: some View {
        ZStack {
            PaperBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: PQSpacing.lg) {
                    PlantQuestPageIntro(
                        title: "我的班级",
                        subtitle: "加入一次后，老师发布的任务会自动出现在探案页。",
                        symbol: "person.3.fill",
                        accent: PQColor.sky,
                        kicker: "课堂连接"
                    )

                    if joinedClassrooms.isEmpty {
                        classroomEmptyState
                        joinForm
                    } else {
                        joinedClassroomList

                        if showsJoinForm {
                            joinForm
                                .transition(
                                    reduceMotion
                                        ? .opacity
                                        : .opacity.combined(with: .move(edge: .top))
                                )
                        } else {
                            Button {
                                withAnimation(
                                    PQMotion.respectingReduceMotion(
                                        reduceMotion,
                                        preferred: PQMotion.selection
                                    )
                                ) {
                                    showsJoinForm = true
                                }
                                focusCodeField()
                            } label: {
                                Label("加入其他班级", systemImage: "person.badge.plus")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 48)
                            }
                            .buttonStyle(.bordered)
                            .tint(PQColor.forest)
                        }
                    }
                }
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
                .padding(PQSpacing.md)
                .padding(.bottom, PQSpacing.xl)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("班级")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    isCodeFieldFocused = false
                }
            }
        }
        .alert(item: $classroomToLeave) { classroom in
            Alert(
                title: Text("退出\(classroom.name)？"),
                message: Text("课堂任务会从探案页隐藏，但已经提交的作品不会删除。重新输入班级码可以再次加入。"),
                primaryButton: .destructive(Text("退出班级")) {
                    classroomStore.leaveClassroom(
                        classroomID: classroom.id,
                        studentProfileID: student.id
                    )
                },
                secondaryButton: .cancel(Text("取消"))
            )
        }
    }

    private var classroomEmptyState: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "person.3.sequence.fill")
                .font(.title2)
                .foregroundStyle(PQColor.sky)
                .frame(width: 48, height: 48)
                .background(PQColor.skySurface, in: RoundedRectangle(cornerRadius: 15))

            VStack(alignment: .leading, spacing: 4) {
                Text("还没有加入班级")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text("班级码由老师提供，加入后无需重复输入。")
                    .font(.subheadline)
                    .foregroundStyle(PQColor.mutedInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .paperCard()
    }

    private var joinedClassroomList: some View {
        VStack(alignment: .leading, spacing: 12) {
            PlantQuestSectionHeading(
                title: "已加入",
                trailingText: "\(joinedClassrooms.count) 个"
            )

            ForEach(joinedClassrooms) { classroom in
                HStack(spacing: 13) {
                    Image(systemName: "person.3.fill")
                        .foregroundStyle(.white)
                        .frame(width: 46, height: 46)
                        .background(PQColor.sky, in: RoundedRectangle(cornerRadius: 14))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(classroom.name)
                            .font(.headline)
                            .foregroundStyle(PQColor.ink)
                        Text("\(classroom.teacherName) · 班级码 \(classroom.code)")
                            .font(.caption)
                            .foregroundStyle(PQColor.mutedInk)
                    }

                    Spacer(minLength: 6)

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
                .paperCard(padding: 13)
            }
        }
    }

    private var joinForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("加入班级")
                    .font(.title3.bold())
                    .foregroundStyle(PQColor.ink)
                Text("输入老师提供的六位数字")
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
            }

            TextField("六位班级码", text: codeBinding)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($isCodeFieldFocused)
                .multilineTextAlignment(.center)
                .font(.system(size: 30, weight: .bold, design: .monospaced))
                .tracking(7)
                .padding(.horizontal, 16)
                .frame(minHeight: 64)
                .background(PQColor.fieldPaper, in: RoundedRectangle(cornerRadius: 17))
                .overlay {
                    RoundedRectangle(cornerRadius: 17)
                        .stroke(
                            isCodeFieldFocused ? PQColor.sky : PQColor.forest.opacity(0.10),
                            lineWidth: isCodeFieldFocused ? 2 : 1
                        )
                }
                .accessibilityLabel("班级码")
                .accessibilityIdentifier("classroom.join.code")

            if let message {
                Label(
                    message,
                    systemImage: message.hasPrefix("已加入")
                        ? "checkmark.circle.fill"
                        : "exclamationmark.circle.fill"
                )
                .font(.subheadline)
                .foregroundStyle(
                    message.hasPrefix("已加入") ? PQColor.forest : PQColor.terracotta
                )
            }

            Button {
                join(code: code)
            } label: {
                Label("加入班级", systemImage: "arrow.right.circle.fill")
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .disabled(code.count != 6)
            .opacity(code.count == 6 ? 1 : 0.48)
            .accessibilityIdentifier("classroom.join.confirm")

            if demoModeEnabled {
                Button {
                    join(code: "381726")
                } label: {
                    Label("加入演示班级", systemImage: "play.rectangle.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(PQColor.forest)
            }
        }
        .paperCard()
        .onAppear {
            focusCodeField()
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

    private func focusCodeField() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            isCodeFieldFocused = true
        }
    }

    private func join(code: String) {
        if demoModeEnabled, code == "381726", classroomStore.classroom(code: code) == nil {
            classroomStore.seedDemoClassroom(
                teacherName: "林老师",
                currentStudent: student
            )
        }

        switch classroomStore.joinClassroom(code: code, student: student) {
        case let .joined(classroom), let .alreadyJoined(classroom):
            self.code = ""
            message = "已加入\(classroom.name)"
            showsJoinForm = false
            isCodeFieldFocused = false
            HapticFeedback.investigationCompleted()
        case .invalidCode:
            message = "没有找到这个班级，请检查数字。"
            isCodeFieldFocused = true
            HapticFeedback.warning()
        }
    }
}
