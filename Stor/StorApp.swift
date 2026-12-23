import SwiftUI

@main
struct StorApp: App {
    @State private var appState: AppState = {
        let state = AppState(backend: BackendConfig.live())
        state.isRestoring = true
        return state
    }()

    init() {
        Typography.configureNavigationBar()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if appState.isRestoring {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.storBackground)
                } else if appState.restoreFailed {
                    ContentUnavailableView {
                        Label("Couldn’t reach Stór", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text("You’re still signed in. Check your connection and try again.")
                    } actions: {
                        Button("Try again") { Task { await appState.restoreSession() } }
                        Button("Sign out") { appState.signOut() }
                    }
                    .background(Color.storBackground)
                } else if !appState.isAuthenticated {
                    AuthView()
                } else if appState.loadState == .loading {
                    ProgressView("Loading your household")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.storBackground)
                } else if appState.loadState == .failed {
                    ContentUnavailableView {
                        Label("Couldn’t load your household", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text("Check your connection and try again.")
                    } actions: {
                        Button("Try again") { Task { await appState.loadHousehold() } }
                    }
                    .background(Color.storBackground)
                } else if appState.hasCompletedSetup {
                    MainTabView()
                } else {
                    OnboardingView()
                }
            }
            .alert("Not saved", isPresented: Binding(
                get: { appState.syncError != nil },
                set: { if !$0 { appState.syncError = nil } }
            )) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(appState.syncError ?? "")
            }
            .task { await appState.restoreSession() }
            .environment(appState)
            .environment(\.money, appState.money)
            .animation(.easeInOut(duration: 0.3), value: appState.hasCompletedSetup)
            .animation(.easeInOut(duration: 0.3), value: appState.isAuthenticated)
            // The sign-in screen is dark green at the top, so its status bar needs light content.
            .preferredColorScheme(appState.isRestoring || appState.restoreFailed || appState.isAuthenticated ? .light : .dark)
        }
    }
}
