import SwiftUI

/// Adds a goal, or edits one when given a draft made from it.
struct GoalSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    private let original: GoalDraft
    @State private var draft: GoalDraft
    @State private var confirmsDelete = false

    init(draft: GoalDraft = GoalDraft()) {
        original = draft
        _draft = State(initialValue: draft)
    }

    private var existing: Goal? { appState.goals.first { $0.id == original.id } }

    var body: some View {
        let pots = appState.fundingPots(for: draft.id)
        CreateSheet(title: existing == nil ? "New goal" : "Edit goal", saveTitle: existing == nil ? "Add goal" : "Save",
                    canSave: draft.goal() != nil && (existing == nil || draft != original), hasContent: draft != original) {
            appState.saveGoal(draft)
        } form: {
            Section {
                TextField("Name, like House deposit", text: $draft.name)
                    .textInputAutocapitalization(.sentences)
                    .accessibilityIdentifier("goal.name")
                MoneyField("Target", text: $draft.target, id: "goal.target")
                MoneyField("Saved so far", text: $draft.saved, id: "goal.saved")
            } footer: {
                Text("Update what’s saved whenever you check the account.")
            }

            Section {
                Picker("Money comes from", selection: $draft.funding) {
                    Text("A new savings pot").tag(GoalDraft.Funding.newPot)
                    ForEach(pots) { Text("\($0.name) pot").tag(GoalDraft.Funding.pot($0.id)) }
                    Text("Outside the plan").tag(GoalDraft.Funding.outside)
                }
                .accessibilityIdentifier("goal.funding")
                if case .pot = draft.funding {} else {
                    MoneyField("Each month", text: $draft.monthly, id: "goal.monthly")
                }
            } footer: {
                switch draft.funding {
                case .newPot: Text("Adds a savings pot to your payday plan, so the money moves before it can be spent.")
                case .pot: Text("The goal follows whatever that pot gets each payday.")
                case .outside: Text("For money you save another way. It won’t appear in your payday plan.")
                }
            }

            if let existing {
                Section {
                    Button("Delete goal", role: .destructive) { confirmsDelete = true }
                        .frame(minHeight: 44)
                        .confirmationDialog("Delete \(existing.name)?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                            if existing.billId != nil {
                                Button("Delete goal and its savings pot", role: .destructive) { delete(existing, withPot: true) }
                                Button("Delete goal, keep the pot", role: .destructive) { delete(existing, withPot: false) }
                            } else {
                                Button("Delete", role: .destructive) { delete(existing, withPot: false) }
                            }
                            Button("Cancel", role: .cancel) { }
                        }
                }
            }
        }
    }

    private func delete(_ goal: Goal, withPot: Bool) {
        appState.deleteGoal(goal, withPot: withPot)
        dismiss()
    }
}
