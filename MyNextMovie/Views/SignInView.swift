import SwiftUI

struct SignInView: View {
    @State private var email = ""
    @State private var password = ""
    @State private var isSigningIn = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                VStack(spacing: 12) {
                    TextField("Email", text: $email)
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.never)

                    SecureField("Password", text: $password)
                        .textFieldStyle(.roundedBorder)
                }
                .padding()

                Button(action: signIn) {
                    if isSigningIn {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Text("Sign In")
                    }
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(.blue)
                .foregroundColor(.white)
                .cornerRadius(8)
                .disabled(isSigningIn || email.isEmpty || password.isEmpty)
                .padding()

                Spacer()
            }
            .navigationTitle("Sign In")
        }
    }

    private func signIn() {
        isSigningIn = true
        Task {
            do {
                _ = try await AccountService.shared.signIn(email: email, password: password)
            } catch {
                isSigningIn = false
            }
        }
    }
}

#Preview {
    SignInView()
}
