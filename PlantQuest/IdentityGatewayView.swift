import SwiftUI

struct IdentityGatewayView: View {
    @EnvironmentObject private var profileStore: InvestigatorProfileStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedRole: AppUserRole?

    var body: some View {
        ZStack(alignment: .topLeading) {
            switch selectedRole {
            case .student:
                SignInView()
            case .teacher:
                TeacherSignInView()
            case nil:
                roleSelection
            }

            if selectedRole != nil {
                Button {
                    withAnimation(reduceMotion ? nil : PQMotion.selection) {
                        selectedRole = nil
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.headline.bold())
                        .foregroundStyle(PQColor.forest)
                        .frame(width: 44, height: 44)
                        .background(PQColor.parchment.opacity(0.90), in: Circle())
                }
                .buttonStyle(.plain)
                .padding(.leading, 18)
                .padding(.top, 8)
                .accessibilityLabel("重新选择身份")
            }
        }
    }

    private var roleSelection: some View {
        ZStack {
            IdentityRoleBackground()

            VStack(spacing: 24) {
                VStack(spacing: 10) {
                    PlantQuestLogoSymbol(size: 92, showsHalo: true)
                    Text("你将怎样使用探植记？")
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .foregroundStyle(PQColor.ink)
                    Text("身份只决定工作区，不会公开显示，也可以稍后切换。")
                        .font(.subheadline)
                        .foregroundStyle(PQColor.mutedInk)
                        .multilineTextAlignment(.center)
                }

                VStack(spacing: 14) {
                    roleCard(
                        role: .student,
                        symbol: "backpack.fill",
                        title: "我是学生",
                        detail: "接受任务、收集证据、完成推理"
                    )
                    roleCard(
                        role: .teacher,
                        symbol: "person.2.badge.gearshape.fill",
                        title: "我是教师",
                        detail: "发布任务、组织课堂、评价报告"
                    )
                }
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, 22)
        }
    }

    private func roleCard(
        role: AppUserRole,
        symbol: String,
        title: String,
        detail: String
    ) -> some View {
        Button {
            if profileStore.switchRole(to: role) {
                return
            }
            withAnimation(reduceMotion ? nil : PQMotion.page) {
                selectedRole = role
            }
            HapticFeedback.selection()
        } label: {
            HStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
                    .background(
                        role == .student ? PQColor.forestSolid : PQColor.terracotta,
                        in: RoundedRectangle(cornerRadius: 18)
                    )

                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(.title3.bold())
                        .foregroundStyle(PQColor.ink)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                }
                Spacer(minLength: 8)
                Image(systemName: "arrow.right.circle.fill")
                    .font(.title2)
                    .foregroundStyle(PQColor.forest)
            }
            .padding(18)
            .background(PQColor.parchment.opacity(0.94), in: RoundedRectangle(cornerRadius: 26))
            .overlay {
                RoundedRectangle(cornerRadius: 26)
                    .stroke(PQColor.forest.opacity(0.10), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }
}

private struct TeacherSignInView: View {
    @EnvironmentObject private var profileStore: InvestigatorProfileStore
    @State private var displayName = ""
    @State private var school = ""
    @State private var subject = "科学与自然教育"
    @State private var validationMessage: String?

    var body: some View {
        ZStack {
            IdentityRoleBackground()

            VStack(spacing: 16) {
                VStack(spacing: 7) {
                    Image(systemName: "person.2.badge.gearshape.fill")
                        .font(.system(size: 42, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 82, height: 82)
                        .background(PQColor.terracotta, in: RoundedRectangle(cornerRadius: 25))
                    Text(profileStore.teacherProfile == nil ? "创建教师资料" : "欢迎回来")
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .foregroundStyle(PQColor.ink)
                }

                if let teacher = profileStore.teacherProfile {
                    existingTeacherCard(teacher)
                } else {
                    teacherForm
                }
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, 22)
            .padding(.top, 30)
        }
    }

    private func existingTeacherCard(_ teacher: TeacherProfile) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text(teacher.displayName)
                    .font(.title2.bold())
                    .foregroundStyle(PQColor.ink)
                Text("\(teacher.schoolDisplayName) · \(teacher.subject)")
                    .font(.subheadline)
                    .foregroundStyle(PQColor.mutedInk)
            }
            Button("进入教师工作区") {
                profileStore.resumeTeacherProfile()
            }
            .buttonStyle(PrimaryActionButtonStyle())
        }
        .paperCard()
    }

    private var teacherForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            TeacherIdentityField(title: "称呼", prompt: "例如：陈老师", text: $displayName)
            TeacherIdentityField(title: "学校（选填）", prompt: "例如：春芽实验学校", text: $school)
            TeacherIdentityField(title: "任教学科", prompt: "例如：科学", text: $subject)

            if let validationMessage {
                Text(validationMessage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PQColor.terracotta)
            }

            Button("创建资料并进入") {
                guard profileStore.createTeacherProfile(
                    displayName: displayName,
                    school: school,
                    subject: subject
                ) else {
                    validationMessage = "请填写教师称呼。"
                    HapticFeedback.warning()
                    return
                }
                validationMessage = nil
                HapticFeedback.investigationCompleted()
            }
            .buttonStyle(PrimaryActionButtonStyle())
        }
        .padding(18)
        .background(PQColor.parchment.opacity(0.94), in: RoundedRectangle(cornerRadius: 28))
    }
}

private struct TeacherIdentityField: View {
    let title: String
    let prompt: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(PQColor.moss)
            TextField(prompt, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(PQColor.fieldPaper.opacity(0.72), in: RoundedRectangle(cornerRadius: 15))
        }
    }
}

private struct IdentityRoleBackground: View {
    var body: some View {
        LinearGradient(
            colors: [PQColor.parchment, PQColor.skySurface, PQColor.sproutSurface],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay {
            Image("PaperTexture")
                .resizable(resizingMode: .tile)
                .opacity(0.12)
        }
        .ignoresSafeArea()
    }
}

struct TeacherAppShellView: View {
    @EnvironmentObject private var profileStore: InvestigatorProfileStore

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                VStack(spacing: 18) {
                    Image(systemName: "person.2.badge.gearshape.fill")
                        .font(.system(size: 54))
                        .foregroundStyle(PQColor.terracotta)
                    Text("教师工作区")
                        .font(.system(.largeTitle, design: .serif, weight: .bold))
                        .foregroundStyle(PQColor.ink)
                    Text("课堂、任务和作品模块正在接入。")
                        .foregroundStyle(PQColor.mutedInk)
                    Button("切换身份") {
                        profileStore.signOut()
                    }
                    .buttonStyle(PrimaryActionButtonStyle())
                    .frame(maxWidth: 320)
                }
                .padding(24)
            }
        }
    }
}
