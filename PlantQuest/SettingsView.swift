import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState

    @AppStorage("soundEnabled") private var soundEnabled = true
    @AppStorage("ambientNatureEnabled") private var ambientNatureEnabled = false
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true
    @AppStorage("demoModeEnabled") private var demoModeEnabled = true
    @AppStorage("saveLocationWithEvidence") private var saveLocationWithEvidence = false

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
                                title: "稳定演示模式",
                                subtitle: "保留预置现场，断网也能完成案件",
                                symbol: "play.rectangle.fill",
                                isOn: $demoModeEnabled
                            )
                        }

                        SettingsSection(title: "隐私与数据", symbol: "hand.raised.fill") {
                            SettingsToggleRow(
                                title: "在证据中保存位置",
                                subtitle: "默认关闭；PlantQuest 不会持续追踪位置",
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
                                title: "无需账号",
                                subtitle: "不收集儿童姓名，不设置排行榜与社交关系",
                                symbol: "person.crop.circle.badge.checkmark"
                            )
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
        }
    }

    private var investigatorCard: some View {
        HStack(spacing: PQSpacing.md) {
            ZStack {
                Circle()
                    .fill(PQColor.forest)
                Image(systemName: "leaf.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
            }
            .frame(width: 58, height: 58)

            VStack(alignment: .leading, spacing: 4) {
                Text("LV.\(appState.investigatorProgress.level) · \(appState.investigatorProgress.title)")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text("\(appState.experiencePoints) XP · 数据仅保存在本机")
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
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
