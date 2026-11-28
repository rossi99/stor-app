import SwiftUI

/// The gate in front of onboarding. Apple, Google or the email itself decides whether this is a new
/// account, which carries on into setup, or an existing one, which lands in the app.
struct AuthView: View {
    @Environment(AppState.self) private var appState

    private enum Step: Equatable { case choose, email, password(isNew: Bool), provider(SignInMethod) }

    @State private var step = Step.choose
    @State private var email = ""
    @State private var password = ""
    @State private var showsPrivacy = false

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(spacing: 0) {
            Text("Stór")
                .storDisplay(52)
                .tracking(-0.6)
                .foregroundStyle(Color.storInk)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: Spacing.lg) {
                switch step {
                case .choose: choose
                case .email: emailStep
                case .password(let isNew): passwordStep(isNew: isNew)
                case .provider(let method): providerStep(method)
                }
                if let error = appState.authError {
                    Text(error)
                        .storText(14)
                        .foregroundStyle(Color.storNegative)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .padding(.horizontal, Spacing.xxl)
        .padding(.bottom, Spacing.lg)
        .background {
            Image("WelcomeBackground")
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()
        }
        .background(Color.storBackground)
        .animation(.easeInOut(duration: 0.25), value: step)
        .sheet(isPresented: $showsPrivacy) { PrivacyView() }
    }

    private var choose: some View {
        VStack(spacing: Spacing.md) {
            providers([.apple, .google])
            PrimaryButton(title: "Continue with email") { go(.email) }
            Button("How Stór uses your data") { showsPrivacy = true }
                .storText(14)
                .foregroundStyle(Color.storSecondaryLabel)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    private var emailStep: some View {
        VStack(spacing: Spacing.lg) {
            AuthField(label: "Email", text: $email, keyboard: .emailAddress, content: .username)
            PrimaryButton(title: appState.isAuthenticating ? "One moment…" : "Continue",
                          isEnabled: trimmedEmail.contains("@") && !appState.isAuthenticating) {
                Task { await checkEmail() }
            }
            back(to: .choose)
        }
    }

    private func passwordStep(isNew: Bool) -> some View {
        VStack(spacing: Spacing.lg) {
            Text(trimmedEmail)
                .storText(15)
                .foregroundStyle(Color.storSecondaryLabel)
                .frame(maxWidth: .infinity, alignment: .leading)
            AuthField(label: isNew ? "Create a password" : "Password", text: $password, isSecure: true,
                      content: isNew ? .newPassword : .password)
            if isNew {
                Text("Use at least 8 characters.")
                    .storText(14)
                    .foregroundStyle(Color.storSecondaryLabel)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            PrimaryButton(title: appState.isAuthenticating ? "One moment…" : isNew ? "Create account" : "Sign in",
                          isEnabled: (isNew ? password.count >= 8 : !password.isEmpty) && !appState.isAuthenticating) {
                Task {
                    if isNew {
                        await appState.signUp(email: trimmedEmail, password: password)
                    } else {
                        await appState.signIn(email: trimmedEmail, password: password)
                    }
                }
            }
            back(to: .email)
        }
    }

    private func providerStep(_ method: SignInMethod) -> some View {
        VStack(spacing: Spacing.lg) {
            Text("\(trimmedEmail) signs in with \(method == .apple ? "Apple" : "Google").")
                .storText(15)
                .foregroundStyle(Color.storSecondaryLabel)
                .frame(maxWidth: .infinity, alignment: .leading)
            providers([method])
            back(to: .email)
        }
    }

    private func providers(_ methods: [SignInMethod]) -> some View {
        ProviderButtons(methods: methods) { method, token, _ in
            await appState.signIn(provider: method, idToken: token)
        } onFailure: { appState.authError = $0 }
    }

    private func back(to target: Step) -> some View {
        Button {
            password = ""
            go(target)
        } label: {
            Label("Back", systemImage: "chevron.left")
        }
        .storText(15)
        .foregroundStyle(Color.storSecondaryLabel)
        .frame(maxWidth: .infinity, minHeight: 44)
    }

    private func checkEmail() async {
        switch await appState.lookUpEmail(trimmedEmail) {
        case .new: go(.password(isNew: true))
        case .existing(.password): go(.password(isNew: false))
        case .existing(let method): go(.provider(method))
        case nil: break
        }
    }

    private func go(_ next: Step) {
        appState.authError = nil
        step = next
    }
}

/// A labelled field for the accent ground, where `storBackground` reads as ink.
struct AuthField: View {
    let label: String
    @Binding var text: String
    var isSecure = false
    var keyboard: UIKeyboardType = .default
    var content: UITextContentType?
    @State private var showsPassword = false
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            MonoLabel(label, size: 10.5, tracking: 0.14,
                      color: .storTertiaryLabel)

            HStack(spacing: Spacing.sm) {
                Group {
                    if isSecure && !showsPassword {
                        SecureField("", text: $text)
                    } else {
                        TextField("", text: $text)
                    }
                }
                .focused($isFocused)
                .accessibilityLabel(label)
                .submitLabel(.done)
                .onSubmit { isFocused = false }

                if isSecure {
                    Button {
                        let wasFocused = isFocused
                        showsPassword.toggle()
                        if wasFocused {
                            Task { @MainActor in
                                await Task.yield()
                                isFocused = true
                            }
                        }
                    } label: {
                        Image(systemName: showsPassword ? "eye.slash" : "eye")
                            .font(.body)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(showsPassword ? "Hide password" : "Show password")
                }
            }
            .storText(15)
            .foregroundStyle(Color.storInk)
            .tint(Color.storAccent)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(keyboard)
            .textContentType(content)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(minHeight: 50)
            .background(Color.storSurface)
            .clipShape(.rect(cornerRadius: Radius.md, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                    .strokeBorder(Color.storBorder, lineWidth: Stroke.hairline)
            }
        }
    }
}

#Preview {
    AuthView().environment(AppState())
}
