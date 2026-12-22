import SwiftUI

/// Native tabs reserve space for navigation and preserve each tab's stack.
struct MainTabView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var state = appState
        TabView(selection: $state.selectedTab) {
            Tab("Home", systemImage: "house", value: AppTab.home) {
                NavigationStack(path: $state.homePath) { HomeView().withRoutes() }
            }
            Tab("Plan", systemImage: "calendar", value: AppTab.plan) {
                NavigationStack { PlanView().withRoutes() }
            }
            Tab("Spending", systemImage: "list.bullet", value: AppTab.spending) { SpendingView() }
            Tab("Goals", systemImage: "target", value: AppTab.goals) { GoalsView() }
            Tab("Learn", systemImage: "lightbulb", value: AppTab.learn) { LearnView() }
        }
        .tint(Color.storAccent)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await appState.refresh() } }
        }
        .sheet(isPresented: $state.isAddingSpend) {
            AddSpendSheet()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(Radius.sheet)
        }
    }
}

private extension View {
    func withRoutes() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .bills: BillsView()
            case .alerts: AlertsView()
            case .household: HouseholdView()
            case .recap: RecapView()
            case .wealth: WealthView()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

#if DEBUG
#Preview { MainTabView().environment(AppState.preview) }
#endif
