import SwiftUI

private struct V6CompanionCrownOverrideKey: EnvironmentKey {
    static let defaultValue: V6CompanionCrown? = nil
}
extension EnvironmentValues {
    var v6CompanionCrownOverride: V6CompanionCrown? {
        get { self[V6CompanionCrownOverrideKey.self] }
        set { self[V6CompanionCrownOverrideKey.self] = newValue }
    }
}

/// Every live companion reads the same account/mode crown, independent of avatar.
struct V6CurrentCompanion: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.v6CompanionCrownOverride) private var override
    var pose: V6CompanionArtwork.Pose = .standing
    var body: some View { V6CompanionArtwork(crown: override ?? store.companionCrown, pose: pose) }
}

struct V6CompanionArtwork: View {
    enum Pose { case standing, camera, doorway }
    let crown: V6CompanionCrown
    var pose: Pose = .standing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let canvas = pose == .camera ? CGSize(width: 316, height: 320)
                : pose == .doorway ? CGSize(width: 33.345, height: 41.655) : CGSize(width: 180, height: 220)
            let scale = min(geometry.size.width / canvas.width, geometry.size.height / canvas.height)
            artwork.frame(width: canvas.width, height: canvas.height)
                .id(crown).transition(.opacity)
                .scaleEffect(scale)
                .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .animation(reduceMotion ? .easeOut(duration: 0.12) : .easeInOut(duration: 0.18), value: crown)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var artwork: some View {
        switch pose {
        case .standing:
            Image(crown.asset).resizable()
                .frame(width: 180, height: crown.artworkMetrics.height)
                .offset(y: crown.artworkMetrics.offset)
                .frame(width: 180, height: 220, alignment: .top)
        case .camera:
            ZStack(alignment: .topLeading) {
                Image("V6ExploreGuideCompanion").resizable().frame(width: 316, height: 320)
                    .mask {
                        if crown == .sprout { Rectangle() }
                        else { V6CameraBodyMask() }
                    }
                if crown != .sprout {
                    Image(crown.asset + "Headwear").resizable().frame(width: 216, height: 96)
                        .offset(x: 24, y: 28)
                }
            }
        case .doorway:
            // Exact Figma viewport: original transparent watercolor in a 21×36
            // clipped slot. Replacing a crown does not replace the painted body.
            ZStack(alignment: .topLeading) {
                Image("V6DoorwayCompanion").resizable().frame(width: 33.345, height: 41.655)
                    .mask {
                        Path { path in
                            let top = crown == .sprout ? 2.65 : 10.7
                            path.addRect(CGRect(x: 6.21, y: top, width: 21, height: 38.65 - top))
                        }.fill(.white)
                    }
                if crown != .sprout {
                    Image(crown.asset + "Headwear").resizable().frame(width: 35.8, height: 15.91)
                        .offset(x: 0.43, y: 2.68)
                }
            }
        }
    }
}

/// Retain the camera, hands, face and painted body. Only the old leaf crown is
/// masked; the new headwear is a separate original vector layer above it.
private struct V6CameraBodyMask: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 316, sy = rect.height / 320
        return Path { p in
            p.move(to: .init(x: 0, y: 90 * sy))
            for point in [CGPoint(x: 111, y: 90), .init(x: 124, y: 74), .init(x: 132, y: 64),
                          .init(x: 147, y: 70), .init(x: 169, y: 90), .init(x: 316, y: 90),
                          .init(x: 316, y: 320), .init(x: 0, y: 320)] {
                p.addLine(to: .init(x: point.x * sx, y: point.y * sy))
            }
            p.closeSubpath()
        }
    }
}
