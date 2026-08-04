import PhotosUI
import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var profileStore: InvestigatorProfileStore
    @EnvironmentObject private var classroomStore: ClassroomStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let onExplore: () -> Void

    @State private var isSettingsPresented = false
    @State private var isEditorPresented = false
    @State private var selectedAchievement: Achievement?
    @State private var isSignOutConfirmationPresented = false
    @State private var hasAppeared = false

    private var profile: InvestigatorProfile {
        profileStore.profile ?? .guest
    }

    private var unlockedAchievements: [Achievement] {
        AchievementCatalog.all.filter(appState.isUnlocked)
    }

    private var activeQuest: Quest? {
        SampleContent.allQuests.first {
            appState.activeSession(for: $0.id) != nil
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                ProfileBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        profileHero
                        nextActionCard
                        classroomSection
                        statisticsSection
                        achievementSection
                        identityStatusCard
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 42)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("我的")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isSettingsPresented = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.body.weight(.semibold))
                            .frame(width: 36, height: 36)
                    }
                    .accessibilityLabel("打开设置")
                    .accessibilityHint("调整声音、触觉、调查体验和隐私选项")
                }
            }
            .sheet(isPresented: $isSettingsPresented) {
                SettingsView()
            }
            .sheet(isPresented: $isEditorPresented) {
                ProfileEditorView()
            }
            .sheet(item: $selectedAchievement) { achievement in
                AchievementDetailView(
                    achievement: achievement,
                    isUnlocked: appState.isUnlocked(achievement),
                    progress: appState.progress(for: achievement)
                )
            }
            .alert("退出当前账号？", isPresented: $isSignOutConfirmationPresented) {
                Button("退出", role: .destructive) {
                    profileStore.signOut()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("调查进度不会被删除。下次可以继续使用「\(profile.nickname)」登录。")
            }
            .onAppear {
                guard !hasAppeared else { return }
                withAnimation(
                    reduceMotion
                        ? .easeOut(duration: 0.14)
                        : PQMotion.entrance
                ) {
                    hasAppeared = true
                }
            }
        }
    }

    private var profileHero: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 16) {
                InvestigatorAvatarView(
                    profile: profile,
                    size: 84,
                    showsLevel: appState.investigatorProgress.level
                )

                VStack(alignment: .leading, spacing: 5) {
                    Text(profile.isGuest ? "访客" : profile.schoolDisplayName)
                        .font(.caption.bold())
                        .foregroundStyle(.white.opacity(0.76))
                    Text(profile.nickname)
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                    Text(appState.investigatorProgress.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PQColor.sunlight)
                }

                Spacer(minLength: 0)

                Button {
                    isEditorPresented = true
                } label: {
                    Image(systemName: "pencil")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.13), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("编辑调查员资料")
            }

            VStack(spacing: 8) {
                HStack {
                    Text("LV.\(appState.investigatorProgress.level)")
                    Spacer()
                    Text("\(appState.investigatorProgress.currentLevelExperience) / \(appState.investigatorProgress.nextLevelExperience) XP")
                }
                .font(.caption.bold().monospacedDigit())
                .foregroundStyle(.white.opacity(0.82))

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(.white.opacity(0.15))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [PQColor.sunlight, PQColor.sprout],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(
                                width: proxy.size.width
                                    * CGFloat(
                                        appState.investigatorProgress.fractionToNextLevel
                                    )
                            )
                    }
                }
                .frame(height: 9)

                Text("再获得 \(appState.investigatorProgress.remainingExperience) XP，即可继续成长")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.72))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(20)
        .background {
            ZStack {
                LinearGradient(
                    colors: [PQColor.forestSolid, Color(red: 0.13, green: 0.39, blue: 0.32)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                Image(systemName: "leaf.fill")
                    .font(.system(size: 190, weight: .light))
                    .foregroundStyle(.white.opacity(0.045))
                    .rotationEffect(.degrees(-22))
                    .offset(x: 136, y: 58)
            }
            .clipShape(RoundedRectangle(cornerRadius: 30))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 30)
                .stroke(.white.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: PQColor.forest.opacity(0.20), radius: 22, y: 12)
        .offset(y: hasAppeared || reduceMotion ? 0 : 18)
        .opacity(hasAppeared ? 1 : 0)
    }

    private var nextActionCard: some View {
        Button {
            HapticFeedback.selection()
            onExplore()
        } label: {
            HStack(spacing: 15) {
                ZStack {
                    Circle()
                        .fill(PQColor.commissionOrange.opacity(0.13))
                    Image(systemName: activeQuest == nil ? "safari.fill" : "arrow.trianglehead.2.clockwise.rotate.90")
                        .font(.title2.bold())
                        .foregroundStyle(PQColor.commissionOrange)
                }
                .frame(width: 54, height: 54)

                VStack(alignment: .leading, spacing: 4) {
                    Text(activeQuest == nil ? "下一步：接受一份委托" : "继续：\(activeQuest?.title ?? "")")
                        .font(.headline)
                        .foregroundStyle(PQColor.ink)
                    Text(
                        activeQuest == nil
                            ? "从真实问题出发，去校园里寻找第一条线索。"
                            : "已保存现场进度，回到探案页继续调查。"
                    )
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.right.circle.fill")
                    .font(.title2)
                    .foregroundStyle(PQColor.forest)
            }
            .padding(16)
            .background(PQColor.parchment.opacity(0.92), in: RoundedRectangle(cornerRadius: 23))
            .overlay {
                RoundedRectangle(cornerRadius: 23)
                    .stroke(PQColor.commissionOrange.opacity(0.16), lineWidth: 1)
            }
        }
        .buttonStyle(ResponsiveCardButtonStyle())
        .accessibilityHint("切换到探案页面")
        .offset(y: hasAppeared || reduceMotion ? 0 : 16)
        .opacity(hasAppeared ? 1 : 0)
        .animation(
            reduceMotion ? nil : PQMotion.entrance.delay(0.06),
            value: hasAppeared
        )
    }

    private var joinedClassrooms: [Classroom] {
        classroomStore.classrooms(for: profile.id)
    }

    private var classroomSection: some View {
        NavigationLink {
            ClassroomManagementView()
        } label: {
            HStack(spacing: 15) {
                Image(systemName: "person.3.fill")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(PQColor.sky, in: RoundedRectangle(cornerRadius: 16))

                VStack(alignment: .leading, spacing: 4) {
                    Text("我的班级")
                        .font(.headline)
                        .foregroundStyle(PQColor.ink)
                    Text(
                        joinedClassrooms.isEmpty
                            ? "在这里输入老师提供的班级码"
                            : joinedClassrooms.map(\.name).joined(separator: " · ")
                    )
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 8)

                if !joinedClassrooms.isEmpty {
                    Text("\(joinedClassrooms.count)")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(PQColor.forest)
                        .frame(minWidth: 28, minHeight: 28)
                        .background(PQColor.sprout.opacity(0.18), in: Circle())
                }
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(PQColor.mutedInk)
            }
            .padding(16)
            .background(PQColor.parchment.opacity(0.92), in: RoundedRectangle(cornerRadius: 23))
            .overlay {
                RoundedRectangle(cornerRadius: 23)
                    .stroke(PQColor.sky.opacity(0.18), lineWidth: 1)
            }
        }
        .buttonStyle(ResponsiveCardButtonStyle())
        .accessibilityIdentifier("profile.classroom.manage")
    }

    private var statisticsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            ProfileSectionTitle(
                title: "调查足迹",
                subtitle: "每一个数字都来自真实观察"
            )

            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 10) {
                    statisticsCards
                }
            } else {
                HStack(spacing: 10) {
                    statisticsCards
                }
            }
        }
    }

    @ViewBuilder
    private var statisticsCards: some View {
        ProfileStatCard(
            value: appState.completedQuestCount,
            label: "完成案件",
            symbol: "checkmark.seal.fill",
            accent: PQColor.terracotta
        )
        ProfileStatCard(
            value: appState.discoveredPlantCount,
            label: "发现植物",
            symbol: "leaf.fill",
            accent: PQColor.moss
        )
        ProfileStatCard(
            value: appState.collectedEvidenceCount,
            label: "收集证据",
            symbol: "camera.macro",
            accent: PQColor.sky
        )
    }

    private var achievementSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                ProfileSectionTitle(
                    title: "成就陈列",
                    subtitle: "用观察解锁，而不是签到"
                )
                Spacer()
                Text("\(unlockedAchievements.count) / \(AchievementCatalog.all.count)")
                    .font(.caption.bold().monospacedDigit())
                    .foregroundStyle(PQColor.forest)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(PQColor.sprout.opacity(0.15), in: Capsule())
            }

            HStack(spacing: 8) {
                ForEach(AchievementCatalog.all.prefix(3)) { achievement in
                    Button {
                        selectedAchievement = achievement
                    } label: {
                        VStack(spacing: 8) {
                            AchievementMedallion(
                                achievement: achievement,
                                isUnlocked: appState.isUnlocked(achievement),
                                size: 68
                            )
                            Text(achievement.title)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(PQColor.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.76)
                        }
                        .frame(maxWidth: .infinity, minHeight: 108)
                        .background(
                            achievement.accent.opacity(
                                appState.isUnlocked(achievement) ? 0.09 : 0.035
                            ),
                            in: RoundedRectangle(cornerRadius: 18)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("查看成就详情")
                }
            }
        }
    }

    private var identityStatusCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "iphone.gen3")
                    .font(.title3)
                    .foregroundStyle(PQColor.forest)
                    .frame(width: 44, height: 44)
                    .background(PQColor.sprout.opacity(0.13), in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text("调查员资料")
                        .font(.headline)
                        .foregroundStyle(PQColor.ink)
                    Text("资料与调查进度默认只保存在这台设备上")
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                }
                Spacer(minLength: 0)
            }

            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Button("编辑资料") {
                        isEditorPresented = true
                    }
                    .buttonStyle(ProfileSecondaryButtonStyle())

                    if profileStore.hasTeacherProfile {
                        Button("切换到教师端") {
                            _ = profileStore.switchRole(to: .teacher)
                        }
                        .buttonStyle(ProfileSecondaryButtonStyle())
                    } else {
                        Button("退出登录") {
                            isSignOutConfirmationPresented = true
                        }
                        .buttonStyle(ProfileSecondaryButtonStyle())
                    }
                }

                if profileStore.hasTeacherProfile {
                    Button("退出当前身份") {
                        isSignOutConfirmationPresented = true
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PQColor.mutedInk)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
        }
        .paperCard()
    }
}

