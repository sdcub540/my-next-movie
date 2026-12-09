import SwiftUI

struct AccountView: View {
    @State private var showSignIn = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if let email = AccountService.shared.signedInEmail {
                    VStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.system(size: 60))
                            .foregroundColor(.blue)

                        Text(email)
                            .font(.headline)
                    }

                    Button("Sign Out") {
                        Task {
                            try? await AccountService.shared.signOut()
                        }
                    }
                    .foregroundColor(.red)
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.badge.exclamationmark")
                            .font(.system(size: 60))
                            .foregroundColor(.gray)

                        Text("Not Signed In")
                            .font(.headline)
                    }

                    NavigationLink(destination: SignInView()) {
                        Text("Sign In")
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(.blue)
                            .foregroundColor(.white)
                            .cornerRadius(8)
                    }
                }

                Spacer()
            }
            .padding()
            .navigationTitle("Account")
        }
    }
}

#Preview {
    AccountView()
}
