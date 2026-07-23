import SwiftUI

struct ContentView: View {
    @StateObject private var appState = AppState()

    var body: some View {
        AppShellView()
            .tint(PQColor.forest)
            .environmentObject(appState)
    }
}

#Preview {
    ContentView()
}