private struct ProfileBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    PQColor.parchment,
                    PQColor.skySurface.opacity(0.86),
                    PQColor.sproutSurface
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if !reduceTransparency {
                Image("PaperTexture")
                    .resizable(resizingMode: .tile)
                    .opacity(0.12)
            }
        }
        .ignoresSafeArea()
    }
}

private struct ProfileSectionTitle: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.title3.bold())
                .foregroundStyle(PQColor.ink)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(PQColor.mutedInk)
        }
    }
}

private struct ProfileStatCard: View {
    let value: Int
    let label: String
    let symbol: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(accent)
                .frame(width: 38, height: 38)
                .background(accent.opacity(0.11), in: Circle())
            Text("\(value)")
                .font(.system(.title2, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(PQColor.ink)
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(PQColor.mutedInk)
        }
        .frame(maxWidth: .infinity, minHeight: 126, alignment: .leading)
        .padding(14)
        .background(PQColor.parchment.opacity(0.88), in: RoundedRectangle(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .stroke(accent.opacity(0.10), lineWidth: 1)
        }
    }
}

private struct ResponsiveCardButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .brightness(configuration.isPressed ? -0.025 : 0)
            .animation(reduceMotion ? nil : PQMotion.press, value: configuration.isPressed)
    }
}

private struct ProfileSecondaryButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(PQColor.forest)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(
                PQColor.sprout.opacity(configuration.isPressed ? 0.18 : 0.10),
                in: RoundedRectangle(cornerRadius: 15)
            )
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : PQMotion.press, value: configuration.isPressed)
    }
}

