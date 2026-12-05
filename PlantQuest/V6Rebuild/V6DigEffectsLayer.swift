import SwiftUI

/// Reuses the steady garden's existing soil, including connected grass edges.
/// Both animated and settled cells use this renderer to avoid an end-frame pop.
enum V6GardenSoilRenderer {
    static func draw(in original: GraphicsContext, cell: V6GardenCell, center: CGPoint,
                     factor: CGFloat, dug: Set<V6GardenCell>, opacity: Double = 1, scale: Double = 1) {
        guard opacity > 0 else { return }
        var context = original
        context.opacity *= opacity
        context.translateBy(x: center.x, y: center.y)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -center.x, y: -center.y)
        let column = cell.column, row = cell.row
        let tile = CGRect(x: center.x - 27.5 * factor, y: center.y - 14 * factor,
                          width: 55 * factor, height: 28 * factor)
        context.draw(Image("GardenGroundSoilBare"), in: tile)
        let neighbors = [
            V6GardenCell(column: column, row: row - 1),
            V6GardenCell(column: column + 1, row: row),
            V6GardenCell(column: column, row: row + 1),
            V6GardenCell(column: column - 1, row: row)
        ]
        let vertices = [
            CGPoint(x: center.x, y: center.y - 12 * factor),
            CGPoint(x: center.x + 24 * factor, y: center.y),
            CGPoint(x: center.x, y: center.y + 12 * factor),
            CGPoint(x: center.x - 24 * factor, y: center.y)
        ]
        for side in 0..<4 where !dug.contains(neighbors[side]) {
            let a = vertices[side]
            let b = vertices[(side + 1) % 4]
            var strip = Path()
            strip.move(to: a)
            strip.addLine(to: b)
            strip.addLine(to: CGPoint(x: center.x + (b.x - center.x) * 0.72,
                                      y: center.y + (b.y - center.y) * 0.72))
            strip.addLine(to: CGPoint(x: center.x + (a.x - center.x) * 0.72,
                                      y: center.y + (a.y - center.y) * 0.72))
            strip.closeSubpath()
            var clipped = context
            clipped.clip(to: strip)
            clipped.draw(Image("GardenGroundSoilEdge"), in: tile)
        }
    }
}

/// Transient view-only feedback. No balances, inventory or soil writes happen
/// on a timeline tick, and this layer never intercepts a garden interaction.
struct V6DigEffectsLayer: View {
    let playbacks: [V6DigPlayback]
    let dug: Set<V6GardenCell>
    let size: CGSize
    let onExpired: (Date) -> Void

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: playbacks.isEmpty)) { timeline in
            V6DigEffectsFrame(playbacks: playbacks, dug: dug, size: size, date: timeline.date)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
        .task(id: playbacks.map(\.id)) {
            guard let deadline = playbacks.map(\.endsAt).min() else { return }
            do {
                try await Task.sleep(for: .seconds(max(0, deadline.timeIntervalSinceNow) + 0.001))
                try Task.checkCancellation()
                onExpired(Date())
            } catch { }
        }
    }
}

/// A fixed-date frame is also renderable offscreen for design verification;
/// production playback supplies its date from TimelineView above.
struct V6DigEffectsFrame: View {
    let playbacks: [V6DigPlayback]
    let dug: Set<V6GardenCell>
    let size: CGSize
    let date: Date

    var body: some View {
        Canvas { context, _ in
            let scale = V6GardenProjection.scale(in: size)
            let frames = playbacks.filter { dug.contains($0.cell) }.map { playback in
                (playback.cell, V6DigMotion.frame(at: date.timeIntervalSince(playback.startedAt),
                                                 reduceMotion: playback.reduceMotion))
            }
            // Global layer order matches the handoff even for concurrent
            // neighboring cells: all soil, all outlines, all dust, all hoes.
            for (cell, frame) in frames {
                V6GardenSoilRenderer.draw(in: context, cell: cell,
                                         center: V6GardenProjection.point(for: cell, in: size),
                                         factor: scale, dug: dug,
                                         opacity: frame.soilOpacity, scale: frame.soilScale)
            }
            for (cell, frame) in frames where frame.highlightOpacity > 0 {
                let center = V6GardenProjection.point(for: cell, in: size)
                var outline = context; outline.opacity = frame.highlightOpacity
                // Visible 0ms asset includes the 2.4px stroke bleed at 3×.
                outline.draw(Image("V6DigTarget"),
                             in: CGRect(x: center.x - 149.367 / 6 * scale, y: center.y - 74.6833 / 6 * scale,
                                        width: 149.367 / 3 * scale, height: 74.6833 / 3 * scale))
            }
            for (cell, frame) in frames {
                let center = V6GardenProjection.point(for: cell, in: size)
                for index in frame.particleOpacities.indices where frame.particleOpacities[index] > 0 {
                    let large = index.isMultiple(of: 2)
                    let width = (large ? 8.0 : 6.0) / 3 * scale
                    let height = (large ? 6.0 : 5.0) / 3 * scale
                    let offset = frame.particleOffsets[index]
                    var dust = context
                    // Figma's visible 160ms assets already contain 0.8 alpha.
                    // Normalize the wrapper instead of editing the original SVG.
                    dust.opacity = frame.particleOpacities[index] / 0.8
                    dust.draw(Image(large ? "V6DigParticle1" : "V6DigParticle2"),
                              in: CGRect(x: center.x + offset.x / 3 * scale - width / 2,
                                         y: center.y + offset.y / 3 * scale - height / 2,
                                         width: width, height: height))
                }
            }
            for (cell, frame) in frames where frame.hoeOpacity > 0 {
                let center = V6GardenProjection.point(for: cell, in: size)
                var hoe = context; hoe.opacity = frame.hoeOpacity
                // 160×160 Figma container: (196,25), pivot at its center
                // (276,105); target cell center is (220,159). Translation
                // stays outside rotation, exactly as in the motion snippet.
                hoe.translateBy(x: center.x + (56 + frame.hoeOffset.x) / 3 * scale,
                                y: center.y + (-54 + frame.hoeOffset.y) / 3 * scale)
                hoe.rotate(by: .radians(frame.hoeRotation))
                hoe.scaleBy(x: scale / 3, y: scale / 3)
                // Preserve the exported Handle / Hoe-blade SVG bounds and
                // their positions inside 1276:447; do not replace the art
                // with the toolbar icon or trim away its rotation pivot.
                hoe.draw(Image("V6DigHoeHandle"),
                         in: CGRect(x: 26.90475 - 80, y: 68.73906 - 80, width: 61.0912, height: 46.9066))
                hoe.draw(Image("V6DigHoeBlade"),
                         in: CGRect(x: 9.576 - 80, y: 102.231 - 80, width: 29.9053, height: 33.8623))
            }
        }
        .frame(width: size.width, height: size.height)
    }
}
