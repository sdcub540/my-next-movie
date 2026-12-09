import SwiftUI

/// The Account tab: who is signed in, the sync state and signing out.
struct AccountView: View {
    let viewModel: AccountViewModel

    var body: some View {
        NavigationStack {
            form.navigationTitle("Account")
        }
    }

    private var form: some View {
        Form {
            Section("Signed in as") {
                Text(viewModel.signedInEmail)
            }
            Section("Saved movies") {
                syncStatus
            }
            Section {
                Button("Sign Out", role: .destructive, action: signOut)
            } footer: {
                Text("Your saved movies stay in your account and leave this device.")
            }
        }
    }

    @ViewBuilder
    private var syncStatus: some View {
        switch viewModel.syncState {
        case .idle, .loading:
            HStack(spacing: spacingMedium) {
                ProgressView()
                Text("Syncing with your account")
            }
        case .loaded:
            Label("In sync with your account", systemImage: symbolNameInSync)
        case .failed:
            Label(viewModel.syncErrorMessage, systemImage: symbolNameSyncFailed)
            Button("Try again", action: syncAgain)
        }
    }

    private func syncAgain() {
        Task { await viewModel.syncSavedMovies() }
    }

    private func signOut() {
        Task { await viewModel.signOut() }
    }
}

/// A view model for previews, without Supabase. Any email and password work.
@MainActor
func previewAccountViewModel(signedInEmail: String) -> AccountViewModel {
    let previewAccount = AccountService(
        signedInEmail: { signedInEmail },
        signIn: { email, _ in email },
        signUp: { email, _ in email },
        signOut: {}
    )
    return AccountViewModel(account: previewAccount, syncSavedMovies: {}, clearSavedMovies: {})
}

#Preview {
    AccountView(viewModel: previewAccountViewModel(signedInEmail: testAccountEmail))
}
