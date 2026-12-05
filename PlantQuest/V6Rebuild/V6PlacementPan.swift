import SwiftUI
import UIKit

/// Let a tile be picked up as soon as the finger moves toward its destination.
/// The containing scroll view keeps gestures that point in another direction.
struct V6PlacementPan: UIGestureRecognizerRepresentable {
    struct Value {
        let translation: CGSize
        let location: CGPoint
        let state: UIGestureRecognizer.State
    }

    var upwardOnly = false
    var coordinateSpace: String? = nil
    let onUpdate: (Value) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        context.coordinator.upwardOnly = upwardOnly
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.upwardOnly = upwardOnly
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let offset = recognizer.translation(in: recognizer.view?.window)
        let location = coordinateSpace.map { context.converter.location(in: .named($0)) } ?? .zero
        onUpdate(.init(translation: CGSize(width: offset.x, height: offset.y),
                       location: location, state: recognizer.state))
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var upwardOnly = false

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard upwardOnly, let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            let offset = pan.translation(in: pan.view?.window)
            let direction = offset == .zero ? pan.velocity(in: pan.view?.window) : offset
            return direction.y < 0 && -direction.y >= abs(direction.x)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            guard let scrollView = other.view as? UIScrollView else { return false }
            return other === scrollView.panGestureRecognizer
        }
    }
}
