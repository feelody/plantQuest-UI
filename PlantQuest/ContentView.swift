import SwiftUI

struct ContentView: View {
    private enum RootRoute: Hashable {
        case loading
        case quickStart
        case signIn
        case app
    }

    @StateObject private var appState = AppState.live()
    @StateObject private var profileStore = InvestigatorProfileStore()
    @AppStorage("hasCompletedQuickStart") private var hasCompletedQuickStart = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasDismissedForcedQuickStart = false
    @State private var hasFinishedLoading = false

    private var launchArguments: [String] {
        ProcessInfo.processInfo.arguments
    }

    private var shouldShowQuickStart: Bool {
        guard !launchArguments.contains("-skip-onboarding") else { return false }
        if launchArguments.contains("-force-onboarding") {
            return !hasDismissedForcedQuickStart
        }
        return !hasCompletedQuickStart
    }

    private var shouldSkipIdentity: Bool {
        launchArguments.contains("-skip-onboarding")
            || launchArguments.contains("-skip-auth")
    }

    private var route: RootRoute {
        if !hasFinishedLoading {
            return .loading
        }
        if shouldShowQuickStart {
            return .quickStart
        }
        if !shouldSkipIdentity && !profileStore.isSignedIn {
            return .signIn
        }
        return .app
    }

    var body: some View {
        ZStack {
            PaperBackground()

            Group {
                switch route {
                case .loading:
                    LoadingView()
                case .quickStart:
                    QuickStartView {
                        hasCompletedQuickStart = true
                        hasDismissedForcedQuickStart = true
                    }
                case .signIn:
                    SignInView()
                case .app:
                    AppShellView()
                }
            }
            .id(route)
            .transition(rootTransition)
        }
        .animation(
            reduceMotion ? .easeOut(duration: 0.14) : PQMotion.page,
            value: route
        )
        .tint(PQColor.forest)
        .environmentObject(appState)
        .environmentObject(profileStore)
        .task {
            await finishLoading()
        }
    }

    private var rootTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        return .asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .identity
        )
    }

    @MainActor
    private func finishLoading() async {
        guard !hasFinishedLoading else { return }

        if launchArguments.contains("-skip-loading") {
            hasFinishedLoading = true
            return
        }

        try? await Task.sleep(
            for: reduceMotion ? .milliseconds(420) : .milliseconds(1_150)
        )
        guard !Task.isCancelled else { return }
        hasFinishedLoading = true
    }
}

#Preview {
    ContentView()
}
