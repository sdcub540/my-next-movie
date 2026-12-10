import Foundation
import SwiftData

// TMDB REST API. See https://developer.themoviedb.org/docs
private let tmdbScheme = "https"
private let tmdbHost = "api.themoviedb.org"
private let tmdbPopularPath = "/3/movie/popular"
private let tmdbSearchPath = "/3/search/movie"
private let tmdbMovieDetailsPathPrefix = "/3/movie/"

private let tmdbParameterAPIKey = "api_key"
private let tmdbParameterQuery = "query"
private let tmdbParameterGenres = "with_genres"
private let tmdbParameterAppendToResponse = "append_to_response"
private let tmdbParameterPeople = "with_people"
private let tmdbParameterKeywords = "with_keywords"
private let tmdbParameterFromDate = "primary_release_date.gte"
private let tmdbParameterToDate = "primary_release_date.lte"

let tmdbPathDiscoverMovies = "/3/discover/movie"
let tmdbPathSearchPeople = "/3/search/person"
let tmdbPathSearchKeywords = "/3/search/keyword"
/// Returned by `decodeFirstTMDBId` when TMDB found nothing.
let noTMDBId = 0

/// `|` means any of the values, `,` means every value.
private let tmdbAnyOfSeparator = "|"
private let tmdbEveryOfSeparator = ","
private let firstDayOfYear = "-01-01"
private let lastDayOfYear = "-12-31"

/// Parts added to the movie details response, so one request brings everything.
let tmdbDetailsAppendedParts = "credits,videos,release_dates,watch/providers,recommendations"

let httpStatusOK = 200
let httpStatusUnauthorized = 401

// Keys of cached TMDB answers.
private let popularCacheKey = "popular"
private let movieDetailsCacheKeyPrefix = "movie/"

private let missingAPIKeyMessage = "Missing TMDB API key. Add it to Config/Secrets.xcconfig."
private let rejectedAPIKeyMessage =
    "TMDB rejected the API key. Check it in Config/Secrets.xcconfig."
private let invalidAddressMessage = "Could not build the TMDB address."

/// One page of a TMDB movie list.
struct TMDBMoviePage: Decodable {
    let results: [Movie]
}

/// One page of TMDB people or keywords. Only the ids are needed.
struct TMDBIdPage: Decodable {
    let results: [TMDBIdResult]
}

struct TMDBIdResult: Decodable {
    let id: Int
}

/// A TMDB request without the API key, so tests can check it without the network.
struct TMDBRequest: Equatable {
    let path: String
    let parameters: [URLQueryItem]
}

/// Any function that sends a TMDB request and returns the JSON.
typealias TMDBFetch =
    @MainActor (_ request: TMDBRequest) async throws -> Data

struct TMDBError: LocalizedError {
    let message: String

    var errorDescription: String? {
        return message
    }
}

/// TMDB address with `api_key` as the first parameter, then `parameters`.
func tmdbURL(path: String, parameters: [URLQueryItem], apiKey: String) -> URL? {
    var addressParts = URLComponents()
    addressParts.scheme = tmdbScheme
    addressParts.host = tmdbHost
    addressParts.path = path
    addressParts.queryItems = [URLQueryItem(name: tmdbParameterAPIKey, value: apiKey)] + parameters
    return addressParts.url
}

func tmdbPopularURL(apiKey: String) -> URL? {
    return tmdbURL(path: tmdbPopularPath, parameters: [], apiKey: apiKey)
}

/// With text: `/search/movie` with `query`. Without text: `/discover/movie` with `with_genres`.
func tmdbSearchURL(query: String, genreId: Int, apiKey: String) -> URL? {
    let trimmedQuery = query.trimmingCharacters(in: .whitespaces)
    if trimmedQuery.isEmpty {
        let genreParameter = URLQueryItem(name: tmdbParameterGenres, value: String(genreId))
        return tmdbURL(path: tmdbPathDiscoverMovies, parameters: [genreParameter], apiKey: apiKey)
    }
    let queryParameter = URLQueryItem(name: tmdbParameterQuery, value: trimmedQuery)
    return tmdbURL(path: tmdbSearchPath, parameters: [queryParameter], apiKey: apiKey)
}

