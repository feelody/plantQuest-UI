import SwiftUI
import UIKit

enum TracePattern: String, CaseIterable, Identifiable {
    case smoothArc
    case irregularBite
    case surfaceScrape
    case tornEdge

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smoothArc: "平滑弧形"
        case .irregularBite: "不规则啃食"
        case .surfaceScrape: "叶肉刮食"
        case .tornEdge: "撕裂折损"
        }
    }

    var clue: String {
        switch self {
        case .smoothArc: "连续、相对光滑的弧形缺口"
        case .irregularBite: "大小不一、方向变化明显的锯齿缺口"
        case .surfaceScrape: "叶肉变薄或半透明，叶脉可能保留"
        case .tornEdge: "边缘拉长、有纤维感或明显折痕"
        }
    }

    var symbol: String {
        switch self {
        case .smoothArc: "circle.bottomhalf.filled"
        case .irregularBite: "waveform.path"
        case .surfaceScrape: "scribble.variable"
        case .tornEdge: "bolt.fill"
        }
    }
}

struct TraceComparisonView: View {
    let photoPath: String?
    let onMatch: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedPattern: TracePattern = .smoothArc
    @State private var overlayOpacity = 0.72
    @State private var committedOverlayOffset: CGSize = .zero
    @GestureState private var dragTranslation: CGSize = .zero

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        PlantQuestPageIntro(
                            title: "痕迹叠层工作台",
                            subtitle: "移动轮廓并调整透明度，亲自比较哪一种痕迹最吻合。",
                            symbol: "square.3.layers.3d.top.filled",
                            accent: PQColor.sky,
                            kicker: "证据比较"
                        )

                        comparisonCanvas

                        patternPicker

                        VStack(alignment: .leading, spacing: PQSpacing.sm) {
                            HStack {
                                Label("叠层透明度", systemImage: "circle.lefthalf.filled")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Text("\(Int(overlayOpacity * 100))%")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(PQColor.mutedInk)
                            }
                            Slider(value: $overlayOpacity, in: 0.25...1)
                                .tint(PQColor.terracotta)
                        }
                        .paperCard()

                        HStack(alignment: .top, spacing: PQSpacing.sm) {
                            Image(systemName: "lightbulb.fill")
                                .foregroundStyle(PQColor.sunlight)
                            Text("轮廓只能帮助比较，不能单独证明答案。还要结合叶背、地面环境和对照叶。")
                                .font(.footnote)
                                .foregroundStyle(PQColor.mutedInk)
                        }

