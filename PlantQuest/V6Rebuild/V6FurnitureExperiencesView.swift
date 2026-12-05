import SwiftUI

struct V6FurnitureExperiencesView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.dismiss) private var dismiss
    let onChoose: (V6GardenObjectKind) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("花园里的新用途").font(.title2.bold())
                Spacer()
                Button("完成") { dismiss() }.frame(minWidth: 44, minHeight: 44)
            }.padding(.horizontal, 24).padding(.top, 16)
            ScrollView {
                LazyVStack(spacing: 16) {
                    Text("先看看它能做什么。暂时不想兑换也没关系，这里的入口会一直保留。")
                        .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                    ForEach(store.availableFurnitureExperiences, id: \.self) { kind in
                        VStack(alignment: .leading, spacing: 14) {
                            V6FurniturePurposePreview(kind: kind).frame(height: 135)
                            Text(V6FurnitureExperiencePolicy.purpose(kind)).font(.headline)
                            Text(V6FurnitureExperiencePolicy.detail(kind))
                                .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                            V6PageButton(title: actionTitle(kind)) { dismiss(); onChoose(kind) }
                        }
                        .padding(18).background(.white, in: RoundedRectangle(cornerRadius: 24))
                        .overlay { RoundedRectangle(cornerRadius: 24).stroke(V6ProfileStyle.line) }
                    }
                }.padding(24)
            }
        }
        .foregroundStyle(V6ProfileStyle.ink).background(V6ProfileStyle.paper)
        .buttonStyle(V6PressFeedbackStyle())
    }

    private func actionTitle(_ kind: V6GardenObjectKind) -> String {
        if store.current.objects.contains(where: { $0.kind == kind }) {
            return kind == .birdStation ? "打开小鸟商店" : kind == .observationDesk ? "打开观察手账" : "去花园看看"
        }
        if store.current.inventory[kind, default: 0] > 0 { return "从背包取出，去摆放" }
        return "看看\(kind.title) · \(store.shopPrice(for: kind) ?? 0) 积分"
    }
}

struct V6FurniturePurposePreview: View {
    @EnvironmentObject private var store: V6ExperienceStore
    let kind: V6GardenObjectKind
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20).fill(V6ProfileStyle.mint)
            Image(kind.imageName()).resizable().scaledToFit().padding(18)
            if kind == .birdStation {
                Image("GardenFurnitureBirdMessenger").resizable().scaledToFit()
                    .frame(width: 66, height: 54).offset(x: 55, y: -32)
            } else if kind == .observationDesk {
                Group {
                    if let latest = store.latestRealGardenObservation {
                        V6ObservationImage(photo: latest.photo)
                    } else {
                        Image(systemName: "book.pages.fill").resizable().scaledToFit()
                            .foregroundStyle(V6ProfileStyle.teal).padding(8)
                    }
                }
                .frame(width: 48, height: 38).clipped()
                .background(.white).clipShape(RoundedRectangle(cornerRadius: 6))
                .rotationEffect(.degrees(-8)).offset(x: 48, y: -20)
            }
        }.accessibilityHidden(true)
    }
}
