import Foundation

/// Someone in the household, or an empty seat.
struct HouseholdMember: Identifiable, Hashable, Codable, Sendable {
    let ledger: Ledger
    var name: String
    var initials: String
    /// "owner", "member", or empty for a seat nobody has claimed.
    let role: String
    /// Monthly take-home pay, which the plan divides up.
    var netPay: Double
    /// False for a seat nobody has claimed with an invite yet.
    var hasAccount = false

    var id: String { ledger.rawValue }

    var firstName: String { name.split(separator: " ").first.map(String.init) ?? ledger.defaultName }

    var displayName: String { name.isEmpty ? ledger.defaultName : name }

    /// "Ana’s", or "Your" while the signed-in person has no name yet.
    var possessive: String { name.isEmpty && ledger == .you ? "Your" : "\(firstName)’s" }

    /// First letters of the first and last names, as the server derives them: "Ana María Ruiz" is "AR".
    static func initials(of name: String) -> String {
        let words = name.split(whereSeparator: \.isWhitespace)
        guard let first = words.first?.first else { return "" }
        guard words.count > 1, let last = words.last?.first else { return String(first).uppercased() }
        return (String(first) + String(last)).uppercased()
    }

    static func placeholder(_ ledger: Ledger) -> HouseholdMember {
        HouseholdMember(ledger: ledger, name: "", initials: "", role: "", netPay: 0)
    }
}
