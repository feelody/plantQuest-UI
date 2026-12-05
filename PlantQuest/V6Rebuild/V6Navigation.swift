import SwiftUI
import UIKit
import ObjectiveC

/// Value-driven routes pop the same path that pushed them. Native links and
/// sheets keep their own dismiss action by leaving this value unset.
private struct V6NavigationBackKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

private struct V6BackSwipeVisibleKey: EnvironmentKey {
    static let defaultValue = true
}

private struct V6BackSwipeEnabledKey: EnvironmentKey {
    static let defaultValue = true
}

private struct V6BackSwipeFeedback {
    let canBegin: () -> Bool
    let update: (CGFloat) -> Void
    let finish: (Bool, CGFloat, @escaping () -> Void) -> Void
    let cancel: () -> Void
}
private struct V6BackSwipeFeedbackKey: EnvironmentKey {
    static let defaultValue: V6BackSwipeFeedback? = nil
}

extension EnvironmentValues {
    /// Mounted drawers can be off screen. They must not mask a visible page's
    /// gesture; a visible but disabled flow must still block underlying pages.
    var v6BackSwipeVisible: Bool {
        get { self[V6BackSwipeVisibleKey.self] }
        set { self[V6BackSwipeVisibleKey.self] = newValue }
    }

    fileprivate var v6BackSwipeFeedback: V6BackSwipeFeedback? {
        get { self[V6BackSwipeFeedbackKey.self] }
        set { self[V6BackSwipeFeedbackKey.self] = newValue }
    }
    var v6NavigationBack: (() -> Void)? {
        get { self[V6NavigationBackKey.self] }
        set { self[V6NavigationBackKey.self] = newValue }
    }

    var v6BackSwipeEnabled: Bool {
        get { self[V6BackSwipeEnabledKey.self] }
        set { self[V6BackSwipeEnabledKey.self] = newValue }
    }
}

extension View {
    /// Move a custom surface only when a real destination is already mounted
    /// beneath it. Step-based flows keep their page visible until back commits.
    func v6BackSwipeSurface(resetOn identity: AnyHashable = 0,
                           revealsUnderlyingPage: Bool = false) -> some View {
        modifier(V6BackSwipeSurface(identity: identity, revealsUnderlyingPage: revealsUnderlyingPage))
    }
    /// Standard pushed pages keep UIKit's interactive pop. Step-based flows and
    /// modal pages invoke the same action as their visible back button instead.
    func v6SwipeBack(enabled: Bool = true, prefersNativePop: Bool = true,
                     action: @escaping () -> Void) -> some View {
        background(V6BackSwipeBridge(enabled: enabled, prefersNativePop: prefersNativePop, action: action))
    }
}

private struct V6BackSwipeSurface: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let identity: AnyHashable
    let revealsUnderlyingPage: Bool
    @State private var distance: CGFloat = 0
    @State private var generation = UUID()
    @State private var completing = false

    func body(content: Content) -> some View {
        content
            .offset(x: reduceMotion ? 0 : V6BackSwipePolicy.presentationDistance(
                translation: distance, revealsUnderlyingPage: revealsUnderlyingPage))
            .environment(\.v6BackSwipeFeedback, V6BackSwipeFeedback(
                canBegin: { !completing },
                update: { value in
                    var transaction = Transaction(); transaction.disablesAnimations = true
                    withTransaction(transaction) { distance = value }
                }, finish: finish, cancel: reset))
            .onChange(of: identity) { _, _ in reset() }
            .onDisappear { reset() }
    }

    private func finish(_ commits: Bool, _ width: CGFloat, _ action: @escaping () -> Void) {
        guard !completing else { return }
        // A page which has no rendered predecessor must not slide into an
        // empty hosting view before the route or step has actually changed.
        guard revealsUnderlyingPage && !reduceMotion else {
            reset()
            if commits { action() }
            return
        }
        let expected = UUID(); generation = expected
        completing = commits
        withAnimation(V6Motion.controls(reduceMotion: false), completionCriteria: .logicallyComplete) {
            distance = commits ? width : 0
        } completion: {
            // A cancelled spring may finish after another drag has started.
            // Its completion must never reset that newer interaction.
            guard commits, generation == expected else { return }
            var transaction = Transaction(); transaction.disablesAnimations = true
            withTransaction(transaction) {
                distance = 0; completing = false
                if commits { action() }
            }
        }
    }

    private func reset() {
        generation = UUID()
        var transaction = Transaction(); transaction.disablesAnimations = true
        withTransaction(transaction) { distance = 0; completing = false }
    }
}

