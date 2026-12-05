import CoreGraphics
import SwiftUI
import UIKit

nonisolated enum V6PhotoCropGeometry {
    static func rect(from original: CGRect, translation: CGSize, corner: Int?, in size: CGSize) -> CGRect {
        guard size.width > 0, size.height > 0 else { return original }
        let dx = translation.width / size.width, dy = translation.height / size.height
        func clamp(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat { min(max(value, lower), upper) }
        guard let corner else {
            return CGRect(x: clamp(original.minX + dx, 0, 1 - original.width),
                          y: clamp(original.minY + dy, 0, 1 - original.height),
                          width: original.width, height: original.height)
        }
        let left = corner.isMultiple(of: 2) ? clamp(original.minX + dx, 0, original.maxX - 0.25) : original.minX
        let right = corner.isMultiple(of: 2) ? original.maxX : clamp(original.maxX + dx, original.minX + 0.25, 1)
        let top = corner < 2 ? clamp(original.minY + dy, 0, original.maxY - 0.25) : original.minY
        let bottom = corner < 2 ? original.maxY : clamp(original.maxY + dy, original.minY + 0.25, 1)
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }
}

/// The photo stays still while the small overlay owns live gesture state.
/// Only the final normalized crop is published back to the exploration flow.
struct V6PhotoCropView: View {
    let image: UIImage?
    @Binding var crop: CGRect
    var onSelectSubject: ((CGPoint) -> Void)?
    var onEditingChanged: (Bool) -> Void = { _ in }

    var body: some View {
        GeometryReader { geometry in
            let aspect = image.map { $0.size.width / max(1, $0.size.height) } ?? 1
            let width = min(geometry.size.width, geometry.size.height * aspect)
            let size = CGSize(width: width, height: width / aspect)
            ZStack(alignment: .topLeading) {
                if let image { V6CropPreviewImage(image: image, size: size) }
                V6CropOverlay(crop: $crop, size: size, onEditingChanged: onEditingChanged)
            }
            .frame(width: size.width, height: size.height)
            .coordinateSpace(name: "v6-photo-crop")
            .simultaneousGesture(SpatialTapGesture().onEnded { value in
                guard size.width > 0, size.height > 0 else { return }
                onSelectSubject?(CGPoint(x: value.location.x / size.width, y: value.location.y / size.height))
            })
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
    }
}

private struct V6CropPreviewImage: View {
    @Environment(\.displayScale) private var displayScale
    let image: UIImage
    let size: CGSize
    @State private var prepared: UIImage?
    @State private var preparedKey: PreviewKey?

    private struct PreviewKey: Hashable {
        let image: ObjectIdentifier
        let width: Int
        let height: Int
    }

    var body: some View {
        let scale = min(displayScale, 2048 / max(1, max(size.width, size.height)))
        let pixels = CGSize(width: max(1, size.width * scale), height: max(1, size.height * scale))
        let key = PreviewKey(image: ObjectIdentifier(image), width: Int(pixels.width.rounded(.up)), height: Int(pixels.height.rounded(.up)))
        Group {
            if preparedKey == key, let prepared {
                Image(uiImage: prepared).resizable().scaledToFit()
            } else {
                Color.black.opacity(0.04).overlay { ProgressView() }
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
        .task(id: key) {
            let thumbnail = await image.byPreparingThumbnail(ofSize: pixels)
            guard !Task.isCancelled else { return }
            prepared = thumbnail ?? image
            preparedKey = key
        }
    }
}

private struct V6CropOverlay: View {
    @Binding var crop: CGRect
    let size: CGSize
    let onEditingChanged: (Bool) -> Void
    @State private var draft: CGRect?
    @State private var dragStart: CGRect?
    @GestureState private var gestureActive = false
    private let yellow = Color(red: 1, green: 201 / 255, blue: 71 / 255)

    var body: some View {
        let selection = draft ?? crop
        let rectangle = CGRect(x: selection.minX * size.width, y: selection.minY * size.height,
                               width: selection.width * size.width, height: selection.height * size.height)
        ZStack(alignment: .topLeading) {
            Path { path in
                path.addRect(CGRect(origin: .zero, size: size))
                path.addRoundedRect(in: rectangle, cornerSize: CGSize(width: 18, height: 18))
            }
            .fill(.black.opacity(0.32), style: FillStyle(eoFill: true))
            .allowsHitTesting(false)
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(yellow, lineWidth: 3)
                .frame(width: rectangle.width, height: rectangle.height)
                .contentShape(Rectangle())
                .gesture(drag(corner: nil))
                .overlay {
                    ForEach(0..<4) { corner in
                        Circle().fill(.white).frame(width: 14, height: 14)
                            .overlay { Circle().stroke(yellow, lineWidth: 2) }
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                            .position(x: corner.isMultiple(of: 2) ? 0 : rectangle.width,
                                      y: corner < 2 ? 0 : rectangle.height)
                            .highPriorityGesture(drag(corner: corner))
                    }
                }
                .position(x: rectangle.midX, y: rectangle.midY)
        }
        .frame(width: size.width, height: size.height)
        .transaction { $0.animation = nil; $0.disablesAnimations = true }
        .onChange(of: gestureActive) { _, active in if !active { finishDrag() } }
        .onDisappear { finishDrag() }
    }

    private func drag(corner: Int?) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("v6-photo-crop"))
            .updating($gestureActive) { _, active, _ in active = true }
            .onChanged { value in update(translation: value.translation, corner: corner) }
            .onEnded { value in
                guard dragStart != nil else { return }
                update(translation: value.translation, corner: corner)
                finishDrag()
            }
    }

    private func update(translation: CGSize, corner: Int?) {
        if dragStart == nil { dragStart = crop; onEditingChanged(true) }
        guard let dragStart else { return }
        draft = V6PhotoCropGeometry.rect(from: dragStart, translation: translation, corner: corner, in: size)
    }

    private func finishDrag() {
        guard let draft else { return }
        crop = draft
        self.draft = nil
        dragStart = nil
        onEditingChanged(false)
    }
}
