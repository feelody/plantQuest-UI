import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var profileStore: InvestigatorProfileStore

    @AppStorage("soundEnabled") private var soundEnabled = true
    @AppStorage("ambientNatureEnabled") private var ambientNatureEnabled = false
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true
    @AppStorage("demoModeEnabled") private var demoModeEnabled = true
    @AppStorage("saveLocationWithEvidence") private var saveLocationWithEvidence = false
    @State private var showsDeleteAccountConfirmation = false

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        investigatorCard

                        SettingsSection(title: "声音与触觉", symbol: "speaker.wave.2.fill") {
                            SettingsToggleRow(
                                title: "操作音效",
                                subtitle: "快门、纸张、铅笔与结案印章",
                                symbol: "speaker.wave.2",
                                isOn: $soundEnabled
                            )
                            Divider()
                            SettingsToggleRow(
                                title: "自然环境声",
                                subtitle: "调查时播放轻微鸟鸣，默认关闭",
                                symbol: "bird.fill",
                                isOn: $ambientNatureEnabled
                            )
                            .disabled(!soundEnabled)
                            .opacity(soundEnabled ? 1 : 0.5)
                            Divider()
                            SettingsToggleRow(
                                title: "触觉反馈",
                                subtitle: "发现线索、排除假设和结案反馈",
                                symbol: "hand.tap.fill",
                                isOn: $hapticsEnabled
                            )
                        }

                        SettingsSection(title: "调查体验", symbol: "magnifyingglass") {
                            SettingsToggleRow(
                                title: "优先显示稳定演示入口",
                                subtitle: "关闭后仍可在权限或追踪异常时切换预置现场",
                                symbol: "play.rectangle.fill",
                                isOn: $demoModeEnabled
                            )
                            Divider()
                            SettingsInformationRow(
                                title: "核心功能离线可用",
                                subtitle: "案件、地图演示点、植物知识和手账均预置在本机",
                                symbol: "wifi.slash"
                            )
                        }

                        SettingsSection(title: "隐私与数据", symbol: "hand.raised.fill") {
                            SettingsToggleRow(
                                title: "在手账中保存调查点",
                                subtitle: "默认关闭；只记录任务点名称，不保存精确坐标",
                                symbol: "location.fill",
                                isOn: $saveLocationWithEvidence
                            )
                            Divider()
                            SettingsInformationRow(
                                title: "照片保存在本机",
                                subtitle: "证据照片不会自动上传，也不会进入公开社区",
                                symbol: "iphone.gen3"
                            )
                            Divider()
                            SettingsInformationRow(
                                title: "调查员资料保存在本机",
                                subtitle: "只保存代号与头像，不要求手机号、邮箱或真实姓名",
                                symbol: "person.crop.circle.badge.checkmark"
                            )
                        }

                        SettingsSection(title: "账号与存档", symbol: "externaldrive.fill") {
                            NavigationLink {
                                SaveManagementView()
                            } label: {
                                SettingsNavigationRow(
                                    title: "管理调查存档",
                                    subtitle: "查看或删除未完成调查的存档",
                                    symbol: "tray.full.fill"
                                )
                            }
                            .buttonStyle(.plain)

                            Divider()

                            Button(role: .destructive) {
                                showsDeleteAccountConfirmation = true
                            } label: {
                                SettingsActionRow(
                                    title: "删除本地账号",
                                    subtitle: "删除代号、头像和登录状态，不删除调查存档",
                                    symbol: "person.crop.circle.badge.minus",
                                    color: .red
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        SettingsSection(title: "帮助", symbol: "questionmark.circle.fill") {
                            NavigationLink {
                                InvestigationHelpView()
                            } label: {
                                SettingsNavigationRow(
                                    title: "怎样完成一次调查",
                                    subtitle: "查看地图、AR、证据与推理的完整说明",
                                    symbol: "book.pages.fill"
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        VStack(spacing: 4) {
                            Text("探植记 PlantQuest")
                                .font(.caption.weight(.semibold))
                            Text("自然调查局 · 版本 1.0")
                                .font(.caption2)
                        }
                        .foregroundStyle(PQColor.mutedInk)
                        .frame(maxWidth: .infinity)
                        .padding(.top, PQSpacing.sm)
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(PQSpacing.md)
                    .padding(.bottom, PQSpacing.xl)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        dismiss()
                    }
                }
            }
            .alert(
                "删除本地账号？",
                isPresented: $showsDeleteAccountConfirmation
            ) {
                Button("删除账号", role: .destructive) {
                    profileStore.deleteLocalProfile()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("代号、自定义头像和登录状态会被删除。调查存档、照片、手账和图鉴进度仍会保留。")
            }
        }
    }

    private var investigatorCard: some View {
        let profile = profileStore.profile ?? .guest

        return HStack(spacing: PQSpacing.md) {
            InvestigatorAvatarView(
                profile: profile,
                size: 58,
                showsLevel: appState.investigatorProgress.level
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(profile.nickname)
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text(
                    "LV.\(appState.investigatorProgress.level) \(appState.investigatorProgress.title) · \(appState.experiencePoints) XP"
                )
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
            }
            Spacer()
        }
        .paperCard()
    }
}

private struct SaveManagementView: View {
    private struct SaveEntry: Identifiable {
        let id: String
        let quest: Quest
        let session: QuestSession
        let isLatest: Bool
        let label: String
    }

    @EnvironmentObject private var appState: AppState
    @State private var pendingDeletion: SaveEntry?

    private var entries: [SaveEntry] {
        SampleContent.allQuests.flatMap { quest in
            var questEntries: [SaveEntry] = []
            if let latest = appState.activeSession(for: quest.id) {
                questEntries.append(
                    SaveEntry(
                        id: "\(quest.id)-latest",
                        quest: quest,
                        session: latest,
                        isLatest: true,
                        label: "当前存档"
                    )
                )
            }
            questEntries.append(
                contentsOf: appState
                    .preservedSessions(for: quest.id)
                    .enumerated()
                    .map { index, session in
                        SaveEntry(
                            id: "\(quest.id)-archive-\(index)-\(session.startedAt?.timeIntervalSinceReferenceDate ?? 0)",
                            quest: quest,
                            session: session,
                            isLatest: false,
                            label: "历史存档 \(index + 1)"
                        )
                    }
            )
            return questEntries
        }
    }

    var body: some View {
        ZStack {
            PaperBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PlantQuestPageIntro(
                        title: "调查存档",
                        subtitle: "这里保存尚未完成的调查。删除后无法恢复，但不会影响已经归档到手账的案件。",
                        symbol: "tray.full.fill",
                        accent: PQColor.terracotta
                    )

                    if entries.isEmpty {
                        emptyState
                    } else {
                        ForEach(entries) { entry in
                            saveRow(entry)
                        }
                    }
                }
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity)
                .padding(PQSpacing.md)
                .padding(.bottom, PQSpacing.xl)
            }
        }
        .navigationTitle("存档管理")
        .navigationBarTitleDisplayMode(.inline)
        .alert(item: $pendingDeletion) { entry in
            Alert(
                title: Text("删除「\(entry.quest.title)」的\(entry.label)？"),
                message: Text("这份调查进度删除后无法恢复，其他存档和已完成的手账不会受影响。"),
                primaryButton: .destructive(Text("删除")) {
                    delete(entry)
                },
                secondaryButton: .cancel(Text("取消"))
            )
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "tray")
                .font(.system(size: 36, weight: .medium))
                .foregroundStyle(PQColor.moss)
            Text("没有未完成的调查存档")
                .font(.headline)
                .foregroundStyle(PQColor.ink)
            Text("开始调查并选择“保存并离开”后，存档会出现在这里。")
                .font(.subheadline)
                .foregroundStyle(PQColor.mutedInk)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 220)
        .paperCard()
        .accessibilityElement(children: .combine)
    }

    private func saveRow(_ entry: SaveEntry) -> some View {
        HStack(spacing: 14) {
            Image(systemName: entry.isLatest ? "clock.arrow.circlepath" : "archivebox.fill")
                .font(.title3)
                .foregroundStyle(entry.isLatest ? PQColor.forest : PQColor.terracotta)
                .frame(width: 48, height: 48)
                .background(
                    (entry.isLatest ? PQColor.sprout : PQColor.terracotta)
                        .opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 15)
                )

            VStack(alignment: .leading, spacing: 4) {
                Text(entry.quest.title)
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text("\(entry.label) · \(entry.session.stage.resumeDescription)")
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
                Text(timestamp(entry.session))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(PQColor.forest)
            }

            Spacer(minLength: 6)

            Button(role: .destructive) {
                pendingDeletion = entry
            } label: {
                Image(systemName: "trash")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.red)
                    .frame(width: 44, height: 44)
                    .background(Color.red.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("删除\(entry.quest.title)的\(entry.label)")
        }
        .paperCard()
    }

    private func delete(_ entry: SaveEntry) {
        if entry.isLatest {
            appState.clearActiveSession(for: entry.quest.id)
        } else {
            appState.deletePreservedSession(
                entry.session,
                for: entry.quest.id
            )
        }
        HapticFeedback.warning()
    }

    private func timestamp(_ session: QuestSession) -> String {
        guard let date = session.startedAt else { return "尚未记录时间" }
        return date.formatted(
            date: .abbreviated,
            time: .shortened
        )
    }
}

