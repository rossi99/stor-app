import Charts
import SwiftUI

/// Money ideas explained with the household's own figures rather than examples.
struct LearnView: View {
    @Environment(AppState.self) private var appState
    @State private var newGoal: GoalDraft?

    var body: some View {
        VStack(spacing: 0) {
            ScreenTitle("Learn")
                .frame(maxWidth: .infinity, alignment: .leading)
                .screenInset()
                .padding(.top, Spacing.md)
                .padding(.bottom, 14)

            if appState.lessons.isEmpty {
                ContentUnavailableView {
                    Label("Lessons from your own numbers", systemImage: "lightbulb")
                } description: {
                    Text("Add your take-home pay and bills. Stór then explains things like safety nets and yearly costs using your figures.")
                } actions: {
                    CreateButton(title: "Add your bills") {
                        appState.selectedTab = .home
                        appState.homePath = [.bills]
                    }
                }
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(spacing: Spacing.md) {
                            ForEach(appState.lessons) { lesson in
                                LessonCard(lesson: lesson) { newGoal = $0 }.id(lesson.topic)
                            }
                            Text("Stór explains how money works using what you’ve entered. It isn’t financial advice.")
                                .storText(14)
                                .foregroundStyle(Color.storSecondaryLabel)
                                .padding(.vertical, Spacing.sm)
                        }
                        .screenInset()
                        .padding(.bottom, Spacing.xl)
                    }
                    .scrollIndicators(.hidden)
                    .onChange(of: appState.focusedLesson, initial: true) { _, topic in
                        guard let topic else { return }
                        scroll.scrollTo(topic, anchor: .top)
                        appState.focusedLesson = nil
                    }
                }
            }
        }
        .background(Color.storBackground)
        .sheet(item: $newGoal) { GoalSheet(draft: $0) }
    }
}

