import SwiftUI

/// All responses are visual: no economy writes, random rewards or new collection.
struct V6GardenObjectResponse: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let object: V6GardenObject
    let taps: Int
    let lampIsOn: Bool
    let latestPhoto: V6ObservationPhoto?
    let now: Date
    var suppressCareResponse = false

    private var caredFor: Bool { !suppressCareResponse && object.kind.isPlant && V6GardenResponsePolicy.wasJustCaredFor(object.lastCareAt, now: now) }

    func body(content: Content) -> some View {
        let animatesPlant = caredFor && !reduceMotion
        let animatesBird = !reduceMotion
        return content
            .keyframeAnimator(initialValue: 0.0, trigger: taps) { view, rotation in
                view.rotationEffect(.degrees(animatesPlant ? rotation : 0), anchor: .bottom)
            } keyframes: { _ in
                CubicKeyframe(-2.5, duration: 0.10)
                CubicKeyframe(1.5, duration: 0.10)
                CubicKeyframe(0, duration: 0.10)
            }
            .background {
                if object.kind == .lamp && lampIsOn {
                    Circle().fill(RadialGradient(colors: [.yellow.opacity(0.55), .yellow.opacity(0)],
                                                 center: .center, startRadius: 0, endRadius: 65))
                        .frame(width: 130, height: 130).offset(y: -15)
                        .transition(.opacity)
                }
            }
            .overlay(alignment: .top) {
                if object.kind == .birdStation {
                    GeometryReader { geometry in
                        let width = geometry.size.width
                        let height = geometry.size.height
                        Image("GardenFurnitureBirdMessenger").resizable().scaledToFit()
                            .frame(width: width * 0.6, height: width * 0.4)
                            .position(x: width * 0.49, y: height * 0.19)
                            .keyframeAnimator(initialValue: 0.0, trigger: taps) { bird, jump in
                                bird.offset(y: animatesBird ? jump : 0)
                            } keyframes: { _ in
                                CubicKeyframe(-6, duration: 0.12)
                                CubicKeyframe(0, duration: 0.12)
                            }
                    }.allowsHitTesting(false).accessibilityHidden(true)
                } else if object.kind == .observationDesk {
                    Group {
                        if let latestPhoto { V6ObservationImage(photo: latestPhoto) }
                        else { Image(systemName: "book.closed.fill").resizable().scaledToFit().foregroundStyle(V6ProfileStyle.teal).padding(4) }
                    }
                    .frame(width: 28, height: 22).clipped()
                    .background(.white).clipShape(RoundedRectangle(cornerRadius: 3))
                    .rotationEffect(.degrees(-8)).offset(y: 9)
                    .accessibilityHidden(true)
                }
            }
    }
}
