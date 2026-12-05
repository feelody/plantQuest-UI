import SwiftUI

struct V6InitialPlantConfirmationView: View {
    let result: V6ConfirmedPlant
    @Binding var draft: V6InitialPlantState
    let saving: Bool
    @Binding var locationText: String
    let locating: Bool
    let locationMessage: String?
    let onBack: () -> Void
    let onConfirm: () -> Void
    let onLocate: () -> Void
    @State private var previewField: V6InitialPlantState.PreviewField = .reproductive
    private var plant: V6PlantDefinition? { V6ContentCatalog.shared.plant(result.species.speciesId) }
    private var previewStage: Int? {
        guard let plant, let id = draft.previewStageID(for: plant, focusing: previewField) else { return nil }
        return plant.twinStages?.firstIndex { $0.id == id }
    }

    private var previewTitle: String {
        switch previewField { case .growth: "生长阶段"; case .leaf: "叶片状态"; case .reproductive: "花果状态" }
    }

    var body: some View {
        VStack(spacing: 0) {
            V6PageHeader(title: "确认植物分身", onBack: onBack)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("这样建立你的植物分身，可以吗？").font(.title2.bold())
                    Text("有不合适的地方，点对应项修改；没看清的可以选「暂不确定」。")
                        .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                    V6JourneyArtwork(archive: nil, stage: Double(previewStage ?? 0), overview: previewStage == nil, speciesID: plant?.id)
                        .frame(height: 220).frame(maxWidth: .infinity)
                        .background(V6ProfileStyle.mint, in: RoundedRectangle(cornerRadius: 22))
                        .overlay(alignment: .topLeading) {
                            Text("预览 · " + previewTitle).font(.caption.weight(.semibold))
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(V6ProfileStyle.paper.opacity(0.9), in: Capsule()).padding(12)
                        }
                    VStack(alignment: .leading, spacing: 16) {
                        LabeledContent("植物", value: result.species.chineseName)
                        LabeledContent("昵称") {
                            TextField("给这株植物起个名字", text: $draft.nickname)
                                .multilineTextAlignment(.trailing)
                                .textInputAutocapitalization(.never).submitLabel(.done)
                                .accessibilityLabel("植物昵称")
                                .onChange(of: draft.nickname) { _, name in
                                    if name.count > 40 { draft.nickname = String(name.prefix(40)) }
                                }
                        }
                        Divider()
                        V6PlantStatePickerRows(plant: plant, draft: $draft, previewField: $previewField)
                    }.padding(18).background(.white, in: RoundedRectangle(cornerRadius: 20))
                    VStack(alignment: .leading, spacing: 10) {
                        Label("植物位置", systemImage: "location").font(.headline)
                        TextField("补充位置线索（仅自己可见）", text: $locationText)
                            .font(.subheadline).submitLabel(.done)
                        if let locationMessage {
                            Text(locationMessage).font(.caption).foregroundStyle(V6ProfileStyle.muted)
                        }
                        Button(action: onLocate) {
                            HStack { if locating { ProgressView() }; Text(locating ? "正在获取位置…" : "获取当前位置") }
                        }.disabled(locating).frame(minHeight: 44)
                    }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
                        .background(.white, in: RoundedRectangle(cornerRadius: 20))
                }.padding(24)
            }
            Button(action: onConfirm) {
                HStack { if saving { ProgressView().tint(.white) }; Text(saving ? "正在建立分身…" : "确认，建立分身") }
                    .font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 54)
                    .background(V6ProfileStyle.ink, in: RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(.plain).disabled(saving)
            .padding(.horizontal, 24).padding(.vertical, 16)
        }
        .interactiveDismissDisabled(saving)
        .foregroundStyle(V6ProfileStyle.ink).background(V6ProfileStyle.paper.ignoresSafeArea())
    }

}

/// The same three independent choices are used when creating and revisiting a twin.
struct V6PlantStatePickerRows: View {
    let plant: V6PlantDefinition?
    @Binding var draft: V6InitialPlantState
    @Binding var previewField: V6InitialPlantState.PreviewField
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            statePicker("生长阶段", preview: .growth, field: $draft.growth, dimensions: ["growth"], extra: [("maturePlant", "成株")])
            Divider()
            statePicker("叶片状态", preview: .leaf, field: $draft.leaf, dimensions: ["leaf"])
            Divider()
            statePicker("花果状态", preview: .reproductive, field: $draft.reproductive, dimensions: ["flower", "reproductive", "seed"], extra: [("notSeen", "未见花果")])
        }
    }

    @ViewBuilder private func statePicker(_ title: String, preview: V6InitialPlantState.PreviewField, field: Binding<V6InitialPlantState.Field>, dimensions: Set<String>, extra: [(String, String)] = []) -> some View {
        if compact {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundStyle(V6ProfileStyle.muted)
                picker(title, preview: preview, field: field, dimensions: dimensions, extra: extra)
            }
        } else {
            LabeledContent(title) { picker(title, preview: preview, field: field, dimensions: dimensions, extra: extra) }
        }
    }

    private func picker(_ title: String, preview: V6InitialPlantState.PreviewField, field: Binding<V6InitialPlantState.Field>, dimensions: Set<String>, extra: [(String, String)]) -> some View {
        Picker(title, selection: Binding(get: { field.wrappedValue.value ?? "" }, set: { value in
            var updated = field.wrappedValue
            updated.choose(value.isEmpty ? nil : value)
            field.wrappedValue = updated
            previewField = preview
        })) {
            Text("暂不确定").tag("")
            ForEach((plant?.twinStages ?? []).filter { dimensions.contains($0.dimension ?? "") && $0.referenceOnly != true }) { stage in
                Text(stage.label).tag(stage.id)
            }
            ForEach(extra, id: \.0) { option in Text(option.1).tag(option.0) }
        }.pickerStyle(.menu).labelsHidden().tint(V6ProfileStyle.teal).frame(minHeight: 44)
    }
}
