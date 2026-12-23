import SwiftUI

/// A welcome, then three steps to a first plan: who's in the household, what goes out, and what that leaves.
struct OnboardingView: View {
    @Environment(AppState.self) private var appState
    @State private var people: [MemberDraft] = []
    @State private var bills = StarterBills.drafts

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                stepIndicator
                    .padding(.bottom, Spacing.xxl)

                ScrollView {
                    Group {
                        switch appState.onboardingStep {
                        case 0:  WelcomeStep()
                        case 1:  HouseholdStep(people: $people)
                        case 2:  StarterBills(drafts: $bills)
                        default: FirstPlanStep()
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.bottom, Spacing.lg)
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollIndicators(.hidden)

                footer
                    .padding(.top, Spacing.md)
            }
            .padding(.horizontal, Spacing.xl)
            .padding(.top, Spacing.lg)
            .padding(.bottom, Spacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.storBackground)
            .toolbar(.hidden, for: .navigationBar)
            .animation(.easeInOut(duration: 0.25), value: appState.onboardingStep)
            .onChange(of: appState.members, initial: true) {
                // A new seat keeps what's already typed for everyone else.
                people = appState.members.map { member in people.first { $0.ledger == member.ledger } ?? MemberDraft(member) }
            }
            .onChange(of: appState.plan.bills, initial: true) { adoptSavedBills() }
        }
    }

    /// Bills saved before setup was interrupted, or by whoever invited you, are edited rather than added again.
    private func adoptSavedBills() {
        let saved = appState.plan.bills
        for i in bills.indices where !saved.contains(where: { $0.id == bills[i].id }) {
            let name = bills[i].name.lowercased()
            if let match = saved.first(where: { !$0.isPersonal && $0.name.lowercased() == name }) { bills[i] = BillDraft(match) }
        }
    }

    private var stepIndicator: some View {
        HStack(spacing: Spacing.md) {
            HStack(spacing: Spacing.xs) {
                ForEach(0..<AppState.onboardingSteps, id: \.self) { index in
                    Capsule()
                        .fill(index <= appState.onboardingStep ? Color.storAccent : Color.storTrack)
                        .frame(height: 3)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(appState.onboardingStep + 1) of \(AppState.onboardingSteps)")
            if !isLastStep {
                Button("Skip") {
                    // Whatever is already filled in is kept.
                    if canContinue { _ = saveStep() }
                    appState.finishSetup()
                }
                .storText(15, weight: .medium)
                .foregroundStyle(Color.storSecondaryLabel)
                .frame(minWidth: 44, minHeight: 44)
                .buttonStyle(.plain)
                .accessibilityHint("Goes to the app. You can set everything up there later.")
            }
        }
        .frame(minHeight: 44)
    }

    private var isLastStep: Bool { appState.onboardingStep == AppState.onboardingSteps - 1 }

    private var canContinue: Bool {
        switch appState.onboardingStep {
        case 1: people.allSatisfy(\.isValid)
        case 2: bills.allSatisfy { $0.amount.isEmpty || $0.bill() != nil }
        default: true
        }
    }

    private var footer: some View {
        HStack(spacing: Spacing.md) {
            if appState.onboardingStep > 0 {
                Button("Back") { appState.retreatOnboarding() }
                    .storText(16, weight: .medium)
                    .foregroundStyle(Color.storSecondaryLabel)
                    .frame(minWidth: 56, minHeight: 44)
                    .buttonStyle(.plain)
            }
            PrimaryButton(title: appState.onboardingStep == 0 ? "Get started" : isLastStep ? "Open Stór" : "Continue",
                          isEnabled: canContinue) {
                if saveStep() { appState.advanceOnboarding() }
            }
            .accessibilityIdentifier("onboarding.continue")
        }
    }

    /// Sends what this step holds to the account, so closing the app never loses a finished step.
    private func saveStep() -> Bool {
        switch appState.onboardingStep {
        case 1:
            return people == MemberDraft.drafts(for: appState.members) || appState.saveMembers(people)
        case 2:
            for draft in bills where draft.amount.isEmpty {
                if let cleared = appState.plan.bills.first(where: { $0.id == draft.id }) { appState.deleteBill(cleared) }
            }
            // Only what changed, so going back and forth doesn't resend every bill.
            let changed = bills.filter { draft in
                !draft.amount.isEmpty && draft.bill()?.amount != appState.plan.bills.first { $0.id == draft.id }?.amount
            }
            return changed.isEmpty || appState.saveBills(changed)
        default:
            return true
        }
    }
}

// MARK: - Steps

private struct WelcomeStep: View {
    @Environment(AppState.self) private var appState
    @State private var showsJoin = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            StepHeading(title: "Welcome to Stór",
                        text: "One plan for your household’s money, worked out from your pay and your bills.")
            VStack(alignment: .leading, spacing: Spacing.lg) {
                point("calendar", "Know what to move on payday", "Stór lists each transfer, so every bill is covered before you spend.")
                point("sterlingsign.circle", "See what’s safe to spend", "What’s left after bills, savings and spending pots.")
                point("book", "Learn from your own figures", "Short lessons that use your household’s numbers.")
                point("lock", "You’re in control", "Stór never connects to your bank or moves money. It only knows what you type in.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.lg)
            .storCard()
            Button("Have an invite code? Join a household") { showsJoin = true }
                .storText(15, weight: .semibold)
                .foregroundStyle(Color.storAccent)
                .frame(minHeight: 44)
                .accessibilityIdentifier("onboarding.join")
            HStack(spacing: Spacing.xs) {
                Text("Signed in as \(appState.userEmail).").foregroundStyle(Color.storSecondaryLabel)
                Button("Sign out") { appState.signOut() }
                    .foregroundStyle(Color.storAccent)
                    .frame(minHeight: 44)
            }
            .storText(14)
        }
        .sheet(isPresented: $showsJoin) { JoinHouseholdSheet() }
    }

    private func point(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: Spacing.md) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Color.storAccent)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).storText(16, weight: .semibold).foregroundStyle(Color.storInk)
                Text(text).storText(15).foregroundStyle(Color.storBodyInk)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct HouseholdStep: View {
    @Environment(AppState.self) private var appState
    @Binding var people: [MemberDraft]

    var body: some View {
        @Bindable var state = appState
        VStack(alignment: .leading, spacing: Spacing.xl) {
            StepHeading(title: "Who’s at home?",
                        text: "Take-home pay is what lands in the bank each month. Your plan starts there.")
            if appState.isOwner {
                SegmentedPill(options: Array(1...4), selection: $state.householdSize,
                              label: { $0 == 1 ? "Just me" : "\($0) people" })
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("People in your household")
            }
            ForEach($people) { $person in
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    TextField(person.ledger == .you ? "Your name" : "\(person.ledger.defaultName)’s name", text: $person.name)
                        .textInputAutocapitalization(.words)
                        .frame(minHeight: 32)
                        .accessibilityIdentifier("onboarding.\(person.ledger.rawValue).name")
                    Divider()
                    MoneyField("Monthly take-home", text: $person.pay, id: "onboarding.\(person.ledger.rawValue).pay")
                        .frame(minHeight: 32)
                    if !person.isValid {
                        Text("Enter pay up to 999,999.99 and a name under 60 characters.")
                            .storText(14).foregroundStyle(Color.storNegative)
                    }
                }
                .padding(Spacing.lg)
                .storCard()
            }
            HStack {
                Text("Payday").storText(16).foregroundStyle(Color.storInk).accessibilityHidden(true)
                Spacer()
                Picker("Payday", selection: $state.topUpDay) {
                    ForEach(1...28, id: \.self) { day in Text("Day \(day)").tag(day) }
                }
                .labelsHidden()
                .accessibilityIdentifier("onboarding.payday")
            }
            .padding(.horizontal, Spacing.lg)
            .frame(minHeight: 56)
            .storCard()
        }
    }
}

