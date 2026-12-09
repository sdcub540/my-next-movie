import Foundation

struct AccountRequest {
    let email: String
    let password: String
}

@MainActor
final class AccountService {
    static let shared = AccountService()

    private(set) var signedInEmail: String?

    func signIn(email: String, password: String) async throws -> String {
        guard !email.isEmpty, !password.isEmpty else {
            throw NSError(domain: "Account", code: -1, userInfo: [NSLocalizedDescriptionKey: "Email and password required"])
        }
        signedInEmail = email
        return email
    }

    func signUp(email: String, password: String) async throws -> String {
        guard !email.isEmpty, !password.isEmpty else {
            throw NSError(domain: "Account", code: -1, userInfo: [NSLocalizedDescriptionKey: "Email and password required"])
        }
        signedInEmail = email
        return email
    }

    func signOut() async throws {
        signedInEmail = nil
    }
}
