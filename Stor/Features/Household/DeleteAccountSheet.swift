import SwiftUI

/// Deletes the signed-in account after the password is entered again, or for an Apple or Google account the code emailed to them.
struct DeleteAccountSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var code = ""
    @State private var codeSent = false
    @State private var isSending = false
    @State private var proof = DeletionProof()
    @State private var confirms = false
    @State private var error: String?
    @State private var isDeleting = false

    private var sharesHousehold: Bool { appState.members.contains { $0.ledger != .you && $0.hasAccount } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(sharesHousehold
                         ? "Your account, your cash-account bills, personal spending, name and pay are deleted. Your household keeps its joint bills and plan, and your seat opens for a new invite."
                         : "Your account and your whole household are deleted: every bill, goal, contribution and spend. This can’t be undone.")
                }
                Section {
                    if appState.signInMethod == .password {
                        SecureField("Password", text: $password)
                            .textContentType(.password)
                            .accessibilityIdentifier("delete.password")
                    } else {
                        Text(codeSent
                             ? "We’ve emailed a 6-digit code to \(appState.userEmail). It works once and expires in 10 minutes."
                             : "To confirm it’s you, we’ll email a 6-digit code to \(appState.userEmail).")
                        if codeSent {
                            TextField("6-digit code", text: $code)
                                .keyboardType(.numberPad)
                                .textContentType(.oneTimeCode)
                                .accessibilityIdentifier("delete.code")
                                .onChange(of: code) { code = String(code.filter(\.isNumber).prefix(6)) }
                        }
                        Button(isSending ? "Sending…" : codeSent ? "Send a new code" : "Email me a code") {
                            Task { await sendCode() }
                        }
                        .disabled(isSending)
                        .accessibilityIdentifier("delete.sendCode")
                    }
                } footer: {
                    if let error { Text(error).foregroundStyle(Color.storNegative) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.storBackground)
            .navigationTitle("Delete account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                let isPassword = appState.signInMethod == .password
                if isPassword || codeSent {
                    PrimaryButton(title: isDeleting ? "Deleting…" : "Delete account",
                                  isEnabled: (isPassword ? !password.isEmpty : code.count == 6) && !isDeleting,
                                  fill: .storNegative) {
                        proof = isPassword ? DeletionProof(password: password) : DeletionProof(code: code)
                        confirms = true
                    }
                    .accessibilityIdentifier("delete.submit")
                    .padding(Spacing.screen)
                    .background(Color.storBackground)
                }
            }
            .confirmationDialog("Delete your account for good?", isPresented: $confirms, titleVisibility: .visible) {
                Button("Delete account", role: .destructive) {
                    Task {
                        isDeleting = true
                        error = await appState.deleteAccount(proof)
                        isDeleting = false
                    }
                }
                Button("Cancel", role: .cancel) { }
            }
        }
        .interactiveDismissDisabled(isDeleting)
    }

    private func sendCode() async {
        isSending = true
        error = await appState.requestDeletionCode()
        isSending = false
        if error == nil { codeSent = true }
    }
}
