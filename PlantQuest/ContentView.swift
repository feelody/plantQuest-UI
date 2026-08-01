import SwiftUI

struct ContentView: View {
    private enum RootRoute: Hashable {
        case quickStart
        case signIn
        case app
    }

    @StateObject private var appState = AppState.live()
    @StateObject private var profileStore = InvestigatorProfileStore()
    @StateObject private var classroomStore = ClassroomStore()
    @AppStorage("hasCompletedQuickStart") private var hasCompletedQuickStart = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasDismissedForcedQuickStart = false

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
                case .quickStart:
                    QuickStartView {
                        hasCompletedQuickStart = true
                        hasDismissedForcedQuickStart = true
                    }
                case .signIn:
                    IdentityGatewayView()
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
        .environmentObject(classroomStore)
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

}

#Preview {
    ContentView()
}
