import Foundation
import Supabase

// Table `saved_movies`, see supabase/migrations.
private let savedMoviesTable = "saved_movies"
private let savedMoviesColumnId = "id"
private let savedMoviesColumnSavedAt = "saved_at"
private let savedMoviesPrimaryKey = "user_id,id"

/// Supabase does not accept shorter passwords for new accounts.
let minimumPasswordLength = 6

/// Test account from supabase/seed.sql.
let testAccountEmail = "test@test.test"
let testAccountPassword = "test"

private let missingSupabaseKeysMessage =
    "Missing Supabase keys. Add them to Config/Secrets.xcconfig."

struct SupabaseError: LocalizedError {
    let message: String

    var errorDescription: String? {
        return message
    }
}

/// One row of `saved_movies`. Without `user_id`, the database fills it in.
struct CloudSavedMovie: Codable, Equatable {
    let id: Int
    let title: String
    let overview: String
    let releaseDate: String
    let posterPath: String?
    let voteAverage: Double
    let genreIds: [Int]
    let savedAt: Date

    /// Column names are snake_case.
    enum CodingKeys: String, CodingKey {
        case id
        case title
        case overview
        case releaseDate = "release_date"
        case posterPath = "poster_path"
        case voteAverage = "vote_average"
        case genreIds = "genre_ids"
        case savedAt = "saved_at"
    }
}

// MARK: AI search

/// Edge Function in supabase/functions/movie-filters.
let supabaseFunctionMovieFilters = "movie-filters"

/// The body the movie-filters function expects.
struct MovieWishRequest: Encodable {
    let wish: String
}

/// The `{"message": "..."}` the movie-filters function sends with an error.
struct FunctionErrorAnswer: Decodable {
    let message: String
}

/// Asks the movie-filters function, which asks a language model on OpenRouter.
/// Only signed in users get an answer, at most 50 times a day.
func parseWishWithAI(_ wish: String) async throws
    -> MovieFilters
{
    let client = try await requireSupabaseClient()
    let options = FunctionInvokeOptions(
        body: MovieWishRequest(wish: wish))
    do {
        return try await client.functions.invoke(
            supabaseFunctionMovieFilters, options: options)
    } catch FunctionsError.httpError(let status, let data) {
        throw SupabaseError(
            message: functionErrorMessage(
                statusCode: status, data: data))
    }
}

/// The message of the function, like the daily limit, or the status code without one.
func functionErrorMessage(statusCode: Int, data: Data) -> String {
    let answer = try? JSONDecoder().decode(FunctionErrorAnswer.self, from: data)
    let message = answer?.message ?? ""
    if message.isEmpty {
        return "The AI search failed with status \(statusCode)."
    }
    return message
}

// MARK: Client

/// One client for the whole app, created with the first request.
@MainActor
private var supabaseClient: SupabaseClient?

@MainActor
private func requireSupabaseClient() throws -> SupabaseClient {
    if let supabaseClient {
        return supabaseClient
    }
    let anonKey = supabaseAnonKey()
    guard let projectAddress = URL(string: supabaseURL()), projectAddress.host() != nil else {
        throw SupabaseError(message: missingSupabaseKeysMessage)
    }
    if anonKey.isEmpty {
        throw SupabaseError(message: missingSupabaseKeysMessage)
    }
    let client = SupabaseClient(supabaseURL: projectAddress, supabaseKey: anonKey)
    supabaseClient = client
    return client
}

// MARK: Account

/// Email of the user from the session in the keychain, "" when nobody is signed in.
/// Works without the network.
@MainActor
func supabaseSignedInEmail() -> String {
    guard let client = try? requireSupabaseClient() else {
        return ""
    }
    return client.auth.currentUser?.email ?? ""
}

func signInToSupabase(email: String, password: String) async throws -> String {
    let client = try await requireSupabaseClient()
    let session = try await client.auth.signIn(email: email, password: password)
    return session.user.email ?? email
}

/// "" when the account waits for the email confirmation, so there is no session yet.
func signUpToSupabase(email: String, password: String) async throws -> String {
    let client = try await requireSupabaseClient()
    let response = try await client.auth.signUp(email: email, password: password)
    guard let session = response.session else {
        return ""
    }
    return session.user.email ?? email
}

/// A server error is skipped, so signing out works without the network too.
func signOutOfSupabase() async throws {
    let client = try await requireSupabaseClient()
    try? await client.auth.signOut()
}

@MainActor
let supabaseAccountService = AccountService(
    signedInEmail: supabaseSignedInEmail,
    signIn: signInToSupabase,
    signUp: signUpToSupabase,
    signOut: signOutOfSupabase
)

// MARK: Saved movies

/// Rows of the signed in user, newest first. RLS returns only their rows.
func fetchCloudSavedMovies() async throws -> [CloudSavedMovie] {
    let client = try await requireSupabaseClient()
    let allRows = client.from(savedMoviesTable).select()
    let newestFirst = allRows.order(savedMoviesColumnSavedAt, ascending: false)
    let cloudMovies: [CloudSavedMovie] = try await newestFirst.execute().value
    return cloudMovies
}

/// Adds the rows. A movie the account already has stays as it is.
func uploadCloudSavedMovies(_ cloudMovies: [CloudSavedMovie]) async throws {
    if cloudMovies.isEmpty {
        return
    }
    let client = try await requireSupabaseClient()
    try await client
        .from(savedMoviesTable)
        .upsert(
            cloudMovies,
            onConflict: savedMoviesPrimaryKey,
            returning: .minimal,
            ignoreDuplicates: true
        )
        .execute()
}

func removeCloudSavedMovie(movieId: Int) async throws {
    let client = try await requireSupabaseClient()
    try await client
        .from(savedMoviesTable)
        .delete(returning: .minimal)
        .eq(savedMoviesColumnId, value: movieId)
        .execute()
}

@MainActor
let supabaseSavedMoviesCloud = SavedMoviesCloud(
    fetchMovies: fetchCloudSavedMovies,
    uploadMovies: uploadCloudSavedMovies,
    removeMovie: removeCloudSavedMovie
)
