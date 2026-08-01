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
                            title: "比一比叶缘痕迹",
                            subtitle: "先选一种轮廓，再把黄色线拖到叶片缺口旁比较。",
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
            ) + defaultOverlayOffset(in: proxy.size)

            ZStack {
                tracePhoto

                TraceContourShape(pattern: selectedPattern)
                    .stroke(
                        Color.black.opacity(overlayOpacity * 0.42),
                        style: StrokeStyle(
                            lineWidth: 13,
                            lineCap: .round,
                            lineJoin: .round,
                            dash: selectedPattern == .surfaceScrape ? [12, 9] : []
                        )
                    )
                    .frame(width: proxy.size.width * 0.60, height: proxy.size.height * 0.70)
                    .offset(displayedOffset)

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
                    .frame(width: proxy.size.width * 0.60, height: proxy.size.height * 0.70)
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
                        Button {
                            withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) {
                                committedOverlayOffset = .zero
                            }
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(.black.opacity(0.42), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("重置轮廓位置")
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

            LazyVGrid(
                columns: [GridItem(.flexible()), GridItem(.flexible())],
                spacing: PQSpacing.sm
            ) {
                ForEach(TracePattern.allCases) { pattern in
                    Button {
                        selectPattern(pattern)
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: pattern.symbol)
                                .font(.title3)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(pattern.title)
                                    .font(.subheadline.weight(.semibold))
                                Text(pattern.clue)
                                    .font(.caption2)
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(3)
                            }
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(
                            selectedPattern == pattern ? Color.white : PQColor.ink
                        )
                        .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
                        .padding(12)
                        .background(
                            selectedPattern == pattern
                                ? PQColor.forestSolid
                                : PQColor.parchment.opacity(0.88),
                            in: RoundedRectangle(cornerRadius: 18)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 18)
                                .stroke(
                                    selectedPattern == pattern
                                        ? Color.white.opacity(0.32)
                                        : PQColor.forest.opacity(0.10),
                                    lineWidth: 1
                                )
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedPattern == pattern ? .isSelected : [])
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
            width: canvasSize.width * 0.60,
            height: canvasSize.height * 0.70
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

    private func defaultOverlayOffset(in canvasSize: CGSize) -> CGSize {
        CGSize(
            width: canvasSize.width * 0.16,
            height: -canvasSize.height * 0.10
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
            path.move(to: point(0.05, 0.08, in: rect))
            path.addCurve(
                to: point(0.28, 0.20, in: rect),
                control1: point(0.11, 0.26, in: rect),
                control2: point(0.22, 0.02, in: rect)
            )
            path.addCurve(
                to: point(0.50, 0.38, in: rect),
                control1: point(0.33, 0.38, in: rect),
                control2: point(0.43, 0.15, in: rect)
            )
            path.addCurve(
                to: point(0.70, 0.59, in: rect),
                control1: point(0.53, 0.57, in: rect),
                control2: point(0.65, 0.34, in: rect)
            )
            path.addCurve(
                to: point(0.95, 0.86, in: rect),
                control1: point(0.74, 0.78, in: rect),
                control2: point(0.88, 0.65, in: rect)
            )
        case .irregularBite:
            path.move(to: point(0.04, 0.10, in: rect))
            let points = [
                CGPoint(x: 0.18, y: 0.10),
                CGPoint(x: 0.22, y: 0.31),
                CGPoint(x: 0.39, y: 0.22),
                CGPoint(x: 0.43, y: 0.48),
                CGPoint(x: 0.61, y: 0.43),
                CGPoint(x: 0.64, y: 0.68),
                CGPoint(x: 0.82, y: 0.66),
                CGPoint(x: 0.96, y: 0.88)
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
            path.addEllipse(
                in: CGRect(
                    x: rect.width * 0.20,
                    y: rect.height * 0.20,
                    width: rect.width * 0.55,
                    height: rect.height * 0.44
                )
            )
            path.move(to: point(0.25, 0.42, in: rect))
            path.addCurve(
                to: point(0.70, 0.45, in: rect),
                control1: point(0.38, 0.20, in: rect),
                control2: point(0.57, 0.68, in: rect)
            )
        case .tornEdge:
            path.move(to: point(0.06, 0.10, in: rect))
            path.addLine(to: point(0.30, 0.25, in: rect))
            path.addLine(to: point(0.46, 0.21, in: rect))
            path.addLine(to: point(0.52, 0.57, in: rect))
            path.addLine(to: point(0.72, 0.62, in: rect))
            path.addLine(to: point(0.94, 0.88, in: rect))
        }

        return path
    }

    private func point(_ x: CGFloat, _ y: CGFloat, in rect: CGRect) -> CGPoint {
        CGPoint(
            x: rect.minX + rect.width * x,
            y: rect.minY + rect.height * y
        )
    }
}