nonisolated enum V6BackSwipePolicy {
    static func presentationDistance(translation: CGFloat, revealsUnderlyingPage: Bool) -> CGFloat {
        revealsUnderlyingPage ? max(0, translation) : 0
    }
    static func shouldBegin(velocity: CGPoint) -> Bool {
        velocity.x > 0 && velocity.x > abs(velocity.y) * 1.15
    }
    static func distance(translation: CGFloat, width: CGFloat) -> CGFloat {
        max(0, min(translation, max(0, width)))
    }
    static func shouldComplete(translation: CGPoint, velocity: CGPoint, width: CGFloat) -> Bool {
        guard width > 0, translation.x > 0,
              translation.x > abs(translation.y) * 1.3,
              velocity.x >= -80 else { return false }
        return translation.x >= min(85, width * 0.25)
            || (translation.x >= 18 && velocity.x > 550)
    }
}

private struct V6BackSwipeBridge: UIViewRepresentable {
    @Environment(\.v6BackSwipeVisible) private var visible
    @Environment(\.v6BackSwipeEnabled) private var globallyEnabled
    @Environment(\.v6BackSwipeFeedback) private var feedback
    let enabled: Bool
    let prefersNativePop: Bool
    let action: () -> Void

    func makeUIView(context: Context) -> V6BackSwipeMarker {
        let view = V6BackSwipeMarker()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: V6BackSwipeMarker, context: Context) {
        view.visible = visible
        view.enabled = enabled && globallyEnabled
        view.prefersNativePop = prefersNativePop
        view.action = action
        view.feedback = feedback
        view.connect()
    }

    static func dismantleUIView(_ view: V6BackSwipeMarker, coordinator: Void) { view.disconnect() }
}

private final class V6BackSwipeMarker: UIView {
    var visible = true
    var enabled = true
    var prefersNativePop = true
    var action: (() -> Void)?
    var feedback: V6BackSwipeFeedback?
    weak var driver: V6BackSwipeDriver?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { disconnect() } else { connect() }
    }

    override func layoutSubviews() { super.layoutSubviews(); connect() }

    func connect() {
        guard window != nil else { return }
        var responder: UIResponder? = next
        while let candidate = responder, !(candidate is UIViewController) { responder = candidate.next }
        guard var owner = responder as? UIViewController else { return }
        while let parent = owner.parent, !(parent is UINavigationController) { owner = parent }
        let nextDriver = V6BackSwipeDriver.forController(owner)
        if driver !== nextDriver {
            disconnect()
            driver = nextDriver
            nextDriver.register(self)
        }
        driver?.refresh()
    }

    func disconnect() { driver?.unregister(self); driver = nil }

    var canHandleBack: Bool {
        // A header can scroll off screen while its page still needs edge back.
        // Off-screen drawers opt out explicitly through v6BackSwipeVisible.
        guard visible, window != nil else { return false }
        var ancestor: UIView? = self
        while let view = ancestor {
            if view.isHidden || view.alpha < 0.01 { return false }
            ancestor = view.superview
        }
        return true
    }
}

