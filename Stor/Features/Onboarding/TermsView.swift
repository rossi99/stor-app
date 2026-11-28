import SwiftUI

/// The rules for using Stór, reachable before and after signing in.
/// shortcut: placeholder plain-English terms; replace with reviewed legal text and host it at a public URL before release.
struct TermsView: View {
    @Environment(\.dismiss) private var dismiss

    private let sections: [(String, String)] = [
        ("Using Stór",
         "Stór helps you and the people you share a household with plan and track your money together. You are responsible for the details you enter and for keeping your sign-in safe."),
        ("Your household",
         "Anyone you invite can see your household's joint bills, plan and pay, as described in the Privacy Policy. Only invite people you trust."),
        ("No financial advice",
         "Stór's budgets, checks and forecasts are tools to help you plan. They are not financial, tax or legal advice."),
        ("Your account",
         "You can delete your account at any time from Household → Delete account. We may change or stop the service, and will tell you in the app if we do."),
        ("Questions",
         "These terms are a placeholder while Stór is in development."),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    ForEach(sections, id: \.0) { title, body in
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            Text(title).storText(17, weight: .semibold).foregroundStyle(Color.storInk)
                            Text(body).onboardingBody()
                        }
                    }
                }
                .padding(Spacing.screen)
            }
            .background(Color.storBackground)
            .navigationTitle("Terms of Service")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
