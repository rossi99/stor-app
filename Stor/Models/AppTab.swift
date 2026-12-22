import Foundation

/// The five top-level destinations.
enum AppTab: Hashable, Sendable {
    case home, plan, spending, goals, learn
}

/// Screens pushed on top of a tab rather than owning one.
enum Route: Hashable, Sendable {
    case bills, alerts, household, recap, wealth
}
