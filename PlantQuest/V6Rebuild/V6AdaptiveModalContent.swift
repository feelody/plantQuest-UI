import SwiftUI

/// Short dialogs have no scroll view. Overflowing content remains reachable on
/// small screens and at accessibility text sizes.
struct V6AdaptiveModalContent<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            content.fixedSize(horizontal: false, vertical: true)
            ScrollView {
                content.fixedSize(horizontal: false, vertical: true)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .vertical)
            .defaultScrollAnchor(.center, for: .alignment)
        }
    }
}
