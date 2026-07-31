import SwiftUI

struct LoadingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var isRevealed = false
    @State private var isOrbiting = false
    @State private var progress: CGFloat = 0.08

    var body: some View {
        ZStack {
            PaperBackground()

            loadingBackdrop

            VStack(spacing: 24) {
                Spacer()

                animatedMark

                VStack(spacing: 7) {
                    Text("探植记")
                        .font(.system(.largeTitle, design: .serif, weight: .black))
                        .foregroundStyle(PQColor.ink)
                    Text("PlantQuest")
                        .font(.system(.headline, design: .serif, weight: .semibold))
                        .tracking(2.4)
                        .foregroundStyle(PQColor.moss)
                }
                .opacity(isRevealed ? 1 : 0)
                .offset(y: reduceMotion || isRevealed ? 0 : 10)

                Spacer()

                loadingStatus
            }
            .padding(.horizontal, 34)
            .padding(.vertical, 30)
        }
        .task {
            beginAnimation()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("探植记正在加载")
        .accessibilityValue("正在准备校园调查")
    }

    private var animatedMark: some View {
        ZStack {
            Circle()
                .stroke(PQColor.forest.opacity(0.09), lineWidth: 1)
                .frame(width: 174, height: 174)

            Circle()
                .trim(from: 0.08, to: 0.40)
                .stroke(
                    AngularGradient(
                        colors: [
                            PQColor.commissionOrange,
                            PQColor.sunlight,
                            PQColor.sprout,
                            PQColor.commissionOrange
                        ],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 5, lineCap: .round)
                )
                .frame(width: 174, height: 174)
                .rotationEffect(.degrees(isOrbiting ? 360 : 0))

            PlantQuestLogoSymbol(size: 112, showsHalo: true)
                .scaleEffect(reduceMotion || isRevealed ? 1 : 0.86)
                .opacity(isRevealed ? 1 : 0)

            Image(systemName: "sparkle")
                .font(.headline.bold())
                .foregroundStyle(PQColor.sunlight)
                .offset(x: 74, y: -56)
                .scaleEffect(reduceMotion || isRevealed ? 1 : 0.5)
                .opacity(isRevealed ? 1 : 0)
        }
        .frame(width: 190, height: 190)
    }

    private var loadingStatus: some View {
        VStack(spacing: 11) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(PQColor.forest.opacity(0.10))

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [PQColor.moss, PQColor.sprout],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: proxy.size.width * progress)
                }
            }
            .frame(height: 7)

            HStack(spacing: 8) {
                Image(systemName: "leaf.fill")
                    .foregroundStyle(PQColor.moss)
                Text("正在准备校园调查…")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PQColor.mutedInk)
            }
        }
        .frame(maxWidth: 320)
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(
            PQColor.parchment.opacity(reduceTransparency ? 1 : 0.72),
            in: RoundedRectangle(cornerRadius: 20)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .stroke(PQColor.forest.opacity(0.08), lineWidth: 1)
        }
        .opacity(isRevealed ? 1 : 0)
    }

    private var loadingBackdrop: some View {
        ZStack {
            Image(systemName: "leaf.fill")
                .font(.system(size: 190, weight: .light))
                .foregroundStyle(PQColor.sprout.opacity(0.07))
                .rotationEffect(.degrees(-28))
                .offset(x: -132, y: -286)

            Image(systemName: "leaf.fill")
                .font(.system(size: 240, weight: .light))
                .foregroundStyle(PQColor.moss.opacity(0.05))
                .rotationEffect(.degrees(146))
                .offset(x: 154, y: 330)
        }
        .accessibilityHidden(true)
    }

    private func beginAnimation() {
        if reduceMotion {
            isRevealed = true
            progress = 0.88
            return
        }

        withAnimation(PQMotion.entrance) {
            isRevealed = true
        }
        withAnimation(.linear(duration: 1.15).repeatForever(autoreverses: false)) {
            isOrbiting = true
        }
        withAnimation(.smooth(duration: 1.05, extraBounce: 0)) {
            progress = 0.92
        }
    }
}

#Preview {
    LoadingView()
}
