import SwiftUI

/// The gate in front of onboarding. Apple, Google or the email itself decides whether this is a new
/// account, which carries on into setup, or an existing one, which lands in the app.
struct AuthView: View {
    @Environment(AppState.self) private var appState

    private enum Step: Equatable { case choose, email, password, code(isNew: Bool), provider(SignInMethod) }

    @State private var step = Step.choose
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var legal: Legal?

    private enum Legal: String, Identifiable { case privacy, terms; var id: String { rawValue } }

    /// Text on the glow and green, where the app's usual greys disappear.
    private let onGlow = Color(red: 0.98, green: 0.96, blue: 0.92)

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(spacing: 0) {
            if case .code(let isNew) = step {
                // Two fields and a keyboard leave no room for the wordmark, and small phones need to scroll.
                ScrollView {
                    VStack(spacing: Spacing.lg) {
                        codeStep(isNew: isNew)
                        errorText
                    }
                }
                .defaultScrollAnchor(.bottom)
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                // Keeps scrolled text clear of the Back button.
                .padding(.top, 56)
            } else {
                wordmark
                VStack(spacing: Spacing.lg) {
                    switch step {
                    case .choose: choose
                    case .email: emailStep
                    case .password: passwordStep
                    case .provider(let method): providerStep(method)
                    case .code: EmptyView()
                    }
                    errorText
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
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

    private var wordmark: some View {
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
    }

    @ViewBuilder private var errorText: some View {
        if let error = appState.authError {
            Text(error)
                .storText(14)
                .foregroundStyle(Color.storNegative)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The backdrop behind this ranges from green to cream, so red needs its own ground.
                .background(Color.storSurface, in: .rect(cornerRadius: Radius.md, style: .continuous))
        }
    }

    private var choose: some View {
        VStack(spacing: Spacing.md) {
            // shortcut: no Apple button, as the server rejects Apple until APPLE_BUNDLE_ID is set. Add .apple back then.
            providers([.google])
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

    private var passwordStep: some View {
        VStack(spacing: Spacing.lg) {
            HStack {
                Text(trimmedEmail).storText(15).foregroundStyle(onGlow)
                Spacer()
                glowButton("Forgot password?") { await sendCode(isNew: false) }
                    .accessibilityIdentifier("auth.forgot")
            }
            AuthField(label: "Password", labelColor: onGlow.opacity(0.75), text: $password, isSecure: true, content: .password)
            let ready = !password.isEmpty && !appState.isAuthenticating
            PrimaryButton(title: appState.isAuthenticating ? "One moment…" : "Sign in") {
                Task { await appState.signIn(email: trimmedEmail, password: password) }
            }
            .disabled(!ready)
            .opacity(ready ? 1 : 0.5)
        }
    }

    /// The emailed code and a new password, which either opens an account or gets back into one.
    private func codeStep(isNew: Bool) -> some View {
        VStack(spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("Check your email")
                    .font(.system(size: 30, weight: .semibold, design: .serif))
                    .accessibilityAddTraits(.isHeader)
                Text("We’ve sent an 8-digit code to \(trimmedEmail). It expires in 10 minutes.")
                    .storText(15)
                    .fixedSize(horizontal: false, vertical: true)
                glowButton("Send a new code") { await sendCode(isNew: isNew) }
            }
            .foregroundStyle(onGlow)
            .frame(maxWidth: .infinity, alignment: .leading)
            AuthField(label: "Code", labelColor: onGlow.opacity(0.75), text: $code, keyboard: .numberPad, content: .oneTimeCode)
                .onChange(of: code) { code = String(code.filter(\.isNumber).prefix(8)) }
            AuthField(label: "New password, 8 characters or more", labelColor: onGlow.opacity(0.75), text: $password, isSecure: true,
                      content: .newPassword)
            let ready = code.count == 8 && password.count >= 8 && !appState.isAuthenticating
            PrimaryButton(title: appState.isAuthenticating ? "One moment…" : isNew ? "Create account" : "Save and sign in") {
                Task {
                    if isNew {
                        await appState.signUp(email: trimmedEmail, code: code, password: password)
                    } else {
                        await appState.resetPassword(email: trimmedEmail, code: code, password: password)
                    }
                }
            }
            .disabled(!ready)
            .opacity(ready ? 1 : 0.5)
        }
    }

    /// Sits above the fields, where the backdrop stays dark enough to read with or without the keyboard.
    private func glowButton(_ title: String, action: @escaping () async -> Void) -> some View {
        Button(title) { Task { await action() } }
            .storText(15, weight: .semibold)
            .underline()
            .foregroundStyle(onGlow)
            .frame(minHeight: 44)
            .disabled(appState.isAuthenticating)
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
                code = ""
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
        case .password, .provider, .code(isNew: true): .email
        case .code(isNew: false): .password
        }
    }

    private func checkEmail() async {
        switch await appState.lookUpEmail(trimmedEmail) {
        case .new: await sendCode(isNew: true)
        case .existing(.password): go(.password)
        case .existing(let method): go(.provider(method))
        case nil: break
        }
    }

    private func sendCode(isNew: Bool) async {
        guard await appState.requestCode(for: trimmedEmail, isNew: isNew) else { return }
        let notice = appState.authError
        password = ""
        code = ""
        go(.code(isNew: isNew))
        appState.authError = notice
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

#if DEBUG
#Preview {
    AuthView().environment(AppState())
}
#endif
