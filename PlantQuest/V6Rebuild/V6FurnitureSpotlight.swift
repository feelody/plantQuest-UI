import SwiftUI

/// Only the cutout accepts the real underlying control's taps and gestures.
struct V6FurnitureSpotlight: View {
    let target: CGRect
    let viewport: CGSize
    let title: String
    let detail: String
    let onLater: () -> Void

    var body: some View {
        let mask = Path { path in
            path.addRect(CGRect(origin: .zero, size: viewport))
            path.addRoundedRect(in: target.insetBy(dx: -6, dy: -6), cornerSize: .init(width: 18, height: 18))
        }
        let card = V6GuideCardLayout(target: target, viewport: viewport, width: min(300, viewport.width - 40), height: 160)
        ZStack(alignment: .topLeading) {
            mask.fill(.black.opacity(0.58), style: FillStyle(eoFill: true))
                .contentShape(mask, eoFill: true).onTapGesture { }
                .accessibilityHidden(true)
            RoundedRectangle(cornerRadius: 18).stroke(V6ProfileStyle.yellow, lineWidth: 3)
                .frame(width: target.width + 12, height: target.height + 12)
                .position(x: target.midX, y: target.midY).allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                Button("稍后再试", action: onLater).font(.subheadline.bold()).frame(minHeight: 44)
            }
            .padding(18).foregroundStyle(V6ProfileStyle.ink).frame(width: card.width, alignment: .leading)
            .background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 20)).position(card.center)
        }
        .transition(.opacity)
    }
}