/// Common outgoings waiting for an amount, so a first plan takes a minute rather than an evening.
private struct StarterBills: View {
    @Environment(AppState.self) private var appState
    @Binding var drafts: [BillDraft]
    @State private var importsBills = false

    private var otherBills: Int {
        let shown = Set(drafts.map(\.id))
        return appState.plan.bills.filter { !shown.contains($0.id) }.count
    }

    static var drafts: [BillDraft] {
        [
            BillDraft(starter: "Rent or mortgage", group: "Home"),
            BillDraft(starter: "Council tax", group: "Home"),
            BillDraft(starter: "Energy", group: "Home"),
            BillDraft(starter: "Water", group: "Home"),
            BillDraft(starter: "Broadband", group: "Home"),
            BillDraft(starter: "Groceries", group: "Groceries", kind: .pot),
            BillDraft(starter: "Eating out", group: "Eating out", kind: .pot, category: .discretionary),
            BillDraft(starter: "Savings", group: "Savings", kind: .saving, category: .saving),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            StepHeading(title: "What goes out?",
                        text: "A rough monthly amount is fine. Leave out anything you don’t have, and add the rest later.")
            VStack(alignment: .leading, spacing: 0) {
                Button("Already in a spreadsheet? Bring them in") { importsBills = true }
                    .storText(15, weight: .semibold)
                    .foregroundStyle(Color.storAccent)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("onboarding.import")
                if otherBills > 0 {
                    Text("\(otherBills) other bill\(otherBills == 1 ? " is" : "s are") in your plan. Add anything below that’s missing.")
                        .storText(15).foregroundStyle(Color.storSecondaryLabel)
                }
            }
            section("Bills", .bill)
            section("Spending pots", .pot)
            section("Put away", .saving)
        }
        .sheet(isPresented: $importsBills) { BillImportSheet() }
    }

