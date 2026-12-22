import Foundation

extension Bill {
    /// Times it is paid in a year. A weekly bill is paid 52 times, though the plan counts four a month.
    private var paymentsPerYear: Double {
        guard months.isEmpty else { return Double(months.count) }
        return switch frequency {
        case .weekly: 52
        case .monthly: 12
        case .quarterly: 4
        case .yearly: 1
        }
    }

    var yearlyCost: Double { amount * paymentsPerYear }

    /// What the plan sets aside for it in an average month, matching the server.
    var monthlyAverage: Double {
        let yearly = months.isEmpty && frequency == .weekly ? amount * 48 : yearlyCost
        return (yearly / 12 * 100).rounded() / 100
    }

    /// The same amount every month, so a goal's stepper can change it.
    var isPlainMonthly: Bool { frequency == .monthly && months.isEmpty }
}

extension BudgetPlan {
    private var jointBills: [Bill] { bills.filter { !$0.isPersonal } }

    /// Where the month's pay goes. The parts add up to `income`, unless the month is short.
    var flow: [Row] {
        let saved = jointBills.filter { $0.kind == .saving }.reduce(0) { $0 + $1.thisMonth }
        let pots = jointBills.filter { $0.kind == .pot }.reduce(0) { $0 + $1.thisMonth }
        return [Row(name: "Bills", amount: billsAndPots - saved - pots), Row(name: "Spending pots", amount: pots),
                Row(name: "Savings", amount: saved), Row(name: "Investing", amount: invested),
                Row(name: "Yours to keep", amount: cashEach * Double(cashAccounts.count))].filter { $0.amount > 0 }
    }

    /// What the household's shared essentials cost a month, on average. Personal bills carry no category.
    var essentialsPerMonth: Double {
        jointBills.filter { $0.category == .essential && $0.kind != .saving && $0.kind != .investment }
            .reduce(0) { $0 + $1.yearlyCost } / 12
    }

    var savedPerMonth: Double {
        jointBills.filter { $0.kind == .saving }.reduce(0) { $0 + $1.monthlyAverage }
    }

    /// Optional bills of £50 a month or less, dearest first: easy to forget, dearer than they look.
    var smallBills: [Bill] {
        bills.filter { $0.kind == .bill && $0.category == .discretionary && $0.yearlyCost > 0 && $0.yearlyCost <= 600 }
            .sorted { ($0.yearlyCost, $1.name) > ($1.yearlyCost, $0.name) }
    }

    /// A year of weekly costs has four more weeks than twelve four-week months.
    var weeklyShortfall: Double {
        bills.filter { $0.frequency == .weekly && $0.months.isEmpty && $0.kind != .saving && $0.kind != .investment }
            .reduce(0) { $0 + $1.amount * 4 }
    }

    /// Bills that land in some months only.
    var unevenBills: [Bill] { jointBills.filter { !$0.months.isEmpty && $0.months.count < 12 && $0.kind == .bill } }

    /// The month ahead with the highest bills, when it stands out from the average.
    var heaviestMonth: (month: ForecastMonth, extra: Double)? {
        guard forecast.count > 1, let top = forecast.dropFirst().max(by: { $0.bills < $1.bills }) else { return nil }
        let average = forecast.reduce(0) { $0 + $1.bills } / Double(forecast.count)
        return top.bills - average >= 20 ? (top, (top.bills - average).rounded()) : nil
    }
}

/// One money idea, explained with the household's own figures.
struct Lesson: Identifiable, Equatable {
    enum Topic: String, CaseIterable { case heavyMonth, safetyNet, weekly, smallBills, split, growth }

    let topic: Topic
    let title: String
    let figure: String
    let figureNote: String
    let text: String
    /// The idea behind it, true for anyone.
    let idea: String
    /// Worth showing on Home ahead of the weekly rotation.
    var isUrgent = false

    var id: Topic { topic }

    static let safetyNetName = "Safety net"
    static let safetyNetMonths = 3.0

    static func all(plan: BudgetPlan, goals: [Goal], money: MoneyFormatter) -> [Lesson] {
        [heavyMonth(plan, money), safetyNet(plan, goals, money), weekly(plan, money), smallBills(plan, money),
         split(plan), growth(plan, money)].compactMap { $0 }
    }

    /// A short month always leads; otherwise a new one each week.
    static func featured(_ lessons: [Lesson], on date: Date) -> Lesson? {
        guard !lessons.isEmpty else { return nil }
        let week = Calendar(identifier: .iso8601).component(.weekOfYear, from: date)
        return lessons.first(where: \.isUrgent) ?? lessons[week % lessons.count]
    }

    /// The balance after paying in monthly at a steady yearly rate, compounded monthly.
    static func futureValue(monthly: Double, yearlyRate: Double, years: Int) -> Double {
        let months = Double(years * 12)
        let rate = yearlyRate / 12
        return rate == 0 ? monthly * months : monthly * (pow(1 + rate, months) - 1) / rate
    }

    static func monthName(_ key: String) -> String {
        guard let month = key.split(separator: "-").last.flatMap({ Int($0) }), (1...12).contains(month) else { return key }
        return MonthCalendar.format(MonthCalendar(date: Date(timeIntervalSince1970: 1_300_000)).adding(months: month - 1), "MMMM")
    }

