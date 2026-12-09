import Foundation

struct TMDBMoviePage: Decodable {
    let results: [Movie]
}

struct TMDBError: Error, LocalizedError {
    let message: String

    var errorDescription: String? { message }
}

func tmdbURL(path: String, parameters: [URLQueryItem]) -> URL? {
    var components = URLComponents()
    components.scheme = "https"
    components.host = "api.themoviedb.org"
    components.path = path
    components.queryItems = parameters
    return components.url
}

func tmdbPopularURL(apiKey: String) -> URL? {
    tmdbURL(path: "/3/movie/popular", parameters: [URLQueryItem(name: "api_key", value: apiKey)])
}

func tmdbSearchURL(query: String, genreId: Int, apiKey: String) -> URL? {
    var items = [URLQueryItem(name: "api_key", value: apiKey), URLQueryItem(name: "query", value: query)]
    if genreId != noGenreId {
        items.append(URLQueryItem(name: "with_genres", value: String(genreId)))
    }
    return tmdbURL(path: "/3/search/movie", parameters: items)
}

func decodeTMDBMovies(_ data: Data) throws -> [Movie] {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let page = try decoder.decode(TMDBMoviePage.self, from: data)
    return page.results
}

func checkTMDBResponse(_ response: URLResponse) throws {
    guard let httpResponse = response as? HTTPURLResponse else { return }
    if httpResponse.statusCode == 401 {
        throw TMDBError(message: "API key")
    }
    guard httpResponse.statusCode == 200 else {
        throw TMDBError(message: "HTTP \(httpResponse.statusCode)")
    }
}

func fetchPopularMovies() async throws -> [Movie] {
    let apiKey = tmdbAPIKey()
    guard !apiKey.isEmpty else {
        throw TMDBError(message: "Missing TMDB API key")
    }
    guard let url = tmdbPopularURL(apiKey: apiKey) else {
        throw TMDBError(message: "Invalid URL")
    }
    let (data, response) = try await URLSession.shared.data(from: url)
    try checkTMDBResponse(response)
    return try decodeTMDBMovies(data)
}

func searchTMDBMovies(query: String, genreId: Int) async throws -> [Movie] {
    let apiKey = tmdbAPIKey()
    guard !apiKey.isEmpty else {
        throw TMDBError(message: "Missing TMDB API key")
    }
    guard let url = tmdbSearchURL(query: query, genreId: genreId, apiKey: apiKey) else {
        throw TMDBError(message: "Invalid URL")
    }
    let (data, response) = try await URLSession.shared.data(from: url)
    try checkTMDBResponse(response)
    return try decodeTMDBMovies(data)
}
