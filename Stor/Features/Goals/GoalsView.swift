import SwiftUI

struct GoalsView: View {
    @Environment(AppState.self) private var appState
    @State private var editing: GoalDraft?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                ScreenTitle("Goals")
                Spacer()
                if !appState.goals.isEmpty { CreateButton(title: "New goal") { editing = GoalDraft() } }
            }
            .screenInset()
            .padding(.top, Spacing.md)
            .padding(.bottom, 14)

            if appState.goals.isEmpty {
                ContentUnavailableView {
                    Label("Nothing to save for yet", systemImage: "target")
                } description: {
                    Text("Add something you want, and Stór gives it a savings pot in your plan and tells you when you’ll get there.")
                } actions: {
                    CreateButton(title: "Add a goal") { editing = GoalDraft() }
                }
            } else {
                ScrollView {
                    VStack(spacing: Spacing.md) {
                        ForEach(appState.goals) { goal in
                            GoalCard(goal: goal) { editing = GoalDraft(goal) }
                        }
                    }
                    .screenInset()
                    .padding(.bottom, Spacing.xl)
                }
                .scrollIndicators(.hidden)
                .refreshable { await appState.refresh() }
            }
        }
        .background(Color.storBackground)
        .sheet(item: $editing) { GoalSheet(draft: $0) }
    }
}

/// One goal: progress, what goes in each month, and when that gets there. Nudging the amount moves the date.
struct GoalCard: View {
    let goal: Goal
    let onEdit: () -> Void
    @Environment(AppState.self) private var appState
    @Environment(\.money) private var money

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(goal.name).storText(18, weight: .semibold).foregroundStyle(Color.storInk)
                    Text(eta).storText(14).foregroundStyle(Color.storSecondaryLabel)
                        .contentTransition(.numericText())
                }
                Spacer(minLength: Spacing.sm)
                Button("Edit", action: onEdit)
                    .storText(15, weight: .medium)
                    .foregroundStyle(Color.storAccent)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit \(goal.name)")
            }

            VStack(alignment: .leading, spacing: Spacing.sm) {
                AdaptiveStack(spacing: 7) {
                    Text(money(goal.saved)).storDisplay(34).tracking(-0.51).foregroundStyle(Color.storInk)
                    Text("of \(money(goal.target))").storText(14).foregroundStyle(Color.storTertiaryLabel)
                    Spacer(minLength: Spacing.sm)
                    MonoText("\(goal.percent)%", size: 13, color: .storAccent)
                }
                ProgressTrack(fraction: goal.fraction, height: TrackHeight.goal)
            }
            .accessibilityElement(children: .combine)

            if goal.remaining > 0 { monthly }
        }
        .padding(Spacing.lg + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .storCard(radius: Radius.xl)
    }

    private var monthly: some View {
        AdaptiveStack(spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(money(goal.monthly)) a month").storText(16, weight: .medium).foregroundStyle(Color.storInk)
                    .contentTransition(.numericText())
                Text(source).storText(14).foregroundStyle(Color.storSecondaryLabel)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if appState.canAdjust(goal) {
                CircleStepper(context: "\(goal.name) monthly amount by \(money(Goal.step))",
                              canDecrement: goal.monthly > Goal.minimumMonthly,
                              onDecrement: { appState.adjustGoal(goal.id, by: -Goal.step) },
                              onIncrement: { appState.adjustGoal(goal.id, by: Goal.step) })
            }
        }
    }

    private var source: String {
        appState.pot(funding: goal).map { "From the \($0.name) pot on payday" } ?? "Not in your payday plan"
    }

    private var eta: String {
        switch goal.monthsToGo {
        case 0: return "You’ve got there"
        case .max: return "Paused, with nothing going in"
        case let months where months > 600: return "More than 50 years at this rate"
        case let months:
            let ready = MonthCalendar.format(appState.month.adding(months: months), "MMMM yyyy")
            return "\(ready), in \(months) month\(months == 1 ? "" : "s")"
        }
    }
}

#if DEBUG
#Preview { GoalsView().environment(AppState.preview) }
#endif
