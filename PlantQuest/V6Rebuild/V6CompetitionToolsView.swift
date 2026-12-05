import SwiftUI

struct V6CompetitionToolsView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.dismiss) private var dismiss
    @State private var dialog: Dialog?
    @State private var customDays = 7
    private static let secondsPerDay: TimeInterval = 86_400
    private enum Dialog { case reset, failure(String) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .center, spacing: 20) {
                    Label("无限金币 · 成长和解锁规则与正式花园相同", systemImage: "infinity")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                    VStack(spacing: 8) {
                        Text("花园模拟时间").font(.caption).foregroundStyle(.secondary)
                        Text(simulatedDate).font(.title3.bold()).monospacedDigit()
                        Text("快进会推进成长、照料冷却、恢复和收获等待。真实照片的日期保持原样。")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    HStack(spacing: 12) {
                        advanceButton("快进 1 小时", seconds: 3600)
                        advanceButton("快进 1 天", seconds: Self.secondsPerDay)
                    }
                    DisclosureGroup("自选快进天数") {
                        Picker("快进天数", selection: $customDays) {
                            ForEach(1...365, id: \.self) { days in
                                Text("\(days) 天").tag(days)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(height: 130)
                        .accessibilityIdentifier("competition-custom-days")
                        advanceButton("快进 \(customDays) 天", seconds: Double(customDays) * Self.secondsPerDay)
                            .accessibilityIdentifier("competition-custom-advance")
                    }
                    Button {
                        perform { try store.advanceToNextCompetitionEvent() }
                    } label: {
                        VStack(spacing: 6) {
                            Label("到下个事件", systemImage: "forward.end.fill").font(.headline)
                            Text(store.nextCompetitionEvent?.title ?? "暂时没有等待中的进度")
                                .font(.caption)
                        }
                        .frame(maxWidth: .infinity, minHeight: 68)
                        .foregroundStyle(.white)
                        .background(V6ProfileStyle.teal, in: RoundedRectangle(cornerRadius: 18))
                    }
                    .buttonStyle(V6PressFeedbackStyle())
                    .disabled(store.nextCompetitionEvent == nil)
                    .opacity(store.nextCompetitionEvent == nil ? 0.55 : 1)
                    .accessibilityIdentifier("competition-next-event")
                    Text("比赛进度和照片仅保存在本机，不上传云端。退出后可以继续，也可以重置这座比赛花园。")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button("重置比赛花园", role: .destructive) { dialog = .reset }
                        .foregroundStyle(Color(red: 0.70, green: 0.22, blue: 0.18))
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("competition-reset")
                }
                .multilineTextAlignment(.center)
                .foregroundStyle(.primary)
                .padding(24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("流光加速")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color(.systemGroupedBackground), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .onAppear {
                do { try store.refreshGrowth(); store.refreshDemoTwoRecovery() }
                catch { dialog = .failure(error.localizedDescription) }
            }
        }
        .alert(dialogTitle,isPresented:Binding(get:{ dialog != nil },set:{ if !$0 { dialog = nil } }),presenting:dialog) { value in
            switch value {
            case .reset:
                Button("取消",role:.cancel) { }
                Button("重置",role:.destructive) { perform { try store.resetCompetitionProgress() } }
            case .failure: Button("知道了",role:.cancel) { }
            }
        } message: { value in
            switch value {
            case .reset: Text("将清除比赛进度与比赛照片，并恢复初始布置。此操作无法撤销，不影响正式花园。")
            case .failure(let message): Text(message)
            }
        }
    }
    private var dialogTitle: String { if case .reset = dialog { return "重置比赛花园？" };return "暂时无法完成" }

    private var simulatedDate: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = TimeZone(secondsFromGMT: 8 * 3600)
        formatter.dateFormat = "yyyy年M月d日 HH:mm"
        return formatter.string(from: store.gardenNow)
    }

    private func advanceButton(_ title: String, seconds: TimeInterval) -> some View {
        Button { perform { try store.advanceCompetitionTime(by: seconds) } } label: {
            Text(title).font(.subheadline.bold())
                .foregroundStyle(V6ProfileStyle.teal)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(V6ProfileStyle.mint, in: RoundedRectangle(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).stroke(V6ProfileStyle.teal.opacity(0.2)) }
        }.buttonStyle(V6PressFeedbackStyle())
    }

    private func perform(_ action: () throws -> Void) {
        do { try action(); dismiss() }
        catch { dialog = .failure(error.localizedDescription) }
    }
}
