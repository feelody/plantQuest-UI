import SwiftUI

/// Shared interaction motion. Animation only changes opacity and transforms;
/// pressing responds immediately and rapid repeats can retarget the transition.
enum V6Motion {
    /// Let the completed action remain visible while guidance fades in.
    static func guidance(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.12)
            : .timingCurve(0.23, 1, 0.32, 1, duration: 0.28)
    }

    // Page 2 furnitureMove: pick up to 1.04× / -12 pt in 160 ms;
    // release settles in 250 ms. Live translation never uses animation.
    static func pickUp(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.12) : .easeOut(duration: 0.16)
    }

    static func putDown(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.25, dampingFraction: 1)
    }

    static func controls(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.25, dampingFraction: 1)
    }

    /// Stage art crossfades in place; the shared ground anchor never moves.
    static func twinStage(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration:0.12) : .easeInOut(duration:0.28)
    }

    static func drawer(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.16)
            : .timingCurve(0.32, 0.72, 0, 1, duration: 0.34)
    }

    static func profile(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.16) : .spring(response: 0.34, dampingFraction: 1)
    }

    static func reward(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.16) : .spring(response: 0.34, dampingFraction: 0.88)
    }

    /// A forward page enters from the trailing edge and takes the previous
    /// page out through the leading edge. Backtracking reverses both edges.
    static func pageTransition(forward: Bool, reduceMotion: Bool) -> AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(insertion: .move(edge: forward ? .trailing : .leading),
                           removal: .move(edge: forward ? .leading : .trailing))
    }
}

struct V6PressFeedbackStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.v6InteractionSound) private var sound

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.76 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .onChange(of:configuration.isPressed) { _,pressed in
                if pressed, let sound { V6SoundEffects.shared.play(sound) }
            }
    }
}

/// Keeps the existing plain appearance while making label whitespace tappable.
struct V6FullAreaButtonStyle: ButtonStyle {
    @Environment(\.v6InteractionSound) private var sound
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle())
            .onChange(of:configuration.isPressed) { _,pressed in
                if pressed, let sound { V6SoundEffects.shared.play(sound) }
            }
    }
}