/// One driver per hosting controller prevents overlapping headers (e.g. a
/// mailbox over the garden) from installing competing edge gestures.
private final class V6BackSwipeDriver: NSObject, UIGestureRecognizerDelegate {
    private static var associationKey: UInt8 = 0
    private weak var owner: UIViewController?
    private struct Entry { weak var marker: V6BackSwipeMarker? }
    private var entries: [Entry] = []
    private weak var previousDelegate: (any UIGestureRecognizerDelegate)?
    private var previousEnabled = true
    private var waitsForTransition = false
    private var gestureAction: (() -> Void)?
    private weak var gestureMarker: V6BackSwipeMarker?
    private var gestureFeedback: V6BackSwipeFeedback?
    private lazy var edge = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(handleEdge(_:)))

    static func forController(_ controller: UIViewController) -> V6BackSwipeDriver {
        if let driver = objc_getAssociatedObject(controller, &associationKey) as? V6BackSwipeDriver { return driver }
        let driver = V6BackSwipeDriver()
        driver.owner = controller
        objc_setAssociatedObject(controller, &associationKey, driver, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return driver
    }

    func register(_ marker: V6BackSwipeMarker) {
        entries.removeAll { $0.marker == nil }
        entries.append(Entry(marker: marker))
        edge.edges = .left
        edge.delegate = self
        if edge.view == nil { owner?.view.addGestureRecognizer(edge) }
    }

    func unregister(_ marker: V6BackSwipeMarker) {
        if gestureMarker === marker { cancelGesture() }
        entries.removeAll { $0.marker == nil || $0.marker === marker }
        refresh()
    }

    private var current: V6BackSwipeMarker? {
        guard let owner, owner.viewIfLoaded?.window != nil,
              owner.presentedViewController == nil else { return nil }
        if let navigation = owner.navigationController, navigation.topViewController !== owner { return nil }
        let marker = entries.compactMap(\.marker).filter { $0.canHandleBack }.max { first, second in
            first.isBehind(second)
        }
        return marker?.enabled == true ? marker : nil
    }

    private var canPopNatively: Bool { (owner?.navigationController?.viewControllers.count ?? 0) > 1 }

    func refresh() {
        guard let navigation = owner?.navigationController,
              let native = navigation.interactivePopGestureRecognizer else { return }
        if let transition = navigation.transitionCoordinator {
            guard !waitsForTransition else { return }
            waitsForTransition = true
            transition.animate(alongsideTransition: nil) { [weak self] _ in
                DispatchQueue.main.async {
                    self?.waitsForTransition = false
                    self?.refresh()
                }
            }
            return
        }
        if entries.contains(where: { $0.marker?.canHandleBack == true }) {
            if native.delegate !== self {
                previousDelegate = native.delegate
                previousEnabled = native.isEnabled
                native.delegate = self
            }
            native.isEnabled = current != nil
        } else if native.delegate === self {
            native.delegate = previousDelegate
            native.isEnabled = previousEnabled
        }
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let marker = current, owner?.navigationController?.transitionCoordinator == nil else { return false }
        if gestureRecognizer === edge {
            guard !(marker.prefersNativePop && canPopNatively) else { return false }
            guard marker.feedback?.canBegin() != false else { return false }
            return V6BackSwipePolicy.shouldBegin(velocity: edge.velocity(in: edge.view))
        }
        return marker.prefersNativePop && canPopNatively
    }

    @objc private func handleEdge(_ recognizer: UIScreenEdgePanGestureRecognizer) {
        switch recognizer.state {
        case .began:
            gestureMarker = current
            gestureAction = current?.action
            gestureFeedback = current?.feedback
        case .changed:
            guard let marker = gestureMarker, current === marker else { cancelGesture();return }
            gestureFeedback?.update(V6BackSwipePolicy.distance(translation:recognizer.translation(in:recognizer.view).x,
                                                            width:recognizer.view?.bounds.width ?? 0))
        case .ended:
            let action = gestureAction
            let feedback = gestureFeedback
            let marker = gestureMarker
            gestureAction = nil;gestureFeedback = nil;gestureMarker = nil
            guard let marker, current === marker else { feedback?.cancel();return }
            let width = recognizer.view?.bounds.width ?? 393
            let commits = V6BackSwipePolicy.shouldComplete(translation:recognizer.translation(in:recognizer.view),
                                                         velocity:recognizer.velocity(in:recognizer.view),width:width)
            let commit = { [weak self, weak marker] in
                guard let marker, self?.current === marker else { return }
                action?()
            }
            if let feedback { feedback.finish(commits,width,commit) }
            else if commits { commit() }
        case .cancelled, .failed: cancelGesture()
        default: break
        }
    }

    private func cancelGesture() {
        gestureFeedback?.finish(false,0,{})
        gestureFeedback = nil;gestureMarker = nil;gestureAction = nil
    }
}

private extension UIView {
    /// Compare actual view-tree order instead of registration timing: an
    /// already-mounted drawer must never intercept a later overlay's back.
    func isBehind(_ other: UIView) -> Bool {
        func chain(_ view: UIView) -> [UIView] {
            var result=[view];var ancestor=view.superview
            while let value=ancestor { result.append(value);ancestor=value.superview }
            return result.reversed()
        }
        let first=chain(self), second=chain(other)
        for (a,b) in zip(first,second) where a !== b {
            if a.layer.zPosition != b.layer.zPosition { return a.layer.zPosition < b.layer.zPosition }
            guard let siblings=a.superview?.subviews,
                  let ai=siblings.firstIndex(of:a),let bi=siblings.firstIndex(of:b) else { return false }
            return ai < bi
        }
        return first.count < second.count
    }
}
