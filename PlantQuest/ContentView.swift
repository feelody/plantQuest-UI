import SwiftUI

struct ContentView: View {
    @StateObject private var appState = AppState.live()
    @AppStorage("hasCompletedQuickStart") private var hasCompletedQuickStart = false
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

    var body: some View {
        Group {
            if shouldShowQuickStart {
                QuickStartView {
                    hasCompletedQuickStart = true
                    hasDismissedForcedQuickStart = true
                }
                .transition(.opacity)
            } else {
                AppShellView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: shouldShowQuickStart)
        .tint(PQColor.forest)
        .environmentObject(appState)
    }
}

#Preview {
    ContentView()
}
