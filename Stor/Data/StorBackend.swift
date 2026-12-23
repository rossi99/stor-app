import Foundation

/// How an account signs in, which is also how it confirms deleting itself.
enum SignInMethod: String, Codable, Sendable { case password, apple, google }

struct AuthSession: Codable, Equatable, Sendable {
    let email: String
    let hasCompletedSetup: Bool
    var token: String?
    let method: SignInMethod
}

/// What an email has: no account yet, or the way its account signs in.
enum EmailAccount: Equatable, Sendable { case new, existing(SignInMethod) }

/// Re-confirms it's the account holder: the password, or for Apple and Google accounts the code emailed to them.
struct DeletionProof: Encodable, Sendable {
    var password: String?
    var code: String?
}

struct MemberProfile: Codable, Equatable, Sendable {
    let ledger: Ledger
    let name: String
    let netPay: Double
}

/// A one-use code that lets someone take an empty seat in the household.
struct Invite: Codable, Equatable, Sendable {
    let code: String
    let expiresAt: Date
}

enum BackendError: Error, Equatable {
    case invalidCredentials, emailTaken, notFound, householdFull, householdUnavailable, tooManyAttempts, server(Int)

    var message: String {
        switch self {
        case .invalidCredentials: "That email and password don’t match."
        case .emailTaken: "An account with that email already exists. Sign in the way you first did."
        case .notFound: "That code isn’t valid or has expired. Ask for a new one."
        case .householdFull: "Everyone in your household already has an account. Add a person in Household first."
        case .householdUnavailable: "That household is full, or yours already has spending or bills in it."
        case .tooManyAttempts: "Too many attempts. Wait a minute, then try again."
        case .server: "Something went wrong on our side. Try again in a moment."
        }
    }
}

/// Everything the app needs from a server. Contract: specs/api-contract.md.
protocol StorBackend: Sendable {
    func signIn(email: String, password: String) async throws -> AuthSession
    func requestSignUpCode(email: String) async throws
    func signUp(email: String, code: String, password: String) async throws -> AuthSession
    func requestPasswordReset(email: String) async throws
    func resetPassword(email: String, code: String, password: String) async throws -> AuthSession
    func signIn(provider: SignInMethod, idToken: String) async throws -> AuthSession
    func lookUpEmail(_ email: String) async throws -> EmailAccount
    func signOut() async throws
    func restoreSession() async throws -> AuthSession?
    func requestDeletionCode() async throws
    func deleteAccount(_ proof: DeletionProof) async throws
    func loadHousehold() async throws -> HouseholdSnapshot
    func addSpend(_ spend: Transaction) async throws
    func deleteSpend(id: String) async throws
    func saveMembers(_ profiles: [MemberProfile]) async throws
    func createInvite() async throws -> Invite
    func joinHousehold(code: String) async throws -> AuthSession
    func createGoal(_ goal: Goal) async throws
    func updateGoal(_ goal: Goal) async throws
    func setGoalMonthly(id: String, monthly: Double) async throws
    func deleteGoal(id: String) async throws
    func saveBill(_ bill: Bill) async throws
    func deleteBill(id: String) async throws
    func loadPlan(month: String) async throws -> BudgetPlan
    func setTransfer(month: String, key: String, done: Bool) async throws
    func saveBudget(_ settings: BudgetSettings) async throws
    func setTopUpDay(_ day: Int) async throws
    func setHouseholdSize(_ size: Int) async throws
    func completeSetup() async throws
}

#if DEBUG
/// Serves a fixed snapshot and accepts every write without a server. Any password signs in, so Release never has it.
struct LocalBackend: StorBackend {
    var snapshot: HouseholdSnapshot = .empty
    var plan: BudgetPlan?

    func signIn(email: String, password: String) async throws -> AuthSession {
        AuthSession(email: email, hasCompletedSetup: true, method: .password)
    }
    func requestSignUpCode(email: String) async throws {}
    func signUp(email: String, code: String, password: String) async throws -> AuthSession {
        AuthSession(email: email, hasCompletedSetup: false, method: .password)
    }
    func requestPasswordReset(email: String) async throws {}
    func resetPassword(email: String, code: String, password: String) async throws -> AuthSession {
        AuthSession(email: email, hasCompletedSetup: true, method: .password)
    }
    func signIn(provider: SignInMethod, idToken: String) async throws -> AuthSession {
        AuthSession(email: "you@example.com", hasCompletedSetup: false, method: provider)
    }
    func lookUpEmail(_ email: String) async throws -> EmailAccount { .existing(.password) }
    func signOut() async throws {}
    func restoreSession() async throws -> AuthSession? { nil }
    func requestDeletionCode() async throws {}
    func deleteAccount(_ proof: DeletionProof) async throws {}
    func loadHousehold() async throws -> HouseholdSnapshot { snapshot }
    func addSpend(_ spend: Transaction) async throws {}
    func deleteSpend(id: String) async throws {}
    func saveMembers(_ profiles: [MemberProfile]) async throws {}
    func createInvite() async throws -> Invite { Invite(code: "DEMO-CODE", expiresAt: Date().addingTimeInterval(48 * 3600)) }
    func joinHousehold(code: String) async throws -> AuthSession { throw BackendError.notFound }
    func createGoal(_ goal: Goal) async throws {}
    func updateGoal(_ goal: Goal) async throws {}
    func setGoalMonthly(id: String, monthly: Double) async throws {}
    func deleteGoal(id: String) async throws {}
    func saveBill(_ bill: Bill) async throws {}
    func deleteBill(id: String) async throws {}
    func loadPlan(month: String) async throws -> BudgetPlan { plan ?? .empty(month: month) }
    func setTransfer(month: String, key: String, done: Bool) async throws {}
    func saveBudget(_ settings: BudgetSettings) async throws {}
    func setTopUpDay(_ day: Int) async throws {}
    func setHouseholdSize(_ size: Int) async throws {}
    func completeSetup() async throws {}
}
#endif

enum BackendConfig {
    /// The Google Cloud iOS OAuth client ID; empty hides Google sign-in.
    static let googleClientID = "147995233320-fv4lcrjtco3t9b43grm90er0223sip8i.apps.googleusercontent.com"

    static let serverURL = URL(string: "https://stor-api-nine.vercel.app")!

    /// Debug builds in the simulator stay off the real server, and take `-useFixtures` or a `STOR_API_URL` environment
    /// variable. On a real phone they use it, because an offline build looks the same but keeps nothing.
    static func live() -> any StorBackend {
        #if DEBUG
        let process = ProcessInfo.processInfo
        if process.arguments.contains("-useFixtures") {
            return LocalBackend(snapshot: MockData.snapshot, plan: MockData.plan)
        }
        if let url = process.environment["STOR_API_URL"].flatMap(URL.init(string:)) {
            return HTTPBackend(baseURL: url)
        }
        #endif
        #if DEBUG && targetEnvironment(simulator)
        return LocalBackend()
        #else
        return HTTPBackend(baseURL: serverURL)
        #endif
    }
}