                        Button {
                            onMatch()
                            dismiss()
                        } label: {
                            Label("吻合并收集", systemImage: "checkmark.circle.fill")
                        }
                        .buttonStyle(PrimaryActionButtonStyle())
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(PQSpacing.md)
                    .padding(.bottom, PQSpacing.xl)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("返回") {
                        dismiss()
                    }
                }
            }
        }
    }

    private var comparisonCanvas: some View {
        GeometryReader { proxy in
            let displayedOffset = boundedOverlayOffset(
                committedOverlayOffset + dragTranslation,
                in: proxy.size
            )

            ZStack {
                tracePhoto

                TraceContourShape(pattern: selectedPattern)
                    .stroke(
                        PQColor.sunlight.opacity(overlayOpacity),
                        style: StrokeStyle(
                            lineWidth: 8,
                            lineCap: .round,
                            lineJoin: .round,
                            dash: selectedPattern == .surfaceScrape ? [10, 8] : []
                        )
                    )
                    .frame(width: proxy.size.width * 0.54, height: proxy.size.height * 0.46)
                    .offset(displayedOffset)
                    .shadow(color: .black.opacity(0.22), radius: 3)
                    .contentShape(Rectangle())
                    .gesture(overlayDragGesture(in: proxy.size))

                VStack {
                    HStack {
                        Label("拖动轮廓对齐", systemImage: "hand.draw.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(.black.opacity(0.42), in: Capsule())
                        Spacer()
                    }
                    Spacer()
                }
                .padding(14)
            }
            .onChange(of: proxy.size) { _, newSize in
                committedOverlayOffset = boundedOverlayOffset(
                    committedOverlayOffset,
                    in: newSize
                )
            }
        }
        .frame(height: 370)
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .overlay {
            RoundedRectangle(cornerRadius: 28)
                .stroke(Color.white.opacity(0.7), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.15), radius: 18, y: 9)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("叶缘照片与\(selectedPattern.title)轮廓叠层")
    }

    @ViewBuilder
    private var tracePhoto: some View {
        if
            let photoPath,
            let image = UIImage(contentsOfFile: photoPath)
        {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.12, green: 0.25, blue: 0.10),
                        Color(red: 0.42, green: 0.58, blue: 0.28)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(systemName: "leaf.fill")
                    .font(.system(size: 230))
                    .foregroundStyle(.white.opacity(0.56))
                    .rotationEffect(.degrees(-18))
            }
        }
    }

    private var patternPicker: some View {
        VStack(alignment: .leading, spacing: PQSpacing.sm) {
            Text("选择痕迹类型")
                .font(.headline)
                .foregroundStyle(PQColor.ink)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: PQSpacing.sm) {
                    ForEach(TracePattern.allCases) { pattern in
                        Button {
                            selectPattern(pattern)
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                Image(systemName: pattern.symbol)
                                    .font(.title3)
                                Text(pattern.title)
                                    .font(.subheadline.weight(.semibold))
                                Text(pattern.clue)
                                    .font(.caption2)
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(2)
                            }
                            .foregroundStyle(
                                selectedPattern == pattern ? Color.white : PQColor.ink
                            )
                            .frame(width: 142, height: 112, alignment: .topLeading)
                            .padding(13)
                            .background(
                                selectedPattern == pattern ? PQColor.forestSolid : PQColor.parchment.opacity(0.88),
                                in: RoundedRectangle(cornerRadius: 19)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(
                            selectedPattern == pattern ? .isSelected : []
                        )
                    }
                }
            }
        }
    }

    private func selectPattern(_ pattern: TracePattern) {
        guard pattern != selectedPattern else { return }

        if reduceMotion {
            selectedPattern = pattern
            committedOverlayOffset = .zero
        } else {
            withAnimation(.easeInOut(duration: 0.2)) {
                selectedPattern = pattern
                committedOverlayOffset = .zero
            }
        }

        HapticFeedback.selection()
    }

    private func overlayDragGesture(in canvasSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .local)
            .updating($dragTranslation) { value, translation, transaction in
                transaction.animation = nil
                translation = value.translation
            }
            .onEnded { value in
                committedOverlayOffset = boundedOverlayOffset(
                    committedOverlayOffset + value.translation,
                    in: canvasSize
                )
            }
    }

    private func boundedOverlayOffset(_ offset: CGSize, in canvasSize: CGSize) -> CGSize {
        let overlaySize = CGSize(
            width: canvasSize.width * 0.54,
            height: canvasSize.height * 0.46
        )
        let canvasInset: CGFloat = 12
        let horizontalLimit = max(
            0,
            (canvasSize.width - overlaySize.width) / 2 - canvasInset
        )
        let verticalLimit = max(
            0,
            (canvasSize.height - overlaySize.height) / 2 - canvasInset
        )

        return CGSize(
            width: min(max(offset.width, -horizontalLimit), horizontalLimit),
            height: min(max(offset.height, -verticalLimit), verticalLimit)
        )
    }
}

private func + (lhs: CGSize, rhs: CGSize) -> CGSize {
    CGSize(width: lhs.width + rhs.width, height: lhs.height + rhs.height)
}

private struct TraceContourShape: Shape {
    let pattern: TracePattern

    func path(in rect: CGRect) -> Path {
        var path = Path()

        switch pattern {
        case .smoothArc:
            path.move(to: CGPoint(x: rect.minX, y: rect.midY * 0.9))
            path.addCurve(
                to: CGPoint(x: rect.maxX, y: rect.midY * 1.05),
                control1: CGPoint(x: rect.width * 0.28, y: rect.maxY * 0.02),
                control2: CGPoint(x: rect.width * 0.72, y: rect.maxY * 0.04)
            )
        case .irregularBite:
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            let points = [
                CGPoint(x: 0.15, y: 0.28),
                CGPoint(x: 0.28, y: 0.68),
                CGPoint(x: 0.43, y: 0.18),
                CGPoint(x: 0.58, y: 0.62),
                CGPoint(x: 0.74, y: 0.24),
                CGPoint(x: 0.88, y: 0.54),
                CGPoint(x: 1, y: 0.46)
            ]
            for point in points {
                path.addLine(
                    to: CGPoint(
                        x: rect.minX + rect.width * point.x,
                        y: rect.minY + rect.height * point.y
                    )
                )
            }
        case .surfaceScrape:
            path.addEllipse(in: rect.insetBy(dx: rect.width * 0.1, dy: rect.height * 0.18))
            path.move(to: CGPoint(x: rect.width * 0.2, y: rect.midY))
            path.addCurve(
                to: CGPoint(x: rect.width * 0.8, y: rect.midY),
                control1: CGPoint(x: rect.width * 0.35, y: rect.height * 0.2),
                control2: CGPoint(x: rect.width * 0.65, y: rect.height * 0.8)
            )
        case .tornEdge:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.width * 0.35, y: rect.height * 0.42))
            path.addLine(to: CGPoint(x: rect.width * 0.48, y: rect.height * 0.18))
            path.addLine(to: CGPoint(x: rect.width * 0.7, y: rect.height * 0.76))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        }

        return path
    }
}
