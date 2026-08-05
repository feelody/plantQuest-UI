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
        case .smoothArc: "连续弧形缺口"
        case .irregularBite: "不规则啃痕"
        case .surfaceScrape: "叶肉刮食"
        case .tornEdge: "撕裂折损"
        }
    }

    var clue: String {
        switch self {
        case .smoothArc: "数个圆弧状缺口，边缘较平滑"
        case .irregularBite: "缺口大小不一，方向变化明显"
        case .surfaceScrape: "叶肉变薄或半透明，叶脉仍保留"
        case .tornEdge: "尖锐裂口，常伴随拉长或折痕"
        }
    }

    var symbol: String {
        switch self {
        case .smoothArc: "circle.grid.cross.down.filled"
        case .irregularBite: "waveform.path"
        case .surfaceScrape: "scribble.variable"
        case .tornEdge: "bolt.fill"
        }
    }

    var observationText: String {
        "叶缘呈\(title)，\(clue)。"
    }
}

enum TraceOverlayTransformPolicy {
    static let minimumScale: CGFloat = 0.45
    static let maximumScale: CGFloat = 2.4
    static let minimumStretch: CGFloat = 0.55
    static let maximumStretch: CGFloat = 1.8

    static func clampedScale(_ scale: CGFloat) -> CGFloat {
        min(max(scale, minimumScale), maximumScale)
    }

    static func clampedStretch(_ stretch: CGFloat) -> CGFloat {
        min(max(stretch, minimumStretch), maximumStretch)
    }

    static func boundedOffset(
        _ offset: CGSize,
        in canvasSize: CGSize
    ) -> CGSize {
        let horizontalLimit = max(canvasSize.width * 0.48, 1)
        let verticalLimit = max(canvasSize.height * 0.48, 1)
        return CGSize(
            width: min(max(offset.width, -horizontalLimit), horizontalLimit),
            height: min(max(offset.height, -verticalLimit), verticalLimit)
        )
    }

    static func defaultOffset(in canvasSize: CGSize) -> CGSize {
        CGSize(
            width: canvasSize.width * 0.17,
            height: -canvasSize.height * 0.23
        )
    }
}

enum TraceContourHitPolicy {
    static let interactionLineWidth: CGFloat = 28

    static func path(for pattern: TracePattern, in rect: CGRect) -> Path {
        TraceContourShape(pattern: pattern)
            .path(in: rect)
            .strokedPath(
                StrokeStyle(
                    lineWidth: interactionLineWidth,
                    lineCap: .round,
                    lineJoin: .round
                )
            )
    }

    static func contains(
        _ point: CGPoint,
        pattern: TracePattern,
        in rect: CGRect
    ) -> Bool {
        path(for: pattern, in: rect).contains(point)
    }
}

struct TraceComparisonView: View {
    let photoPath: String?
    let onMatch: (TracePattern) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedPattern: TracePattern = .smoothArc
    @State private var overlayOpacity: CGFloat = 0.82
    @State private var committedOffset: CGSize = .zero
    @State private var committedScale: CGFloat = 1
    @State private var horizontalStretch: CGFloat = 1
    @State private var verticalStretch: CGFloat = 1
    @State private var committedRotation = Angle.degrees(18)
    @GestureState private var dragTranslation: CGSize = .zero
    @GestureState private var liveMagnification: CGFloat = 1
    @GestureState private var liveRotation = Angle.zero

    var body: some View {
        ZStack {
            PaperBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    traceHeader

                    VStack(alignment: .leading, spacing: 5) {
                        SectionEyebrow(text: "证据比较")
                        Text("沿着叶缘找缺口")
                            .font(.system(.largeTitle, design: .serif, weight: .bold))
                            .foregroundStyle(PQColor.ink)
                        Text("选择一种轮廓，把黄线移到叶片边缘。能对上哪一种，再结合其他证据判断。")
                            .font(.subheadline)
                            .foregroundStyle(PQColor.mutedInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }


                    InquiryProcessStrip(
                        currentStep: 2,
                        labels: ["找缺口", "说特征", "叠线比较", "留下记录"]
                    )

                    comparisonCanvas
                    patternPicker
                    adjustmentControls
                }
                .frame(maxWidth: PQLayout.contentMaxWidth)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, PQLayout.screenPadding)
                .padding(.top, PQSpacing.sm)
                .padding(.bottom, PQLayout.controlHeight + PQSpacing.xl)
            }
            .scrollIndicators(.hidden)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Divider()
                    .overlay(PQColor.forest.opacity(0.10))