private struct ProfileEditorView: View {
    @EnvironmentObject private var profileStore: InvestigatorProfileStore
    @Environment(\.dismiss) private var dismiss

    @State private var nickname = ""
    @State private var school = ""
    @State private var avatar: InvestigatorProfile.Avatar = .leaf
    @State private var customAvatarData: Data?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var avatarError: String?
    @State private var showsDeleteConfirmation = false

    var body: some View {
        NavigationStack {
            ZStack {
                ProfileBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        avatarCustomization

                        LazyVGrid(
                            columns: [
                                GridItem(.adaptive(minimum: 52, maximum: 62), spacing: 12)
                            ],
                            spacing: 12
                        ) {
                            ForEach(InvestigatorProfile.Avatar.allCases) { option in
                                Button {
                                    avatar = option
                                    customAvatarData = nil
                                    avatarError = nil
                                    HapticFeedback.selection()
                                } label: {
                                    Image(systemName: option.symbol)
                                        .font(.headline.bold())
                                        .foregroundStyle(
                                            avatar == option && customAvatarData == nil
                                                ? .white
                                                : option.accent
                                        )
                                        .frame(width: 52, height: 52)
                                        .background(
                                            avatar == option && customAvatarData == nil
                                                ? option.accent
                                                : option.accent.opacity(0.10),
                                            in: Circle()
                                        )
                                        .overlay {
                                            Circle()
                                                .stroke(
                                                    option.accent.opacity(
                                                        avatar == option
                                                            && customAvatarData == nil
                                                            ? 0.46
                                                            : 0.10
                                                    ),
                                                    lineWidth: 2
                                                )
                                        }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(option.title)头像")
                                .accessibilityAddTraits(
                                    avatar == option && customAvatarData == nil
                                        ? .isSelected
                                        : []
                                )
                            }
                        }

                        ProfileEditorField(
                            title: "调查员代号",
                            text: $nickname
                        )
                        ProfileEditorField(
                            title: "学校或小队（选填）",
                            text: $school
                        )

                        Button("保存资料") {
                            if profileStore.updateProfile(
                                nickname: nickname,
                                school: school,
                                avatar: avatar,
                                customAvatarData: customAvatarData
                            ) {
                                dismiss()
                            } else {
                                HapticFeedback.warning()
                            }
                        }
                        .buttonStyle(PrimaryActionButtonStyle())

                        Button("删除本地账号", role: .destructive) {
                            showsDeleteConfirmation = true
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .padding(20)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("编辑资料")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
            .alert("删除本地账号？", isPresented: $showsDeleteConfirmation) {
                Button("删除", role: .destructive) {
                    dismiss()
                    profileStore.deleteLocalProfile()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("代号、自定义头像和登录状态会被删除；调查存档、照片和图鉴进度不会受影响。")
            }
            .onAppear {
                guard let profile = profileStore.profile else { return }
                nickname = profile.nickname
                school = profile.school
                avatar = profile.avatar
                customAvatarData = profile.customAvatarData
            }
            .task(id: selectedPhotoItem) {
                await loadSelectedAvatar()
            }
        }
    }

    private var avatarCustomization: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("选择头像")
                .font(.headline)
                .foregroundStyle(PQColor.ink)

            HStack(spacing: 16) {
                InvestigatorAvatarView(
                    profile: InvestigatorProfile(
                        nickname: nickname.isEmpty ? "调查员" : nickname,
                        avatar: avatar,
                        customAvatarData: customAvatarData
                    ),
                    size: 78
                )

                VStack(alignment: .leading, spacing: 8) {
                    PhotosPicker(
                        selection: $selectedPhotoItem,
                        matching: .images,
                        photoLibrary: .shared()
                    ) {
                        Label(
                            customAvatarData == nil ? "从相册选择" : "更换自定义头像",
                            systemImage: "photo.badge.plus"
                        )
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PQColor.forest)
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)

                    Text("照片会裁成方形并压缩后保存在本机。")
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let avatarError {
                Label(avatarError, systemImage: "exclamationmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PQColor.terracotta)
            }
        }
    }

    @MainActor
    private func loadSelectedAvatar() async {
        guard let selectedPhotoItem else { return }
        do {
            guard
                let sourceData = try await selectedPhotoItem.loadTransferable(
                    type: Data.self
                ),
                let processed = InvestigatorAvatarImageProcessor.avatarData(
                    from: sourceData
                )
            else {
                avatarError = "这张照片无法作为头像，请换一张试试。"
                HapticFeedback.warning()
                return
            }
            customAvatarData = processed
            avatarError = nil
            HapticFeedback.selection()
        } catch {
            avatarError = "照片读取失败，请确认后重新选择。"
            HapticFeedback.warning()
        }
    }
}

private struct ProfileEditorField: View {
    let title: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(PQColor.moss)
            TextField(title, text: $text)
                .font(.body.weight(.medium))
                .foregroundStyle(PQColor.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 52)
                .background(
                    PQColor.parchment.opacity(0.88),
                    in: RoundedRectangle(cornerRadius: 15)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 15)
                        .stroke(PQColor.forest.opacity(0.12), lineWidth: 1)
                }
        }
    }
}

#Preview {
    ProfileView {}
        .environmentObject(AppState())
        .environmentObject(InvestigatorProfileStore())
        .environmentObject(ClassroomStore())
}
