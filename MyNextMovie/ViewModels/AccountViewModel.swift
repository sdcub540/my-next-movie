import Foundation
import Observation

/// State of the account: signing in, creating an account, syncing saved movies, signing out.
/// Gets every request as a function, so it knows nothing about Supabase.
@MainActor
@Observable
final class AccountViewModel {
    var email = ""
    var password = ""

    /// Empty when nobody is signed in.
    private(set) var signedInEmail = ""
    private(set) var state = LoadState.idle
    private(set) var errorMessage = ""
    private(set) var isWaitingForEmailConfirmation = false
    private(set) var syncState = LoadState.idle
    private(set) var syncErrorMessage = ""

    private let account: AccountService
    private let syncWithAccount: () async throws -> Void
    private let clearDevice: @MainActor () -> Void

    private var isSyncing = false
    private var isSyncRequestedAgain = false

    init(
        account: AccountService,
        syncSavedMovies: @escaping () async throws -> Void,
        clearSavedMovies: @escaping @MainActor () -> Void
    ) {
        self.account = account
        self.syncWithAccount = syncSavedMovies
        self.clearDevice = clearSavedMovies
        // Read at once, so a signed in user never sees the sign in screen, not even for a moment.
        self.signedInEmail = account.signedInEmail()
    }

    var isSignedIn: Bool {
        return !signedInEmail.isEmpty
    }

    var canSignIn: Bool {
        return !trimmedEmail.isEmpty && !password.isEmpty && state != .loading
    }

    var canSignUp: Bool {
        return canSignIn && password.count >= minimumPasswordLength
    }

    func signIn() async {
        await submit(account.signIn)
    }

    func signUp() async {
        await submit(account.signUp)
    }

    /// Syncs saved movies with the account. Does nothing when nobody is signed in.
    /// A sync asked for during another one runs right after it, never at the same time.
    func syncSavedMovies() async {
        if !isSignedIn {
            return
        }
        if isSyncing {
            isSyncRequestedAgain = true
            return
        }
        isSyncing = true
        repeat {
            isSyncRequestedAgain = false
            await syncOnce()
        } while isSyncRequestedAgain && isSignedIn
        isSyncing = false
    }

    /// Sends the last changes first, then signs out and clears the saved movies on this device.
    func signOut() async {
        await syncSavedMovies()
        try? await account.signOut()
        signedInEmail = ""
        state = .idle
        syncState = .idle
        isWaitingForEmailConfirmation = false
        clearDevice()
    }

    private var trimmedEmail: String {
        return email.trimmingCharacters(in: .whitespaces)
    }

    /// Signing in and creating an account take the same path with a different request.
    private func submit(_ request: AccountRequest) async {
        state = .loading
        isWaitingForEmailConfirmation = false
        email = trimmedEmail
        do {
            let resultEmail = try await request(email, password)
            password = ""
            state = .loaded
            await finishSubmit(resultEmail)
        } catch {
            errorMessage = error.localizedDescription
            state = .failed
        }
    }

    /// An empty email means the account waits for the confirmation link.
    private func finishSubmit(_ resultEmail: String) async {
        if resultEmail.isEmpty {
            isWaitingForEmailConfirmation = true
            return
        }
        signedInEmail = resultEmail
        await syncSavedMovies()
    }

    private func syncOnce() async {
        syncState = .loading
        do {
            try await syncWithAccount()
            syncState = .loaded
        } catch {
            syncErrorMessage = error.localizedDescription
            syncState = .failed
        }
    }
}