    private func section(_ title: String, _ kind: Bill.Kind) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            MonoLabel(title, color: .storSecondaryLabel)
            VStack(spacing: 0) {
                ForEach($drafts) { $draft in
                    if draft.kind == kind {
                        RowSeparator(isVisible: draft.id != drafts.first { $0.kind == kind }?.id)
                        MoneyField(draft.name, text: $draft.amount, id: "starter.\(draft.name)")
                            .frame(minHeight: 48)
                            .foregroundStyle(!draft.amount.isEmpty && draft.bill() == nil ? Color.storNegative : Color.storInk)
                    }
                }
            }
            .padding(.horizontal, Spacing.lg)
            .storCard()
        }
    }
}

private struct FirstPlanStep: View {
    @Environment(AppState.self) private var appState
    @Environment(\.money) private var money
    @State private var showsInvite = false

    var body: some View {
        let plan = appState.plan
        VStack(alignment: .leading, spacing: Spacing.xl) {
            if !appState.hasPlan {
                StepHeading(title: "Your plan is waiting",
                            text: "Add take-home pay and at least one bill, now or later, and Stór works out the rest.")
            } else if plan.cashEach < 0 {
                StepHeading(title: "This doesn’t add up yet",
                            text: "Bills and pots come to more than pay. That’s useful to know, and you can adjust them in the app.")
                FlowBar(rows: plan.flow).padding(Spacing.lg).storCard()
            } else {
                StepHeading(title: "Here’s your first plan",
                            text: plan.cashAccounts.count > 1
                                ? "After everything below, each of you keeps this much a month."
                                : "After everything below, you keep this much a month.")
                Text(money(plan.cashEach))
                    .storDisplay(58).tracking(-1.16)
                    .contentTransition(.numericText())
                    .foregroundStyle(Color.storAccent)
                FlowBar(rows: plan.flow).padding(Spacing.lg).storCard()
                Text("On payday, Stór lists each transfer to make and you tick it off. Nothing is moved for you.")
                    .onboardingBody()
            }
            if appState.canInvite {
                Button("Invite someone to your household") { showsInvite = true }
                    .storText(15, weight: .semibold)
                    .foregroundStyle(Color.storAccent)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("onboarding.invite")
            }
        }
        .sheet(isPresented: $showsInvite) { InviteSheet() }
        .animation(.easeInOut(duration: 0.3), value: plan.cashEach)
    }
}

// MARK: - Shared step furniture

struct StepHeading: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(title)
                .storDisplay(34)
                .tracking(-0.5)
                .foregroundStyle(Color.storInk)
                .accessibilityAddTraits(.isHeader)
            Text(text).onboardingBody()
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension View {
    /// Body copy on the onboarding ground.
    func onboardingBody() -> some View {
        storText(16)
            .lineSpacing(4)
            .foregroundStyle(Color.storBodyInk)
    }
}

#if DEBUG
#Preview {
    OnboardingView().environment(AppState())
}
#endif
