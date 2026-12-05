import SwiftUI

/// A one-time reveal, never a source of inventory or points.
struct V6FurnitureUnlockArtwork: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let kinds: [V6GardenObjectKind]
    @State private var revealed = false

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 85))], spacing: 12) {
            ForEach(Array(kinds.enumerated()), id: \.element) { index, kind in
                VStack(spacing: 6) {
                    Image(kind.imageName()).resizable().scaledToFit()
                        .frame(height: 70)
                        .frame(maxWidth: .infinity)
                        .background(V6ProfileStyle.mint, in: RoundedRectangle(cornerRadius: 18))
                        .accessibilityHidden(true)
                    Text(kind.title).font(.caption.weight(.semibold))
                }
                .opacity(revealed ? 1 : 0)
                .scaleEffect(reduceMotion || revealed ? 1 : 0.95)
                .animation(V6Motion.reward(reduceMotion: reduceMotion)
                    .delay(reduceMotion ? 0 : Double(index) * 0.04), value: revealed)
            }
        }
        .onAppear { revealed = true }
    }
}

struct V6FurnitureUnlockCard: View {
    let kinds: [V6GardenObjectKind]
    var title = "新的家具解锁了"
    var detail = "到小鸟商店兑换后，就能从背包取出，布置你的花园。"
    var actionTitle = "去小鸟商店"
    let onContinue: () -> Void
    let onLater: () -> Void
    var onChoose: ((V6GardenObjectKind) -> Void)? = nil

    var body: some View {
        ZStack {
            Color.black.opacity(0.46).ignoresSafeArea().accessibilityHidden(true)
            V6AdaptiveModalContent {
                VStack(spacing: 20) {
                    Label("花园新发现", systemImage: "sparkles")
                        .font(.caption.bold()).foregroundStyle(V6ProfileStyle.teal)
                    Text(title).font(.title2.bold()).multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    if kinds.count == 1, let kind = kinds.first,
                       kind == .birdStation || kind == .observationDesk {
                        V6FurniturePurposePreview(kind: kind).frame(height: 160)
                    } else {
                        V6FurnitureUnlockArtwork(kinds: kinds)
                    }
                    Text(detail).font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                        .multilineTextAlignment(.center)
                    if let onChoose {
                        ForEach(kinds, id: \.self) { kind in
                            Button { onChoose(kind) } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(V6FurnitureExperiencePolicy.purpose(kind)).font(.subheadline.bold())
                                        Text(V6FurnitureExperiencePolicy.detail(kind)).font(.caption)
                                    }
                                    Spacer(minLength: 8)
                                    Image(systemName: "chevron.right")
                                }.padding(12).frame(maxWidth: .infinity, minHeight: 44)
                                .background(V6ProfileStyle.mint, in: RoundedRectangle(cornerRadius: 14))
                            }.buttonStyle(V6PressFeedbackStyle())
                        }
                    }
                    V6PageButton(title: actionTitle, action: onContinue)
                    Button("稍后再看", action: onLater).frame(minHeight: 44)
                        .buttonStyle(V6PressFeedbackStyle())
                }
                .padding(24).frame(maxWidth: 350)
                .background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 28))
                .overlay { RoundedRectangle(cornerRadius: 28).stroke(V6ProfileStyle.line) }
                .padding(24)
            }
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(.center, for: .alignment)
        }
        .foregroundStyle(V6ProfileStyle.ink)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onLater)
        .onAppear { V6SoundEffects.shared.play(.reward) }
    }
}