                Button {
                    onMatch(selectedPattern)
                    dismiss()
                } label: {
                    Label("记录我的观察", systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(PrimaryActionButtonStyle())
                .padding(.horizontal, PQLayout.screenPadding)
                .padding(.top, PQSpacing.sm)
                .padding(.bottom, 8)
            }
            .background(.regularMaterial)
        }
    }

    private var traceHeader: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.headline.bold())
                    .foregroundStyle(PQColor.forest)
                    .frame(width: 44, height: 44)
                    .background(PQColor.parchment, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回现场调查")

            VStack(alignment: .leading, spacing: 2) {
                Text("叶缘痕迹")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text("单指移动 · 双指缩放旋转 · 滑杆拉伸")
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
            }

            Spacer()

            Button {
                resetTransform()
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.subheadline.bold())
                    .foregroundStyle(PQColor.forest)
                    .frame(width: 44, height: 44)
                    .background(PQColor.sproutSurface, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("重置轮廓")
        }
    }

    private var comparisonCanvas: some View {
        GeometryReader { proxy in
            let canvasSize = proxy.size
            let defaultOffset = TraceOverlayTransformPolicy.defaultOffset(in: canvasSize)
            let displayedOffset = TraceOverlayTransformPolicy.boundedOffset(
                defaultOffset + committedOffset + dragTranslation,
                in: canvasSize
            )
            let displayedScale = TraceOverlayTransformPolicy.clampedScale(
                committedScale * liveMagnification
            )
            let displayedRotation = Angle.degrees(
                committedRotation.degrees + liveRotation.degrees
            )

            ZStack {
                tracePhoto
                    .frame(width: canvasSize.width, height: canvasSize.height)
                    .clipped()

                LinearGradient(
                    colors: [.black.opacity(0.18), .clear, .black.opacity(0.08)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)

                contourOverlay
                    .frame(
                        width: canvasSize.width * 0.56,
                        height: canvasSize.height * 0.30
                    )
                    .scaleEffect(
                        x: displayedScale * horizontalStretch,
                        y: displayedScale * verticalStretch
                    )
                    .rotationEffect(displayedRotation)
                    .offset(displayedOffset)
                    .contentShape(
                        TraceContourHitShape(pattern: selectedPattern)
                    )
                    .gesture(overlayDragGesture(in: canvasSize))

                VStack {
                    HStack {
                        Label("拖动黄线到缺口处", systemImage: "hand.draw.fill")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(.black.opacity(0.48), in: Capsule())
                        Spacer()
                    }

                    Spacer()

                    HStack {
                        Spacer()
                        HStack(spacing: 6) {
                            transformButton(
                                symbol: "rotate.left",
                                accessibilityLabel: "向左旋转轮廓"
                            ) {
                                rotateOverlay(by: -15)
                            }
                            transformButton(
                                symbol: "scope",
                                accessibilityLabel: "重置轮廓位置"
                            ) {
                                resetTransform()
                            }
                            transformButton(
                                symbol: "rotate.right",
                                accessibilityLabel: "向右旋转轮廓"
                            ) {
                                rotateOverlay(by: 15)
                            }
                        }
                    }
                }
                .padding(13)
            }
            .contentShape(Rectangle())
            .simultaneousGesture(overlayMagnificationGesture)
            .simultaneousGesture(overlayRotationGesture)
            .onChange(of: canvasSize) { _, newSize in
                committedOffset = TraceOverlayTransformPolicy.boundedOffset(
                    committedOffset,
                    in: newSize
                )
            }
        }
        .frame(height: 330)
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .overlay {
            RoundedRectangle(cornerRadius: 26)
                .stroke(Color.white.opacity(0.74), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.16), radius: 18, y: 9)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("叶片照片与\(selectedPattern.title)轮廓")
    }

    private var contourOverlay: some View {
        ZStack {
            TraceContourShape(pattern: selectedPattern)
                .stroke(
                    Color.black.opacity(Double(overlayOpacity * 0.48)),
                    style: contourStroke(lineWidth: 12)
                )

            TraceContourShape(pattern: selectedPattern)
                .stroke(
                    PQColor.sunlight.opacity(Double(overlayOpacity)),
                    style: contourStroke(lineWidth: 7)
                )
                .shadow(color: .black.opacity(0.24), radius: 3)
        }
    }

    private func contourStroke(lineWidth: CGFloat) -> StrokeStyle {
        StrokeStyle(
            lineWidth: lineWidth,
            lineCap: .round,
            lineJoin: .round,
            dash: selectedPattern == .surfaceScrape ? [11, 8] : []
        )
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
                    .font(.system(size: 210))
                    .foregroundStyle(.white.opacity(0.50))
                    .rotationEffect(.degrees(-18))
            }
        }
    }

    private var patternPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("选择要比较的轮廓")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Spacer()
                Text("\(TracePattern.allCases.count) 种")
                    .font(.caption.bold().monospacedDigit())
                    .foregroundStyle(PQColor.moss)
            }

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                spacing: 10
            ) {
                ForEach(TracePattern.allCases) { pattern in
                    patternButton(pattern)
                }
            }


            Label(selectedPattern.observationText, systemImage: "pencil.and.list.clipboard")
                .font(.caption)
                .foregroundStyle(PQColor.forest)
                .fixedSize(horizontal: false, vertical: true)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PQColor.sprout.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private func patternButton(_ pattern: TracePattern) -> some View {
        let isSelected = selectedPattern == pattern

        return Button {
            selectPattern(pattern)
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Image(systemName: pattern.symbol)
                        .font(.headline)
                    Spacer(minLength: 4)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.subheadline)
                    }
                }
                Text(pattern.title)
                    .font(.subheadline.bold())
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(pattern.clue)
                    .font(.caption2)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            .foregroundStyle(isSelected ? Color.white : PQColor.ink)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .padding(12)
            .background(
                isSelected ? PQColor.forestSolid : PQColor.parchment,
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(
                        isSelected ? PQColor.sunlight.opacity(0.68) : PQColor.forest.opacity(0.12),
                        lineWidth: isSelected ? 1.4 : 1
                    )
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var adjustmentControls: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .firstTextBaseline) {
                Text("调整轮廓")
                    .font(.subheadline.bold())
                    .foregroundStyle(PQColor.ink)
                Spacer()
                Text("可随时重置")
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
            }

            traceSlider(
                title: "透明度",
                symbol: "circle.lefthalf.filled",
                value: $overlayOpacity,
                range: 0.30...1,
                displayValue: "\(Int(overlayOpacity * 100))%"
            )
            traceSlider(
                title: "横向拉伸",
                symbol: "arrow.left.and.right",
                value: $horizontalStretch,
                range: TraceOverlayTransformPolicy.minimumStretch...TraceOverlayTransformPolicy.maximumStretch,
                displayValue: String(format: "%.1f×", horizontalStretch)
            )
            traceSlider(
                title: "纵向拉伸",
                symbol: "arrow.up.and.down",
                value: $verticalStretch,
                range: TraceOverlayTransformPolicy.minimumStretch...TraceOverlayTransformPolicy.maximumStretch,
                displayValue: String(format: "%.1f×", verticalStretch)
            )
        }
        .paperCard(padding: 14)
    }

    private func traceSlider(
        title: String,
        symbol: String,
        value: Binding<CGFloat>,
        range: ClosedRange<CGFloat>,
        displayValue: String
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(PQColor.terracotta)
                .frame(width: 20)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(PQColor.ink)
                .frame(width: 68, alignment: .leading)
            Slider(value: value, in: range)
                .tint(PQColor.terracotta)
            Text(displayValue)
                .font(.caption.monospacedDigit())
                .foregroundStyle(PQColor.mutedInk)
                .frame(width: 42, alignment: .trailing)
        }
    }

    private func transformButton(
        symbol: String,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.caption.bold())
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(.black.opacity(0.48), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }

    private func selectPattern(_ pattern: TracePattern) {
        guard pattern != selectedPattern else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.24)) {
            selectedPattern = pattern
            resetTransform()
        }
        HapticFeedback.selection()
    }

    private func resetTransform() {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.26)) {
            committedOffset = .zero
            committedScale = 1
            horizontalStretch = 1
            verticalStretch = 1
            committedRotation = .degrees(18)
        }
    }

    private func rotateOverlay(by degrees: Double) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.18)) {
            committedRotation = .degrees(committedRotation.degrees + degrees)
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
                let defaultOffset = TraceOverlayTransformPolicy.defaultOffset(in: canvasSize)
                let absoluteOffset = TraceOverlayTransformPolicy.boundedOffset(
                    defaultOffset + committedOffset + value.translation,
                    in: canvasSize
                )
                committedOffset = absoluteOffset - defaultOffset
            }
    }

    private var overlayMagnificationGesture: some Gesture {
        MagnificationGesture(minimumScaleDelta: 0.01)
            .updating($liveMagnification) { value, magnification, transaction in
                transaction.animation = nil
                magnification = value
            }
            .onEnded { value in
                committedScale = TraceOverlayTransformPolicy.clampedScale(
                    committedScale * value
                )
            }
    }

    private var overlayRotationGesture: some Gesture {
        RotationGesture(minimumAngleDelta: .degrees(0.5))
            .updating($liveRotation) { value, rotation, transaction in
                transaction.animation = nil
                rotation = value
            }
            .onEnded { value in
                committedRotation = .degrees(
                    committedRotation.degrees + value.degrees
                )
            }
    }
}