func tmdbMovieDetailsURL(movieId: Int, apiKey: String) -> URL? {
    let appendParameter = URLQueryItem(
        name: tmdbParameterAppendToResponse,
        value: tmdbDetailsAppendedParts
    )
    let detailsPath = tmdbMovieDetailsPathPrefix + String(movieId)
    return tmdbURL(path: detailsPath, parameters: [appendParameter], apiKey: apiKey)
}

func decodeTMDBMovies(_ data: Data) throws -> [Movie] {
    return try makeTMDBDecoder().decode(TMDBMoviePage.self, from: data).results
}

func decodeTMDBMovieDetails(_ data: Data) throws -> MovieDetails {
    return try makeTMDBDecoder().decode(MovieDetails.self, from: data)
}

/// TMDB JSON keys are snake_case, Swift fields camelCase.
private func makeTMDBDecoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return decoder
}

/// `URLSession` does not throw for 401 or 404, so the status code is checked here.
func checkTMDBResponse(_ response: URLResponse) throws {
    let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
    if statusCode == httpStatusUnauthorized {
        throw TMDBError(message: rejectedAPIKeyMessage)
    }
    if statusCode != httpStatusOK {
        throw TMDBError(message: "TMDB request failed with status \(statusCode).")
    }
}

func fetchPopularMovies() async throws -> [Movie] {
    let apiKey = try requireTMDBAPIKey()
    let data = try await fetchTMDBData(tmdbPopularURL(apiKey: apiKey))
    return try decodeTMDBMovies(data)
}

/// `/search/movie` cannot filter by genre, so the found movies are filtered here.
func searchTMDBMovies(query: String, genreId: Int) async throws -> [Movie] {
    let apiKey = try requireTMDBAPIKey()
    let searchAddress = tmdbSearchURL(query: query, genreId: genreId, apiKey: apiKey)
    let foundMovies = try decodeTMDBMovies(try await fetchTMDBData(searchAddress))
    return filterMovies(foundMovies, query: "", genreId: genreId)
}

func fetchMovieDetails(movieId: Int) async throws -> MovieDetails {
    let apiKey = try requireTMDBAPIKey()
    let data = try await fetchTMDBData(tmdbMovieDetailsURL(movieId: movieId, apiKey: apiKey))
    return try decodeTMDBMovieDetails(data)
}

func fetchTMDBRequest(_ request: TMDBRequest) async throws
    -> Data
{
    let apiKey = try requireTMDBAPIKey()
    let address = tmdbURL(
        path: request.path,
        parameters: request.parameters, apiKey: apiKey)
    return try await fetchTMDBData(address)
}

func searchTMDBMoviesByFilters(_ filters: MovieFilters) async throws -> [Movie] {
    return try await searchMoviesByFilters(filters, fetch: fetchTMDBRequest)
}

/// With a title: `/search/movie`, then only movies with the genres and years.
/// Otherwise names become ids, all at once, and one `/discover/movie` finds the movies.
/// An unknown person or no filter at all finds nothing, because `/discover/movie`
/// without filters returns popular movies.
@MainActor
func searchMoviesByFilters(
    _ filters: MovieFilters,
    fetch: @escaping TMDBFetch
) async throws -> [Movie] {
    if !filters.title.isEmpty {
        let titleRequest = tmdbNameSearchRequest(path: tmdbSearchPath, name: filters.title)
        let foundMovies = try decodeTMDBMovies(try await fetch(titleRequest))
        return moviesMatchingFilters(foundMovies, filters)
    }
    async let personIds = lookUpTMDBIds(filters.people, path: tmdbPathSearchPeople, fetch: fetch)
    async let keywordIds = lookUpTMDBIds(
        filters.keywords, path: tmdbPathSearchKeywords, fetch: fetch)
    let foundPersonIds = try await personIds
    let foundKeywordIds = try await keywordIds.filter { keywordId in keywordId != noTMDBId }
    if foundPersonIds.contains(noTMDBId) {
        return []
    }
    let hasYears = filters.fromYear != noYear || filters.toYear != noYear
    if filters.genreIds.isEmpty && foundPersonIds.isEmpty && foundKeywordIds.isEmpty
        && !hasYears
    {
        return []
    }
    let discoverRequest = tmdbDiscoverRequest(
        filters, personIds: foundPersonIds, keywordIds: foundKeywordIds)
    return try decodeTMDBMovies(try await fetch(discoverRequest))
}