private struct LessonCard: View {
    let lesson: Lesson
    let onAddGoal: (GoalDraft) -> Void
    @Environment(AppState.self) private var appState
    @Environment(\.money) private var money
    @State private var showsIdea = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text(lesson.title)
                .storText(18, weight: .semibold)
                .foregroundStyle(Color.storInk)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 0) {
                Text(lesson.figure).storDisplay(38).tracking(-0.6)
                    .foregroundStyle(lesson.isUrgent ? Color.storNegative : Color.storAccent)
                Text(lesson.figureNote).storText(14).foregroundStyle(Color.storSecondaryLabel)
            }
            .accessibilityElement(children: .combine)

            Text(lesson.text).storText(16).lineSpacing(3).foregroundStyle(Color.storBodyInk)

            extra

            Button { withAnimation(.easeInOut(duration: 0.2)) { showsIdea.toggle() } } label: {
                HStack {
                    Text("The idea behind it").storText(15, weight: .medium)
                    Spacer()
                    Image(systemName: "chevron.down").font(.footnote).rotationEffect(.degrees(showsIdea ? 180 : 0))
                }
                .foregroundStyle(Color.storAccent)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsIdea ? "Expanded" : "Collapsed")

            if showsIdea {
                Text(lesson.idea).storText(15).lineSpacing(3).foregroundStyle(Color.storBodyInk)
            }
        }
        .padding(.horizontal, Spacing.lg + 2)
        .padding(.top, Spacing.lg + 2)
        .padding(.bottom, showsIdea ? Spacing.lg + 2 : Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .storCard(radius: Radius.xl)
    }

    @ViewBuilder private var extra: some View {
        switch lesson.topic {
        case .heavyMonth:
            YearChart(forecast: appState.plan.forecast)
        case .safetyNet:
            if !appState.goals.contains(where: { $0.name.localizedCaseInsensitiveCompare(Lesson.safetyNetName) == .orderedSame }) {
                CreateButton(title: "Make it a goal") {
                    let target = (appState.plan.essentialsPerMonth * Lesson.safetyNetMonths).rounded(.up)
                    onAddGoal(GoalDraft(name: Lesson.safetyNetName, target: MoneyInput.entry(for: target)))
                }
            }
        case .smallBills:
            VStack(spacing: Spacing.sm) {
                ForEach(appState.plan.smallBills) { bill in
                    HStack {
                        Text(bill.name).storText(15).foregroundStyle(Color.storInk)
                        Spacer(minLength: Spacing.sm)
                        MonoText("\(money(bill.yearlyCost.rounded())) a year", size: 13)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        case .growth:
            GrowthExplorer(monthly: appState.plan.invested)
        case .weekly, .split:
            EmptyView()
        }
    }
}

/// Each month's bills for the year ahead, with the dearest one picked out.
struct YearChart: View {
    let forecast: [BudgetPlan.ForecastMonth]
    @Environment(\.money) private var money

    var body: some View {
        let peak = forecast.max { $0.bills < $1.bills }?.id
        Chart(forecast) { month in
            BarMark(x: .value("Month", month.month), y: .value("Bills", month.bills))
                .foregroundStyle(month.isShort ? Color.storNegative : month.id == peak ? Color.storAccent : Color.storAccent.opacity(0.45))
                .cornerRadius(3)
                .accessibilityLabel(Lesson.monthName(month.month))
                .accessibilityValue(money(month.bills.rounded()))
        }
        .chartXAxis {
            AxisMarks { value in
                AxisValueLabel {
                    if let key = value.as(String.self) { Text(Lesson.monthName(key).prefix(1)) }
                }
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let amount = value.as(Double.self) { Text(money(amount)) }
                }
            }
        }
        .frame(height: 150)
    }
}

/// Lets people see what years and growth do to a regular amount. An illustration only.
private struct GrowthExplorer: View {
    @Environment(\.money) private var money
    let monthly: Double
    @State private var years = 20.0
    @State private var percent = 5.0

    private struct Point: Identifiable {
        let year: Int
        let paidIn: Double
        let total: Double
        var id: Int { year }
    }

    var body: some View {
        let points = (0...Int(years)).map { year in
            Point(year: year, paidIn: monthly * 12 * Double(year),
                  total: Lesson.futureValue(monthly: monthly, yearlyRate: percent / 100, years: year))
        }
        let last = points[points.count - 1]
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("After \(last.year) years: \(money(rounded(last.total)))")
                .storText(17, weight: .semibold)
                .foregroundStyle(Color.storInk)
            Text("\(money(rounded(last.paidIn))) paid in (dashed line), \(money(rounded(last.total) - rounded(last.paidIn))) of growth")
                .storText(14)
                .foregroundStyle(Color.storSecondaryLabel)

            Chart(points) { point in
                AreaMark(x: .value("Year", point.year), y: .value("Total", point.total))
                    .foregroundStyle(Color.storAccent.opacity(0.25))
                LineMark(x: .value("Year", point.year), y: .value("Total", point.total), series: .value("Line", "Total"))
                    .foregroundStyle(Color.storAccent)
                LineMark(x: .value("Year", point.year), y: .value("Paid in", point.paidIn), series: .value("Line", "Paid in"))
                    .foregroundStyle(Color.storSecondaryLabel)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let amount = value.as(Double.self) { Text(money(amount)) }
                    }
                }
            }
            .chartXAxisLabel("Years")
            .frame(height: 160)
            .accessibilityHidden(true)

            slider("\(Int(years)) years", value: $years, in: 5...40, step: 5, label: "Years")
            slider("\(Int(percent))% growth a year", value: $percent, in: 0...8, step: 1, label: "Growth a year, percent")
            Text("A steady rate is only an illustration. Real returns go up and down, fees and inflation reduce them, and you can get back less than you put in.")
                .storText(14)
                .foregroundStyle(Color.storSecondaryLabel)
        }
    }

    private func slider(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double, label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).storText(15, weight: .medium).foregroundStyle(Color.storInk).accessibilityHidden(true)
            Slider(value: value, in: range, step: step)
                .accessibilityLabel(label)
                .accessibilityValue(title)
        }
    }

    /// To the nearest hundred, so an illustration doesn't look like a promise.
    private func rounded(_ value: Double) -> Double { (value / 100).rounded() * 100 }
}

#if DEBUG
#Preview { LearnView().environment(AppState.preview) }
#endif