private func + (lhs: CGSize, rhs: CGSize) -> CGSize {
    CGSize(width: lhs.width + rhs.width, height: lhs.height + rhs.height)
}

private func - (lhs: CGSize, rhs: CGSize) -> CGSize {
    CGSize(width: lhs.width - rhs.width, height: lhs.height - rhs.height)
}

private struct TraceContourShape: Shape {
    let pattern: TracePattern

    func path(in rect: CGRect) -> Path {
        var path = Path()

        switch pattern {
        case .smoothArc:
            path.move(to: point(0.02, 0.22, in: rect))
            path.addLine(to: point(0.13, 0.22, in: rect))
            path.addCurve(
                to: point(0.36, 0.22, in: rect),
                control1: point(0.15, 0.86, in: rect),
                control2: point(0.34, 0.86, in: rect)
            )
            path.addLine(to: point(0.43, 0.22, in: rect))
            path.addCurve(
                to: point(0.63, 0.22, in: rect),
                control1: point(0.45, 0.72, in: rect),
                control2: point(0.61, 0.72, in: rect)
            )
            path.addLine(to: point(0.70, 0.22, in: rect))
            path.addCurve(
                to: point(0.89, 0.22, in: rect),
                control1: point(0.72, 0.66, in: rect),
                control2: point(0.87, 0.66, in: rect)
            )
            path.addLine(to: point(0.98, 0.22, in: rect))

        case .irregularBite:
            path.move(to: point(0.02, 0.24, in: rect))
            path.addLine(to: point(0.14, 0.24, in: rect))
            path.addCurve(
                to: point(0.29, 0.30, in: rect),
                control1: point(0.17, 0.50, in: rect),
                control2: point(0.22, 0.82, in: rect)
            )
            path.addLine(to: point(0.40, 0.20, in: rect))
            path.addCurve(
                to: point(0.58, 0.27, in: rect),
                control1: point(0.43, 0.92, in: rect),
                control2: point(0.55, 0.70, in: rect)
            )
            path.addLine(to: point(0.68, 0.19, in: rect))
            path.addCurve(
                to: point(0.84, 0.27, in: rect),
                control1: point(0.71, 0.58, in: rect),
                control2: point(0.78, 0.78, in: rect)
            )
            path.addLine(to: point(0.98, 0.21, in: rect))

        case .surfaceScrape:
            path.move(to: point(0.12, 0.46, in: rect))
            path.addCurve(
                to: point(0.86, 0.47, in: rect),
                control1: point(0.30, 0.05, in: rect),
                control2: point(0.68, 0.10, in: rect)
            )
            path.addCurve(
                to: point(0.12, 0.46, in: rect),
                control1: point(0.68, 0.92, in: rect),
                control2: point(0.30, 0.88, in: rect)
            )
            path.move(to: point(0.28, 0.46, in: rect))
            path.addCurve(
                to: point(0.72, 0.46, in: rect),
                control1: point(0.40, 0.30, in: rect),
                control2: point(0.60, 0.62, in: rect)
            )

        case .tornEdge:
            path.move(to: point(0.02, 0.24, in: rect))
            path.addLine(to: point(0.28, 0.24, in: rect))
            path.addLine(to: point(0.47, 0.88, in: rect))
            path.addLine(to: point(0.55, 0.28, in: rect))
            path.addLine(to: point(0.72, 0.58, in: rect))
            path.addLine(to: point(0.78, 0.22, in: rect))
            path.addLine(to: point(0.98, 0.22, in: rect))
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

/// Keeps the tracing gesture forgiving enough for a finger while preventing
/// taps and drags in the empty middle of the overlay's bounding rectangle.
private struct TraceContourHitShape: Shape {
    let pattern: TracePattern

    func path(in rect: CGRect) -> Path {
        TraceContourHitPolicy.path(for: pattern, in: rect)
    }
}
