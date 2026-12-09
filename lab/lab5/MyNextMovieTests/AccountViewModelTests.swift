import Testing

@testable import MyNextMovie

private let testEmail = "anna@example.com"
private let shortPassword = "abc"
private let longPassword = "secret123"

/// Pretends to be the account in Supabase. Closures in `AccountService` read and change it.
private final class TestAccount {
    var signedInEmail = ""
    var isOffline = false
    var needsEmailConfirmation = false
    var isSyncFailing = false
    var syncCount = 0
    var clearCount = 0
    /// What happened, in order: "sync", "signOut", "clear".
    var events: [String] = []

    func signIn(_ email: String) throws -> String {
        if isOffline {
            throw NoConnection()
        }
        signedInEmail = email
        return email
    }

    func signUp(_ email: String) throws -> String {
        if needsEmailConfirmation {
            return ""
        }
        return try signIn(email)
    }

    func signOut() {
        signedInEmail = ""
        events.append("signOut")
    }

    func sync() throws {
        syncCount += 1
        events.append("sync")
        if isSyncFailing {
            throw NoConnection()
        }
    }

    func clear() {
        clearCount += 1
        events.append("clear")
    }
}

@MainActor
private func makeViewModel(_ testAccount: TestAccount) -> AccountViewModel {
    let account = AccountService(
        signedInEmail: { testAccount.signedInEmail },
        signIn: { email, _ in try testAccount.signIn(email) },
        signUp: { email, _ in try testAccount.signUp(email) },
        signOut: { testAccount.signOut() }
    )
    return AccountViewModel(
        account: account,
        syncSavedMovies: { try testAccount.sync() },
        clearSavedMovies: { testAccount.clear() }
    )
}

@MainActor
struct AccountViewModelTests {
    @Test func startsSignedOut() {
        let viewModel = makeViewModel(TestAccount())

        #expect(!viewModel.isSignedIn)
        #expect(viewModel.signedInEmail == "")
    }

    @Test func newAccountNeedsLongEnoughPassword() {
        let viewModel = makeViewModel(TestAccount())
        viewModel.email = testEmail
        viewModel.password = shortPassword

        #expect(viewModel.canSignIn)
        #expect(!viewModel.canSignUp)

        viewModel.password = longPassword
        #expect(viewModel.canSignUp)
    }

    @Test func signInTrimsEmailClearsPasswordAndSyncs() async {
        let testAccount = TestAccount()
        let viewModel = makeViewModel(testAccount)
        viewModel.email = "  \(testEmail) "
        viewModel.password = shortPassword

        await viewModel.signIn()

        #expect(viewModel.isSignedIn)
        #expect(viewModel.signedInEmail == testEmail)
        #expect(testAccount.signedInEmail == testEmail)
        #expect(viewModel.password == "")
        #expect(testAccount.syncCount == 1)
    }

    @Test func showsErrorWhenSignInFails() async {
        let testAccount = TestAccount()
        testAccount.isOffline = true
        let viewModel = makeViewModel(testAccount)
        viewModel.email = testEmail
        viewModel.password = shortPassword

        await viewModel.signIn()

        #expect(viewModel.state == .failed)
        #expect(viewModel.errorMessage == "No connection")
        #expect(!viewModel.isSignedIn)
    }

    @Test func signUpSignsInWhenNoConfirmationIsNeeded() async {
        let viewModel = makeViewModel(TestAccount())
        viewModel.email = testEmail
        viewModel.password = longPassword

        await viewModel.signUp()

        #expect(viewModel.isSignedIn)
        #expect(!viewModel.isWaitingForEmailConfirmation)
    }

    @Test func signUpWaitsForEmailConfirmation() async {
        let testAccount = TestAccount()
        testAccount.needsEmailConfirmation = true
        let viewModel = makeViewModel(testAccount)
        viewModel.email = testEmail
        viewModel.password = longPassword

        await viewModel.signUp()

        #expect(viewModel.isWaitingForEmailConfirmation)
        #expect(!viewModel.isSignedIn)
        #expect(testAccount.syncCount == 0)
    }

    @Test func userFromLastTimeIsSignedInAtOnce() {
        let testAccount = TestAccount()
        testAccount.signedInEmail = testEmail

        let viewModel = makeViewModel(testAccount)

        #expect(viewModel.isSignedIn)
        #expect(viewModel.signedInEmail == testEmail)
    }

    @Test func doesNotSyncWhenSignedOut() async {
        let testAccount = TestAccount()
        let viewModel = makeViewModel(testAccount)

        await viewModel.syncSavedMovies()

        #expect(testAccount.syncCount == 0)
        #expect(viewModel.syncState == .idle)
    }

    @Test func showsErrorWhenSyncFails() async {
        let testAccount = TestAccount()
        testAccount.signedInEmail = testEmail
        testAccount.isSyncFailing = true
        let viewModel = makeViewModel(testAccount)

        await viewModel.syncSavedMovies()

        #expect(viewModel.syncState == .failed)
        #expect(viewModel.syncErrorMessage == "No connection")
    }

    @Test func syncWorksAgainAfterFailure() async {
        let testAccount = TestAccount()
        testAccount.signedInEmail = testEmail
        testAccount.isSyncFailing = true
        let viewModel = makeViewModel(testAccount)
        await viewModel.syncSavedMovies()

        testAccount.isSyncFailing = false
        await viewModel.syncSavedMovies()

        #expect(viewModel.syncState == .loaded)
        #expect(testAccount.syncCount == 2)
    }

    @Test func signOutSyncsThenClearsDevice() async {
        let testAccount = TestAccount()
        testAccount.signedInEmail = testEmail
        let viewModel = makeViewModel(testAccount)

        await viewModel.signOut()

        #expect(testAccount.events == ["sync", "signOut", "clear"])
        #expect(!viewModel.isSignedIn)
        #expect(testAccount.clearCount == 1)
    }
}
