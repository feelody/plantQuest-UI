import SwiftUI

/// One fixed-date frame is shared by live TimelineView and offscreen QA.
/// Existing ground and plant art stay in the garden, not in the effect bitmap.
struct V6CareEffectsFrame: View {
    enum Plane { case underPlant, abovePlant }
    let playbacks: [V6CarePlayback]
    let objects: [V6GardenObject]
    let size: CGSize
    let date: Date
    let plane: Plane

    var body: some View {
        Canvas { context, _ in
            let factor = V6GardenProjection.scale(in: size) * 48 / 72
            let samples = playbacks.compactMap { playback -> (V6CarePlayback, CGPoint, V6CareMotion.Frame)? in
                guard let plant = objects.first(where: { $0.id == playback.plantID }) else { return nil }
                return (playback, V6GardenProjection.point(for: plant, in: size),
                        V6CareMotion.frame(playback.kind, at: date.timeIntervalSince(playback.startedAt), reduceMotion: playback.reduceMotion))
            }
            if plane == .underPlant {
                for (_, root, frame) in samples {
                    draw("V6Care17Wet", rect: CGRect(x: -47, y: -12, width: 62, height: 17),
                         opacity: frame.wetOpacity / 0.18, root: root, factor: factor, in: context)
                    draw("V6Care17Highlight", rect: CGRect(x: -21, y: -12, width: 43, height: 16),
                         opacity: frame.highlightOpacity, root: root, factor: factor, in: context)
                }
            } else {
                for (playback, root, frame) in samples {
                    draw(playback.kind == .water ? "V6Care17Ripple" : "V6Care17Nutrients",
                         rect: CGRect(x: -51, y: -10, width: 44, height: 13),
                         opacity: frame.rippleOpacity / (playback.kind == .water ? 0.7 : 0.45),
                         root: root, factor: factor, in: context)
                }
                for (_, root, frame) in samples {
                    for particle in frame.particles {
                        draw(particle.asset, rect: CGRect(origin: particle.offset, size: particle.size),
                             opacity: particle.opacity, root: root, factor: factor, in: context)
                    }
                }
                for (playback, root, frame) in samples where frame.toolOpacity > 0 {
                    var tool = context
                    tool.opacity = frame.toolOpacity
                    tool.translateBy(x: root.x, y: root.y)
                    tool.scaleBy(x: factor, y: factor)
                    // Preserve Figma's center pivot and translate-then-rotate
                    // order. Static image crop is inside this moving wrapper.
                    if playback.kind == .water {
                        tool.translateBy(x: 65 + 76 - 276 + frame.toolOffset.x,
                                         y: 47 + 53.5 - 197 + frame.toolOffset.y)
                        tool.rotate(by: .radians(frame.toolRotation))
                        tool.clip(to: Path(CGRect(x: -76, y: -53.5, width: 152, height: 107)))
                        tool.draw(Image("V6CareWateringCan"),
                                  in: CGRect(x: -76 - 31.25, y: -53.5 - 53.3, width: 210.7, height: 210.7))
                    } else {
                        tool.translateBy(x: 111 + 45.5 - 276 + frame.toolOffset.x,
                                         y: 41 + 48 - 197 + frame.toolOffset.y)
                        tool.rotate(by: .radians(frame.toolRotation))
                        tool.clip(to: Path(CGRect(x: -45.5, y: -48, width: 91, height: 96)))
                        tool.draw(Image("V6Care17Fertilizer"),
                                  in: CGRect(x: -45.5 - 13.77, y: -48 - 8.75, width: 122.36, height: 111.28))
                    }
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func draw(_ asset: String, rect: CGRect, opacity: Double, root: CGPoint,
                      factor: CGFloat, in original: GraphicsContext) {
        guard opacity > 0 else { return }
        var context = original
        context.opacity = min(1, opacity)
        context.draw(Image(asset), in: CGRect(x: root.x + rect.minX * factor, y: root.y + rect.minY * factor,
                                            width: rect.width * factor, height: rect.height * factor))
    }
}
