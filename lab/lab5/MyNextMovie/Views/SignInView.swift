import SwiftUI

private let headerSymbolSize: CGFloat = 56
private let signInFormMaxWidth: CGFloat = 400

/// The first screen of the app: signing in or creating an account.
struct SignInView: View {
    @Bindable var viewModel: AccountViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: spacingExtraLarge) {
                header
                fields
                buttons
                status
            }
            .frame(maxWidth: signInFormMaxWidth)
            .padding(.horizontal)
            .padding(.top, spacingHuge)
            .frame(maxWidth: .infinity)
        }
        .onAppear(perform: fillTestAccount)
    }

    private var header: some View {
        VStack(spacing: spacingSmall) {
            Image(systemName: symbolNameMovies)
                .font(.system(size: headerSymbolSize, weight: .light))
                .foregroundStyle(.secondary)
            Text("My Next Movie")
                .font(.system(.largeTitle, design: .serif, weight: .bold))
            Text("Sign in to keep your saved movies on every device.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var fields: some View {
        VStack(spacing: spacingMedium) {
            TextField("Email", text: $viewModel.email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SecureField("Password", text: $viewModel.password)
                .textContentType(.password)
                .onSubmit(signInFromKeyboard)
        }
        .textFieldStyle(.roundedBorder)
    }

    private var buttons: some View {
        VStack(spacing: spacingMedium) {
            Button(action: signIn) {
                Text("Sign In").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!viewModel.canSignIn)
            Button(action: signUp) {
                Text("Create Account").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(!viewModel.canSignUp)
        }
        .controlSize(.large)
    }

    private var status: some View {
        statusContent
            .font(.footnote)
            .multilineTextAlignment(.center)
    }

    /// Progress, an error, a request to confirm the email, or the password rule.
    @ViewBuilder
    private var statusContent: some View {
        if viewModel.state == .loading {
            ProgressView()
        } else if viewModel.state == .failed {
            Text(viewModel.errorMessage).foregroundStyle(.red)
        } else if viewModel.isWaitingForEmailConfirmation {
            Text("Check your email and tap the link in it, then sign in.")
        } else {
            Text("A new account needs a password of \(minimumPasswordLength) or more characters.")
                .foregroundStyle(.secondary)
        }
    }

    private func signIn() {
        Task { await viewModel.signIn() }
    }

    private func signUp() {
        Task { await viewModel.signUp() }
    }

    /// Return in the password field signs in.
    private func signInFromKeyboard() {
        if viewModel.canSignIn {
            signIn()
        }
    }

    /// Debug builds fill in the test account, so signing in is one tap.
    /// Code in `#if DEBUG` does not get into the Release build at all.
    private func fillTestAccount() {
        #if DEBUG
            if viewModel.email.isEmpty {
                viewModel.email = testAccountEmail
            }
            if viewModel.password.isEmpty {
                viewModel.password = testAccountPassword
            }
        #endif
    }
}

#Preview {
    SignInView(viewModel: previewAccountViewModel(signedInEmail: ""))
}
