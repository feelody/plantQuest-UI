import SwiftUI

/// A suggestion is promoted only by an explicit field confirmation.
struct V6PlantStateSuggestionView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    let archiveID: UUID
    let photoID: UUID

    var body: some View {
        if let archive = store.current.archives.first(where: { $0.id == archiveID }),
           let photo = archive.photos.first(where: { $0.id == photoID }), photo.origin == .camera, photo.confirmedState == nil,
           let analysis = photo.stateAnalysis, !analysis.suggestedLabels.isEmpty,
           let contract = V6PlantStateMapping.bundledContract() {
            VStack(alignment: .leading, spacing: 10) {
                Text("照片状态待确认").font(.headline)
                Text("这些是照片中的可能现象。请对照现场确认；没看清可以直接略过。")
                    .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                ForEach(analysis.suggestedLabels, id: \.self) { label in
                    if let stage = contract.stageMappings[analysis.speciesID]?[label],
                       let name = V6PlantStateText.names[label] {
                        Button {
                            do { try store.confirmPlantStateSuggestion(archiveID: archiveID, photoID: photoID, label: label) }
                            catch { store.feedback = "暂未保存这次确认，请重试。" }
                        } label: {
                            Label(photo.observedStageID == stage ? "已确认 · " + name : "现场确认 · " + name,
                                  systemImage: photo.observedStageID == stage ? "checkmark.circle.fill" : "circle")
                                .font(.subheadline).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                        }.disabled(photo.observedStageID == stage)
                    }
                }
            }.padding(16).background(.white, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}