    private static func heavyMonth(_ plan: BudgetPlan, _ money: MoneyFormatter) -> Lesson? {
        guard plan.income > 0 else { return nil }
        let short = plan.forecast.first(where: \.isShort)
        guard let (month, extra) = plan.heaviestMonth ?? short.map({ ($0, 0) }) else { return nil }
        let name = monthName((short ?? month).month)
        let level = plan.unevenBills.reduce(0) { $0 + $1.yearlyCost } / 12
        let levelling = level > 0 ? " Putting \(money(level.rounded(.up))) a month aside all year would cover every bill like that." : ""
        if short != nil {
            return Lesson(topic: .heavyMonth, title: "\(name) doesn’t add up yet", figure: name,
                          figureNote: "bills are higher than pay",
                          text: "On today’s figures, pay won’t cover \(name)’s bills and pots." + levelling,
                          idea: evenOut, isUrgent: true)
        }
        let causes = month.extraBills.isEmpty ? "" : " That’s when \(list(month.extraBills)) \(month.extraBills.count == 1 ? "lands" : "land")."
        return Lesson(topic: .heavyMonth, title: "Your most expensive month is \(name)", figure: money(extra),
                      figureNote: "more in bills than average",
                      text: "\(name)’s bills come to \(money(month.bills.rounded()))." + causes + levelling, idea: evenOut)
    }

    private static let evenOut = "Bills that come once or twice a year feel like surprises, but the dates are known. Dividing the yearly cost by twelve turns a shock into a small regular amount."

    private static func safetyNet(_ plan: BudgetPlan, _ goals: [Goal], _ money: MoneyFormatter) -> Lesson? {
        let target = (plan.essentialsPerMonth * safetyNetMonths).rounded(.up)
        guard target > 0 else { return nil }
        let text: String
        if let goal = goals.first(where: { $0.name.localizedCaseInsensitiveCompare(safetyNetName) == .orderedSame }) {
            let covered = goal.saved / plan.essentialsPerMonth
            text = "Your safety net has \(money(goal.saved.rounded())) in it. That would cover your shared essentials for \(String(format: "%.1f", covered)) months with no pay coming in."
        } else if plan.savedPerMonth > 0 {
            let months = Int((target / plan.savedPerMonth).rounded(.up))
            text = "Your shared essentials cost \(money(plan.essentialsPerMonth.rounded())) a month. Your savings pots take \(money(plan.savedPerMonth.rounded())) a month for everything, and at that rate three months of essentials would take \(months) month\(months == 1 ? "" : "s") to build."
        } else {
            text = "Your shared essentials cost \(money(plan.essentialsPerMonth.rounded())) a month, and nothing in your plan is going into savings yet. A small monthly amount is a real start."
        }
        return Lesson(topic: .safetyNet, title: "How long could you manage without pay?", figure: money(target),
                      figureNote: "covers three months of shared essentials", text: text,
                      idea: "A safety net is money you can reach quickly if pay stops or something breaks. Three to six months of essentials, your own bills included, is a common aim, and it means a bad month doesn’t become a debt.")
    }

    private static func weekly(_ plan: BudgetPlan, _ money: MoneyFormatter) -> Lesson? {
        guard plan.weeklyShortfall > 0 else { return nil }
        return Lesson(topic: .weekly, title: "The four weeks your plan can’t see", figure: money(plan.weeklyShortfall.rounded()),
                      figureNote: "a year not in your plan",
                      text: "Your plan counts weekly costs four times a month, which is 48 weeks. The year has 52, so allow about \(money((plan.weeklyShortfall / 12).rounded(.up))) a month more.",
                      idea: "Weekly costs don’t fit neatly into months, because most months are longer than four weeks. Multiply by 52 and divide by 12 to see what a weekly cost really takes from monthly pay.")
    }

    private static func smallBills(_ plan: BudgetPlan, _ money: MoneyFormatter) -> Lesson? {
        let bills = plan.smallBills
        guard !bills.isEmpty else { return nil }
        let total = bills.reduce(0) { $0 + $1.yearlyCost }
        return Lesson(topic: .smallBills, title: "What small payments add up to", figure: money(total.rounded()),
                      figureNote: "a year on small extras",
                      text: "\(list(bills.prefix(3).map(\.name) + (bills.count > 3 ? ["\(bills.count - 3) more"] : []))) \(bills.count == 1 ? "costs" : "cost") \(money((total / 12).rounded())) a month\(bills.count == 1 ? "" : " between them"). Keep what you use and enjoy, and question the rest.",
                      idea: "A monthly price is chosen to feel small. Looking at the yearly cost puts it on the same scale as the things you save up for.")
    }

    private static func split(_ plan: BudgetPlan) -> Lesson? {
        guard plan.income > 0, let needs = plan.split.first(where: { $0.category == .essential }), needs.using > 0 else { return nil }
        let share = Int((needs.using / plan.income * 100).rounded())
        let target = plan.settings.essentialPct
        let verdict = share > target
            ? "That’s above your \(target)% target, so there is less room for everything else. Your biggest bills are the ones that would move it."
            : "That’s within your \(target)% target, which leaves room for wants and saving."
        return Lesson(topic: .split, title: "How much of your pay is spoken for?", figure: "\(share)%", figureNote: "goes on essentials",
                      text: verdict,
                      idea: "The 50/30/20 rule of thumb puts about half of take-home pay towards needs, a third towards wants and a fifth towards saving. It’s a guide, not a grade: rent alone can break it in an expensive area.")
    }

    private static func growth(_ plan: BudgetPlan, _ money: MoneyFormatter) -> Lesson? {
        guard plan.invested > 0 else { return nil }
        return Lesson(topic: .growth, title: "What time does to regular investing",
                      figure: money(plan.invested), figureNote: "a month going to investing",
                      text: "Move the sliders to see how the years and the yearly growth change where it could end up.",
                      idea: "Growth earns growth of its own, so the later years do most of the work. Investments can also fall, which is why money you need within about five years is usually kept in savings instead.")
    }

    private static func list(_ names: [String]) -> String {
        names.count < 2 ? names.first ?? "" : names.dropLast().joined(separator: ", ") + " and " + names.last!
    }
}
