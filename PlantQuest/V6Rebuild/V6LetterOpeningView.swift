import SwiftUI

/// The envelope opens in place, then the paper rises before the readable page appears.
struct V6LetterOpeningView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flapOpen = false
    @State private var paperRaised = false
    let onFinished: () -> Void

    var body: some View {
        GeometryReader { geometry in
            let width = min(244, geometry.size.width * 0.74, geometry.size.height * 0.85)
            VStack(spacing: 20) {
                envelope(width: width)
                    .padding(.top, width * 0.34)
                    .accessibilityHidden(true)
                Text("正在打开来信").font(.subheadline.bold())
                    .foregroundStyle(V6ProfileStyle.muted)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .task {
            if !reduceMotion {
                do {
                    try await Task.sleep(for: .milliseconds(50))
                    withAnimation(V6Motion.guidance(reduceMotion: false)) { flapOpen = true }
                    try await Task.sleep(for: .milliseconds(240))
                    withAnimation(V6Motion.guidance(reduceMotion: false)) { paperRaised = true }
                    try await Task.sleep(for: .milliseconds(280))
                } catch { return }
            }
            guard !Task.isCancelled else { return }
            withAnimation(V6Motion.guidance(reduceMotion: reduceMotion)) { onFinished() }
        }
        .accessibilityIdentifier("plant-letter-opening")
    }

    private func envelope(width: CGFloat) -> some View {
        let height = width * 0.58
        let fold = height * 0.58
        let rim = V6ProfileStyle.teal.opacity(0.28)
        return ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 15)
                .fill(V6ProfileStyle.mint)
                .overlay { RoundedRectangle(cornerRadius: 15).fill(V6ProfileStyle.ink.opacity(0.10)) }
                .frame(width: width, height: height)
                .shadow(color: .black.opacity(0.12), radius: 12, y: 5)

            RoundedRectangle(cornerRadius: 9)
                .fill(.white)
                .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(rim, lineWidth: 1) }
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 9) {
                        Image(systemName: "leaf.fill").font(.title3).foregroundStyle(V6ProfileStyle.teal)
                        ForEach(0..<3) { index in
                            Capsule().fill(rim)
                                .frame(width: width * (index == 2 ? 0.39 : 0.57), height: 3)
                        }
                    }.padding(16)
                }
                .frame(width: width * 0.84, height: height * 0.91)
                .offset(y: paperRaised ? -height * 0.65 : height * 0.06)

            Path { path in
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: width / 2, y: fold))
                path.addLine(to: CGPoint(x: width, y: 0))
                path.addLine(to: CGPoint(x: width, y: height))
                path.addLine(to: CGPoint(x: 0, y: height))
                path.closeSubpath()
            }
            .fill(V6ProfileStyle.mint)
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 15))
            .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(rim, lineWidth: 1) }

            Path { path in
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: width, y: 0))
                path.addLine(to: CGPoint(x: width / 2, y: fold))
                path.closeSubpath()
            }
            .fill(V6ProfileStyle.mint)
            .overlay {
                Path { path in
                    path.move(to: .zero)
                    path.addLine(to: CGPoint(x: width / 2, y: fold))
                    path.addLine(to: CGPoint(x: width, y: 0))
                }.stroke(rim, lineWidth: 1)
            }
            .frame(width: width, height: fold)
            .overlay(alignment: .bottom) {
                Image(systemName: "leaf.fill").font(.caption.bold()).foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(V6ProfileStyle.coral, in: Circle())
                    .offset(y: 7)
                    .opacity(flapOpen ? 0 : 1)
            }
            .scaleEffect(x: 1, y: flapOpen ? -0.98 : 1, anchor: .top)
            .zIndex(paperRaised ? -1 : 1)
        }
        .frame(width: width, height: height)
    }
}