/// `/discover/movie` with any of the genres and keywords, every person,
/// and whole years from January 1 to December 31.
func tmdbDiscoverRequest(
    _ filters: MovieFilters,
    personIds: [Int],
    keywordIds: [Int]
) -> TMDBRequest {
    var parameters: [URLQueryItem] = []
    if !filters.genreIds.isEmpty {
        let genres = joinedIds(filters.genreIds, separator: tmdbAnyOfSeparator)
        parameters.append(URLQueryItem(name: tmdbParameterGenres, value: genres))
    }
    if !personIds.isEmpty {
        let people = joinedIds(personIds, separator: tmdbEveryOfSeparator)
        parameters.append(URLQueryItem(name: tmdbParameterPeople, value: people))
    }
    if !keywordIds.isEmpty {
        let keywords = joinedIds(keywordIds, separator: tmdbAnyOfSeparator)
        parameters.append(URLQueryItem(name: tmdbParameterKeywords, value: keywords))
    }
    if filters.fromYear != noYear {
        let fromDate = String(filters.fromYear) + firstDayOfYear
        parameters.append(URLQueryItem(name: tmdbParameterFromDate, value: fromDate))
    }
    if filters.toYear != noYear {
        let toDate = String(filters.toYear) + lastDayOfYear
        parameters.append(URLQueryItem(name: tmdbParameterToDate, value: toDate))
    }
    return TMDBRequest(path: tmdbPathDiscoverMovies, parameters: parameters)
}

/// Searches a person, a keyword or a movie title by name.
func tmdbNameSearchRequest(path: String, name: String) -> TMDBRequest {
    let queryParameter = URLQueryItem(name: tmdbParameterQuery, value: name)
    return TMDBRequest(path: path, parameters: [queryParameter])
}

/// The id of the first result, the best match. `noTMDBId` when there are no results.
func decodeFirstTMDBId(_ data: Data) throws -> Int {
    let page = try makeTMDBDecoder().decode(TMDBIdPage.self, from: data)
    return page.results.first?.id ?? noTMDBId
}

/// Ids of the names in the same order, `noTMDBId` for a name TMDB does not know.
/// Every name is looked up at the same time.
private func lookUpTMDBIds(
    _ names: [String],
    path: String,
    fetch: @escaping TMDBFetch
) async throws -> [Int] {
    return try await withThrowingTaskGroup(of: (Int, Int).self) { group in
        for (position, name) in names.enumerated() {
            group.addTask {
                let data = try await fetch(tmdbNameSearchRequest(path: path, name: name))
                return (position, try decodeFirstTMDBId(data))
            }
        }
        var ids = Array(repeating: noTMDBId, count: names.count)
        for try await (position, foundId) in group {
            ids[position] = foundId
        }
        return ids
    }
}

private func joinedIds(_ ids: [Int], separator: String) -> String {
    return ids.map(String.init).joined(separator: separator)
}

/// Like `fetchPopularMovies`, but shows the last answer when TMDB cannot be reached.
@MainActor
func loadPopularMovies(cache: ModelContext) async throws -> [Movie] {
    let apiKey = try requireTMDBAPIKey()
    let data = try await fetchWithCacheFallback(cache, key: popularCacheKey) {
        try await fetchTMDBData(tmdbPopularURL(apiKey: apiKey))
    }
    return try decodeTMDBMovies(data)
}

/// Like `fetchMovieDetails`, but shows the last answer when TMDB cannot be reached.
@MainActor
func loadTMDBMovieDetails(movieId: Int, cache: ModelContext) async throws -> MovieDetails {
    let apiKey = try requireTMDBAPIKey()
    let cacheKey = movieDetailsCacheKeyPrefix + String(movieId)
    let data = try await fetchWithCacheFallback(cache, key: cacheKey) {
        try await fetchTMDBData(tmdbMovieDetailsURL(movieId: movieId, apiKey: apiKey))
    }
    return try decodeTMDBMovieDetails(data)
}

private func requireTMDBAPIKey() throws -> String {
    let apiKey = tmdbAPIKey()
    if apiKey.isEmpty {
        throw TMDBError(message: missingAPIKeyMessage)
    }
    return apiKey
}

/// Sends the request, checks the status code and returns the JSON.
private func fetchTMDBData(_ address: URL?) async throws -> Data {
    guard let address else {
        throw TMDBError(message: invalidAddressMessage)
    }
    let (data, response) = try await URLSession.shared.data(from: address)
    try checkTMDBResponse(response)
    return data
}
