import PhotosUI
import SwiftUI

struct SignInView: View {
    private enum Mode {
        case existing
        case create
    }

    @EnvironmentObject private var profileStore: InvestigatorProfileStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mode: Mode = .create
    @State private var nickname = ""
    @State private var school = ""
    @State private var avatar: InvestigatorProfile.Avatar = .leaf
    @State private var customAvatarData: Data?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var validationMessage: String?
    @State private var hasAppeared = false
    @FocusState private var focusedField: Field?

    private enum Field {
        case nickname
        case school
    }

    var body: some View {
        ZStack {
            IdentityBackground()

            ViewThatFits(in: .vertical) {
                signInContent

                ScrollView {
                    signInContent
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollIndicators(.hidden)
            }
        }
        .onAppear {
            mode = profileStore.profile == nil ? .create : .existing
            guard !hasAppeared else { return }
            withAnimation(reduceMotion ? .easeOut(duration: 0.14) : PQMotion.entrance) {
                hasAppeared = true
            }
        }
        .task(id: selectedPhotoItem) {
            await loadSelectedAvatar()
        }
    }

    private var signInContent: some View {
        VStack(spacing: 18) {
            brandHero
            identityCard
            privacyPromise
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 24)
    }

    private var brandHero: some View {
        VStack(spacing: 8) {
            PlantQuestLogoSymbol(size: 104, showsHalo: true)
                .scaleEffect(hasAppeared ? 1 : 0.88)
                .rotationEffect(.degrees(hasAppeared || reduceMotion ? 0 : -5))
                .opacity(hasAppeared ? 1 : 0)

            Text(mode == .existing ? "欢迎回来" : "创建调查员资料")
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(PQColor.ink)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            Text(
                mode == .existing
                    ? "继续保存你的观察、证据与成长记录。"
                    : "设置代号和头像，让每次调查都有属于你的记录。"
            )
            .font(.body)
            .foregroundStyle(PQColor.mutedInk)
            .multilineTextAlignment(.center)
            .lineSpacing(4)
        }
        .offset(y: hasAppeared || reduceMotion ? 0 : 12)
        .opacity(hasAppeared ? 1 : 0)
    }

    @ViewBuilder
    private var identityCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            if mode == .existing, let profile = profileStore.profile {
                existingProfileContent(profile)
            } else {
                createProfileContent
            }
        }
        .padding(20)
        .background(
            PQColor.parchment.opacity(0.94),
            in: RoundedRectangle(cornerRadius: 30)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 30)
                .stroke(PQColor.forest.opacity(0.11), lineWidth: 1)
        }
        .shadow(color: PQColor.forest.opacity(0.12), radius: 24, y: 12)
        .offset(y: hasAppeared || reduceMotion ? 0 : 24)
        .opacity(hasAppeared ? 1 : 0)
        .animation(
            reduceMotion
                ? .easeOut(duration: 0.14)
                : PQMotion.entrance.delay(0.08),
            value: hasAppeared
        )
    }

    private func existingProfileContent(
        _ profile: InvestigatorProfile
    ) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 16) {
                InvestigatorAvatarView(profile: profile, size: 76)

                VStack(alignment: .leading, spacing: 4) {
                    Text(profile.isGuest ? "访客资料" : "已保存的个人资料")
                        .font(.caption.bold())
                        .foregroundStyle(PQColor.moss)
                    Text(profile.nickname)
                        .font(.title2.bold())
                        .foregroundStyle(PQColor.ink)
                    Text(profile.schoolDisplayName)
                        .font(.subheadline)
                        .foregroundStyle(PQColor.mutedInk)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 10) {
                IdentityBenefit(symbol: "book.closed.fill", title: "调查手账")
                IdentityBenefit(symbol: "seal.fill", title: "成就徽章")
                IdentityBenefit(symbol: "leaf.fill", title: "植物图鉴")
            }

            Button {
                HapticFeedback.selection()
                profileStore.resumeExistingProfile()
            } label: {
                HStack {
                    Text("继续登录")
                    Spacer()
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.title2)
                }
                .padding(.horizontal, 20)
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .accessibilityHint("使用\(profile.nickname)的已保存资料")

            Button {
                withAnimation(
                    reduceMotion
                        ? .easeOut(duration: 0.14)
                        : PQMotion.selection
                ) {
                    mode = .create
                    nickname = ""
                    school = ""
                    customAvatarData = nil
                    validationMessage = nil
                }
            } label: {
                Text("创建新的调查员资料")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
            .foregroundStyle(PQColor.forest)
            .accessibilityHint("不会删除已有调查进度")
        }
    }

    private var createProfileContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text("选择你的自然标记")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text("使用植物角色，不需要上传真实头像。")
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
            }

            avatarPicker

            VStack(alignment: .leading, spacing: 12) {
                ProfileField(
                    title: "调查员代号",
                    prompt: "例如：青桐、小叶",
                    symbol: "person.fill",
                    text: $nickname
                )
                .focused($focusedField, equals: .nickname)
                .submitLabel(.next)
                .onSubmit {
                    focusedField = .school
                }

                ProfileField(
                    title: "学校或小队（选填）",
                    prompt: "例如：春芽自然小队",
                    symbol: "building.columns.fill",
                    text: $school
                )
                .focused($focusedField, equals: .school)
                .submitLabel(.done)
                .onSubmit(createProfile)
            }

            if let validationMessage {
                Label(validationMessage, systemImage: "exclamationmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PQColor.terracotta)
                    .transition(.opacity)
            }

            Button(action: createProfile) {
                HStack {
                    Text("创建资料并进入")
                    Spacer()
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.title2)
                }
                .padding(.horizontal, 20)
            }
            .buttonStyle(PrimaryActionButtonStyle())

            Button {
                focusedField = nil
                HapticFeedback.selection()
                profileStore.continueAsGuest()
            } label: {
                Text("暂不填写，直接探索")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
            .foregroundStyle(PQColor.forest)
        }
    }

    private var avatarPicker: some View {
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(
                columns: [
                    GridItem(.adaptive(minimum: 48, maximum: 58), spacing: 10)
                ],
                spacing: 10
            ) {
                ForEach(InvestigatorProfile.Avatar.allCases) { option in
                    Button {
                        withAnimation(reduceMotion ? nil : PQMotion.selection) {
                            avatar = option
                            customAvatarData = nil
                        }
                        validationMessage = nil
                        HapticFeedback.selection()
                    } label: {
                        Image(systemName: option.symbol)
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(
                                avatar == option && customAvatarData == nil
                                    ? .white
                                    : option.accent
                            )
                            .frame(width: 50, height: 50)
                            .background(
                                avatar == option && customAvatarData == nil
                                    ? option.accent
                                    : option.accent.opacity(0.10),
                                in: Circle()
                            )
                            .overlay {
                                Circle()
                                    .stroke(
                                        avatar == option && customAvatarData == nil
                                            ? Color.white.opacity(0.72)
                                            : option.accent.opacity(0.15),
                                        lineWidth: avatar == option
                                            && customAvatarData == nil ? 3 : 1
                                    )
                                    .padding(
                                        avatar == option && customAvatarData == nil
                                            ? 4
                                            : 0
                                    )
                            }
                            .scaleEffect(
                                avatar == option
                                    && customAvatarData == nil
                                    && !reduceMotion
                                    ? 1.04
                                    : 1
                            )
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

            HStack(spacing: 12) {
                if customAvatarData != nil {
                    InvestigatorAvatarView(
                        profile: InvestigatorProfile(
                            nickname: nickname.isEmpty ? "调查员" : nickname,
                            avatar: avatar,
                            customAvatarData: customAvatarData
                        ),
                        size: 50
                    )
                }

                PhotosPicker(
                    selection: $selectedPhotoItem,
                    matching: .images,
                    photoLibrary: .shared()
                ) {
                    Label(
                        customAvatarData == nil ? "使用自己的照片" : "更换照片",
                        systemImage: "photo.badge.plus"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PQColor.forest)
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var privacyPromise: some View {
        VStack(spacing: 8) {
            Label("无需注册，也不用填写手机号或真实姓名", systemImage: "hand.raised.fill")
                .font(.caption.weight(.semibold))
            Text("调查照片与进度默认只保存在这台设备上；你可以稍后在“我的”中修改或删除身份。")
                .font(.caption2)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
        }
        .foregroundStyle(PQColor.mutedInk)
        .padding(.horizontal, 14)
        .opacity(hasAppeared ? 1 : 0)
        .animation(
            reduceMotion
                ? .easeOut(duration: 0.14)
                : PQMotion.entrance.delay(0.18),
            value: hasAppeared
        )
    }

    private func createProfile() {
        focusedField = nil
        guard
            profileStore.createProfile(
                nickname: nickname,
                school: school,
                avatar: avatar,
                customAvatarData: customAvatarData
            )
        else {
            withAnimation(.easeOut(duration: 0.16)) {
                validationMessage = "先给自己取一个调查员代号。"
            }
            HapticFeedback.warning()
            return
        }

        validationMessage = nil
        HapticFeedback.investigationCompleted()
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
                validationMessage = "这张照片无法作为头像，请换一张试试。"
                HapticFeedback.warning()
                return
            }
            customAvatarData = processed
            validationMessage = nil
            HapticFeedback.selection()
        } catch {
            validationMessage = "照片读取失败，请确认后重新选择。"
            HapticFeedback.warning()
        }
    }
}

private struct IdentityBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    PQColor.parchment,
                    PQColor.skySurface,
                    PQColor.sproutSurface
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if !reduceTransparency {
                Circle()
                    .fill(PQColor.sunlight.opacity(0.12))
                    .frame(width: 280, height: 280)
                    .blur(radius: 2)
                    .offset(x: 150, y: -290)

                Circle()
                    .fill(PQColor.sky.opacity(0.08))
                    .frame(width: 330, height: 330)
                    .offset(x: -180, y: 330)

                Image("PaperTexture")
                    .resizable(resizingMode: .tile)
                    .opacity(0.16)
            }
        }
        .ignoresSafeArea()
    }
}

private struct IdentityBenefit: View {
    let symbol: String
    let title: String

    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(PQColor.forest)
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(PQColor.mutedInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 68)
        .background(PQColor.sprout.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct ProfileField: View {
    let title: String
    let prompt: String
    let symbol: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(title, systemImage: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(PQColor.moss)

            TextField(prompt, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.body.weight(.medium))
                .foregroundStyle(PQColor.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 52)
                .background(
                    PQColor.fieldPaper.opacity(0.72),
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
    SignInView()
        .environmentObject(InvestigatorProfileStore())
}
