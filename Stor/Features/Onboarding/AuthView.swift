import SwiftUI

/// The gate in front of onboarding. Apple, Google or the email itself decides whether this is a new
/// account, which carries on into setup, or an existing one, which lands in the app.
struct AuthView: View {
    @Environment(AppState.self) private var appState

    private enum Step: Equatable { case choose, email, password(isNew: Bool), provider(SignInMethod) }

    @State private var step = Step.choose
    @State private var email = ""
    @State private var password = ""
    @State private var legal: Legal?

    private enum Legal: String, Identifiable { case privacy, terms; var id: String { rawValue } }

    /// Text on the glow and green, where the app's usual greys disappear.
    private let onGlow = Color(red: 0.98, green: 0.96, blue: 0.92)

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: Spacing.sm) {
                // Lit from below by the backdrop: cream fading to a faint warm tint, with a soft halo rather than a grey shadow.
                Text("stór")
                    .font(.system(size: 64, weight: .semibold, design: .serif))
                    .tracking(-0.5)
                    .foregroundStyle(LinearGradient(colors: [onGlow, Color(red: 0.96, green: 0.91, blue: 0.80)],
                                                    startPoint: .top, endPoint: .bottom))
                    .shadow(color: Color(red: 0.96, green: 0.78, blue: 0.45).opacity(0.18), radius: 20)
                    .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                    .accessibilityAddTraits(.isHeader)
                Text("Money, together.")
                    .font(.system(size: 19, weight: .regular, design: .serif).italic())
                    .foregroundStyle(onGlow.opacity(0.78))
            }
            .padding(.top, 56)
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
        .overlay(alignment: .topLeading) { backButton }
        .background { AuthBackdrop() }
        .animation(.easeInOut(duration: 0.25), value: step)
        .sheet(item: $legal) { page in
            switch page {
            case .privacy: PrivacyView().preferredColorScheme(.light)
            case .terms: TermsView().preferredColorScheme(.light)
            }
        }
    }

    private var choose: some View {
        VStack(spacing: Spacing.md) {
            providers([.apple, .google])
            PrimaryButton(title: "Continue with email") { go(.email) }
            HStack(spacing: Spacing.lg) {
                Button("Privacy Policy") { legal = .privacy }
                Text("·").accessibilityHidden(true)
                Button("Terms of Service") { legal = .terms }
            }
            .storText(14)
            .foregroundStyle(Color.storSecondaryLabel)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    private var emailStep: some View {
        VStack(spacing: Spacing.lg) {
            AuthField(label: "Email", labelColor: onGlow.opacity(0.75), text: $email, keyboard: .emailAddress, content: .username)
            let ready = trimmedEmail.contains("@") && !appState.isAuthenticating
            PrimaryButton(title: appState.isAuthenticating ? "One moment…" : "Continue") {
                Task { await checkEmail() }
            }
            .disabled(!ready)
            .opacity(ready ? 1 : 0.5)
        }
    }

    private func passwordStep(isNew: Bool) -> some View {
        VStack(spacing: Spacing.lg) {
            Text(trimmedEmail)
                .storText(15)
                .foregroundStyle(onGlow)
                .frame(maxWidth: .infinity, alignment: .leading)
            AuthField(label: isNew ? "Create a password" : "Password", labelColor: onGlow.opacity(0.75), text: $password, isSecure: true,
                      content: isNew ? .newPassword : .password)
            if isNew {
                Text("Use at least 8 characters.")
                    .storText(14)
                    .foregroundStyle(onGlow.opacity(0.8))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            let ready = (isNew ? password.count >= 8 : !password.isEmpty) && !appState.isAuthenticating
            PrimaryButton(title: appState.isAuthenticating ? "One moment…" : isNew ? "Create account" : "Sign in") {
                Task {
                    if isNew {
                        await appState.signUp(email: trimmedEmail, password: password)
                    } else {
                        await appState.signIn(email: trimmedEmail, password: password)
                    }
                }
            }
            .disabled(!ready)
            .opacity(ready ? 1 : 0.5)
        }
    }

    private func providerStep(_ method: SignInMethod) -> some View {
        VStack(spacing: Spacing.lg) {
            Text("\(trimmedEmail) signs in with \(method == .apple ? "Apple" : "Google").")
                .storText(15)
                .foregroundStyle(onGlow)
                .frame(maxWidth: .infinity, alignment: .leading)
            providers([method])
        }
    }

    private func providers(_ methods: [SignInMethod]) -> some View {
        ProviderButtons(methods: methods) { method, token, _ in
            await appState.signIn(provider: method, idToken: token)
        } onFailure: { appState.authError = $0 }
    }

    /// Top-left, over the green, so it never lands on the paper-coloured part of the backdrop.
    @ViewBuilder private var backButton: some View {
        if let target = backTarget {
            Button {
                password = ""
                go(target)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(onGlow)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.14), in: .circle)
            }
            .accessibilityLabel("Back")
            .padding(.leading, Spacing.lg)
            .padding(.top, Spacing.xs)
        }
    }

    private var backTarget: Step? {
        switch step {
        case .choose: nil
        case .email: .choose
        case .password, .provider: .email
        }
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
    var labelColor: Color = .storTertiaryLabel
    @Binding var text: String
    var isSecure = false
    var keyboard: UIKeyboardType = .default
    var content: UITextContentType?
    @State private var showsPassword = false
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            MonoLabel(label, size: 10.5, tracking: 0.14,
                      color: labelColor)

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