private struct InvestigationHelpView: View {
    var body: some View {
        ZStack {
            PaperBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: PQSpacing.lg) {
                    VStack(alignment: .leading, spacing: 6) {
                        SectionEyebrow(text: "FIELD GUIDE")
                        Text("自然调查指南")
                            .font(.system(.largeTitle, design: .serif, weight: .bold))
                            .foregroundStyle(PQColor.ink)
                        Text("PlantQuest 不会替你给出答案，它会帮助你把观察组织成证据。")
                            .font(.subheadline)
                            .foregroundStyle(PQColor.mutedInk)
                    }

                    HelpStep(
                        number: "01",
                        title: "接受委托",
                        symbol: "doc.text.magnifyingglass",
                        text: "阅读案件悬念、预计时间和调查地点。没有准备好时可以随时离开。"
                    )
                    HelpStep(
                        number: "02",
                        title: "前往现场",
                        symbol: "map.fill",
                        text: "地图只提供探索感，不会阻断任务。拒绝定位或没有网络时，仍可使用预置现场。"
                    )
                    HelpStep(
                        number: "03",
                        title: "移动并观察",
                        symbol: "arkit",
                        text: "缓慢移动设备，锁定植物附近区域。按提示观察叶缘、叶背、地面和对照对象。"
                    )
                    HelpStep(
                        number: "04",
                        title: "连接证据",
                        symbol: "point.3.connected.trianglepath.dotted",
                        text: "判断每条证据是支持、冲突还是暂时无法判断。你可以随时修正假设。"
                    )
                    HelpStep(
                        number: "05",
                        title: "归档结论",
                        symbol: "book.closed.fill",
                        text: "结论会保留可信度和不确定性，照片、证据链与植物档案保存在本机。"
                    )

                    VStack(alignment: .leading, spacing: 9) {
                        Label("AR 出现问题时", systemImage: "wrench.and.screwdriver.fill")
                            .font(.headline)
                            .foregroundStyle(PQColor.forest)
                        Text("先尝试恢复；如果原区域已经丢失，选择重新定位；现场条件不合适时，切换预置现场继续。")
                            .font(.body)
                            .foregroundStyle(PQColor.mutedInk)
                            .lineSpacing(4)
                    }
                    .paperCard()
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .padding(PQSpacing.md)
                .padding(.bottom, PQSpacing.xl)
            }
        }
        .navigationTitle("帮助")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct HelpStep: View {
    let number: String
    let title: String
    let symbol: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.headline)
                Text(number)
                    .font(.caption2.bold().monospacedDigit())
            }
            .foregroundStyle(.white)
            .frame(width: 48, height: 58)
            .background(PQColor.forestSolid, in: RoundedRectangle(cornerRadius: 15))

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(PQColor.mutedInk)
                    .lineSpacing(3)
            }
            Spacer()
        }
        .paperCard()
    }
}

