import SwiftUI

struct HouseholdView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.money) private var money
    @Environment(\.dismiss) private var dismiss
    @State private var editor: Editor?
    @State private var showsSignOut = false

    private enum Editor: Identifiable, Hashable {
        case invite, budget, privacy, deleteAccount
        case member(Ledger)

        var id: String {
            switch self {
            case .invite: "invite"
            case .budget: "budget"
            case .privacy: "privacy"
            case .deleteAccount: "deleteAccount"
            case .member(let ledger): "member.\(ledger.rawValue)"
            }
        }
    }

    var body: some View {
        @Bindable var state = appState
        VStack(spacing: 0) {
            BackHeader(title: "Household") { dismiss() }
            Form {
                Section("Your household") {
                    if appState.isOwner {
                        Picker("People in household", selection: $state.householdSize) {
                            ForEach(1...4, id: \.self) { count in Text("\(count)").tag(count) }
                        }
                    }
                    ForEach(appState.members) { member in
                        Button { editor = .member(member.ledger) } label: {
                            settingLink(member.displayName,
                                        value: member.netPay > 0 ? "\(money(member.netPay)) take-home a month" : "Add take-home pay")
                        }
                        .accessibilityHint("Edit name and take-home pay")
                    }
                    if appState.canInvite {
                        Button { editor = .invite } label: {
                            Label("Invite to household", systemImage: "person.badge.plus").frame(minHeight: 44)
                        }
                    }
                }
                Section("Shared spending") {
                    Button { editor = .budget } label: {
                        let s = appState.plan.settings
                        settingLink("Budget settings", value: "\(s.essentialPct)/\(s.discretionaryPct)/\(s.savingPct)"
                                    + (s.cashCap.map { " · cash capped at \(money($0))" } ?? ""))
                    }
                    Picker("Payday", selection: $state.topUpDay) {
                        ForEach(1...28, id: \.self) { day in Text("Day \(day)").tag(day) }
                    }
                }
                Section {
                    Picker("Display currency", selection: $state.currency) {
                        ForEach(Currency.allCases, id: \.self) { currency in Text(currency.rawValue).tag(currency) }
                    }
                } footer: {
                    Text("Changes the currency symbol used for these figures. Amounts are not converted between currencies.")
                }
                Section {
                    Toggle("Hide balances", isOn: $state.privacyMode)
                    if !appState.snapshot.payslips.isEmpty {
                        Toggle("Payslip check in recap", isOn: $state.showPayslipCheck)
                    }
                } footer: {
                    Text("Hides every amount on screen, for checking the app around other people.")
                }
                Section {
                    Button("Privacy") { editor = .privacy }
                        .frame(minHeight: 44)
                    Button("Sign out", role: .destructive) { showsSignOut = true }
                        .frame(minHeight: 44)
                    Button("Delete account", role: .destructive) { editor = .deleteAccount }
                        .frame(minHeight: 44)
                } footer: {
                    if !appState.userEmail.isEmpty { Text("Signed in as \(appState.userEmail)") }
                }
            }
            .scrollContentBackground(.hidden)
        }
        .background(Color.storBackground)
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("Sign out of Stór?", isPresented: $showsSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) { appState.signOut() }
            Button("Cancel", role: .cancel) { }
        }
        .sheet(item: $editor) { selected in
            switch selected {
            case .invite:
                InviteSheet()
            case .budget:
                BudgetSettingsSheet(settings: appState.plan.settings)
            case .privacy:
                PrivacyView()
            case .deleteAccount:
                DeleteAccountSheet()
            case .member(let ledger):
                MemberSheet(member: appState.member(ledger))
            }
        }
    }

    private func settingLink(_ title: String, value: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                Text(value).font(.subheadline).foregroundStyle(Color.storSecondaryLabel)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.footnote)
        }
        .frame(minHeight: 44)
        .foregroundStyle(Color.storInk)
    }
}
