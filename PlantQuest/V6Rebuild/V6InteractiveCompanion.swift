import SwiftUI

struct V6InteractiveCompanion: View {
    let size: CGSize
    let guidance: String
    let conversationAllowed: Bool
    var dismissRequest = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var interaction = V6CompanionInteraction()
    @State private var bounce: CGFloat = 0
    @State private var squash: CGFloat = 1

    var body: some View {
        let scale = V6CompanionProjection.scale(in: size)
        let hitCenter = V6CompanionProjection.point(.init(x: 199, y: 166), in: size)
        ZStack(alignment: .topLeading) {
            V6DoorwayCompanion(size: size, bounce: bounce, squash: squash)
            Button(action: poke) {
                Color.clear.frame(width: max(44, 44 * scale), height: max(56, 56 * scale))
                    .contentShape(Rectangle())
            }.buttonStyle(.plain)
                .anchorPreference(key: V6CompanionDismissAnchors.self, value: .bounds) { [.companion: $0] }
                .position(hitCenter)
                .disabled(!conversationAllowed)
                .accessibilityLabel("种子伙伴")
                .accessibilityHint("轻点听听花园提醒或植物小知识")
            if conversationAllowed, let message = interaction.message {
                V6CompanionSpeechBubble(message: message)
                    .frame(width: min(size.width - 32, 248 * scale))
                    .contentShape(Rectangle()).onTapGesture { }
                    .accessibilityAction(.escape) { interaction.dismiss() }
                    .anchorPreference(key: V6CompanionDismissAnchors.self, value: .bounds) { [.bubble: $0] }
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .offset(x: bubbleCenterX(scale: scale) - size.width / 2,
                            y: max(0, V6CompanionProjection.bubbleTop(in: size)))
                    .transition(.opacity)
            }
        }.frame(width: size.width, height: size.height)
            .animation(.easeOut(duration: 0.16), value: interaction.message)
            .task(id: interaction.sequence) {
                guard interaction.message != nil else { return }
                // Figma's written handoff: 80ms press, 160ms peak, 220ms rest.
                if !reduceMotion {
                    withAnimation(.easeOut(duration: 0.08)) { squash = 0.94; bounce = 0 }
                    do { try await Task.sleep(for: .milliseconds(80)) } catch { return }
                    withAnimation(.easeOut(duration: 0.08)) { squash = 1.02; bounce = -2 }
                    do { try await Task.sleep(for: .milliseconds(80)) } catch { return }
                    withAnimation(.easeOut(duration: 0.06)) { squash = 1; bounce = 0 }
                }
                do {
                    let elapsed = reduceMotion ? 0.0 : 0.16
                    try await Task.sleep(for: .seconds(V6CompanionInteraction.bubbleLifetime - elapsed))
                    interaction.dismiss()
                } catch { }
            }
            .onChange(of: dismissRequest) { _, _ in
                interaction.dismiss(); squash = 1; bounce = 0
            }
            .onChange(of: conversationAllowed) { _, allowed in if !allowed { reset() } }
            .onChange(of: scenePhase) { _, phase in if phase != .active { reset() } }
            .onChange(of: reduceMotion) { _, _ in reset() }
            .onDisappear { reset() }
    }

    private func bubbleCenterX(scale: CGFloat) -> CGFloat {
        let width = min(size.width - 32, 248 * scale)
        let x = V6CompanionProjection.feet(in: size).x
        return min(max(x, width / 2 + 16), size.width - width / 2 - 16)
    }
    private func poke() {
        guard conversationAllowed else { return }
        if interaction.tap(at: ProcessInfo.processInfo.systemUptime, guidance: guidance,
                           affectionRoll: Double.random(in: 0..<1)) {
            V6SoundEffects.shared.play(.companion)
        }
    }
    private func reset() { interaction = .init(); squash = 1; bounce = 0 }
}

struct V6CompanionSpeechBubble: View {
    let message: V6CompanionMessage
    @ScaledMetric(relativeTo: .caption) private var labelSize: CGFloat = 11
    @ScaledMetric(relativeTo: .subheadline) private var bodySize: CGFloat = 13
    private var accent: Color {
        message.kind == .affection ? V6ProfileStyle.coral : Color(red: 23/255, green: 139/255, blue: 130/255)
    }
    var body: some View {
        VStack(spacing: -1) {
            Image("V6CompanionBubbleTip").resizable().frame(width: 18, height: 14)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(message.title).font(.system(size: labelSize, weight: .bold)).foregroundStyle(accent)
                Text(message.body).font(.system(size: bodySize)).foregroundStyle(V6ProfileStyle.ink)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                Text(message.footnote).font(.system(size: labelSize)).foregroundStyle(V6ProfileStyle.muted)
            }.padding(.horizontal, 12).padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 20))
                .overlay { RoundedRectangle(cornerRadius: 20).stroke(accent, lineWidth: 1) }
        }
        .shadow(color: V6ProfileStyle.ink.opacity(0.12), radius: 12, y: 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}


enum V6CompanionDismissTarget: Hashable { case bubble, companion }
struct V6CompanionDismissAnchors: PreferenceKey {
    static var defaultValue: [V6CompanionDismissTarget: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [V6CompanionDismissTarget: Anchor<CGRect>], nextValue: () -> [V6CompanionDismissTarget: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

struct V6CompanionOutsideTapRegion: Shape {
    let preserved: [CGRect]
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.addRect(rect)
            for frame in preserved { path.addRect(frame) }
        }
    }
}

/// Consume the outside tap so it cannot also activate a garden control.
struct V6CompanionOutsideTapLayer: View {
    let viewport: CGSize
    let preserved: [CGRect]
    let onDismiss: () -> Void
    var body: some View {
        Color.clear.frame(width: viewport.width, height: viewport.height)
            .contentShape(V6CompanionOutsideTapRegion(preserved: preserved), eoFill: true)
            .onTapGesture(perform: onDismiss)
            .accessibilityHidden(true)
    }
}