private struct SettingsSection<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: PQSpacing.sm) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(PQColor.forest)
                .padding(.horizontal, 4)

            VStack(spacing: PQSpacing.sm) {
                content()
            }
            .paperCard()
        }
    }
}

private struct SettingsToggleRow: View {
    let title: String
    let subtitle: String
    let symbol: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: PQSpacing.md) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(PQColor.moss)
                .frame(width: 34)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(PQColor.ink)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            Toggle("", isOn: $isOn)
                .labelsHidden()
                .accessibilityLabel(title)
                .accessibilityHint(subtitle)
        }
        .frame(minHeight: 52)
    }
}

private struct SettingsInformationRow: View {
    let title: String
    let subtitle: String
    let symbol: String

    var body: some View {
        HStack(alignment: .top, spacing: PQSpacing.md) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(PQColor.moss)
                .frame(width: 34)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(PQColor.ink)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
        .frame(minHeight: 52)
    }
}

private struct SettingsNavigationRow: View {
    let title: String
    let subtitle: String
    let symbol: String

    var body: some View {
        HStack(alignment: .top, spacing: PQSpacing.md) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(PQColor.moss)
                .frame(width: 34)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(PQColor.ink)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    .multilineTextAlignment(.leading)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(PQColor.moss)
                .frame(minHeight: 44)
        }
        .frame(minHeight: 52)
    }
}

private struct SettingsActionRow: View {
    let title: String
    let subtitle: String
    let symbol: String
    let color: Color

    var body: some View {
        HStack(alignment: .top, spacing: PQSpacing.md) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 34)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(color)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}
