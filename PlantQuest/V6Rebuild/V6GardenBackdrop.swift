import SwiftUI

/// Figma 1335:2: original scene plus its exact 36×49 doorway repair layer.
/// The source background is untouched. Characters are always independent.
struct V6GardenBackdrop: View {
    var showsCompanion = true
    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let scale = V6CompanionProjection.scale(in: size)
            let patchCenter = V6CompanionProjection.point(.init(x: 200, y: 166.5), in: size)
            ZStack(alignment: .topLeading) {
                Image("V6GardenBackground").resizable().scaledToFill()
                    .frame(width: size.width, height: size.height).clipped()
                Image("V6GardenDoorstepRepair").resizable()
                    .frame(width: 393 * scale, height: 802 * scale)
                    .offset(x: -182 * scale, y: -142 * scale)
                    .frame(width: 36 * scale, height: 49 * scale, alignment: .topLeading)
                    .clipShape(RoundedRectangle(cornerRadius: 6 * scale))
                    .position(patchCenter)
                if showsCompanion { V6DoorwayCompanion(size: size) }
            }.frame(width: size.width, height: size.height).clipped()
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct V6DoorwayCompanion: View {
    let size: CGSize
    var bounce: CGFloat = 0
    var squash: CGFloat = 1
    var body: some View {
        let scale = V6CompanionProjection.scale(in: size)
        let root = V6CompanionProjection.feet(in: size)
        ZStack(alignment: .topLeading) {
            Image("V6CompanionContactShadow").resizable().frame(width: 22 * scale, height: 5 * scale)
                .position(x: root.x, y: root.y - scale)
            V6CurrentCompanion(pose: .doorway)
                .frame(width: 33.345 * scale, height: 41.655 * scale)
                .offset(x: -6.21 * scale, y: -2.65 * scale)
                .frame(width: 21 * scale, height: 36 * scale, alignment: .topLeading)
                .scaleEffect(x: 1 / squash, y: squash, anchor: .bottom)
                .offset(y: bounce * scale)
                .position(x: root.x, y: root.y - 18 * scale)
        }.frame(width: size.width, height: size.height).allowsHitTesting(false).accessibilityHidden(true)
    }
}
