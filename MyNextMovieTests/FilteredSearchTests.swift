import Foundation
import Testing

@testable import MyNextMovie

private let keanuId = 6384
private let sandraId = 18277
private let heistKeywordId = 10051

/// Pretends to be TMDB: records every request and answers with ready JSON.
/// Each answer waits a moment, so requests sent at once overlap.
@MainActor
private final class TestTMDB {
    var requests: [TMDBRequest] = []
    var personIds: [String: Int] = [:]
    var keywordIds: [String: Int] = [:]
    var movies: [Movie] = []
    private var requestsInFlight = 0
    private(set) var mostRequestsInFlight = 0

    func fetch(_ request: TMDBRequest) async throws -> Data {
        requests.append(request)
        requestsInFlight += 1
        mostRequestsInFlight = max(mostRequestsInFlight, requestsInFlight)
        try await Task.sleep(for: .milliseconds(50))
        requestsInFlight -= 1
        let name = request.parameters.first?.value ?? ""
        switch request.path {
        case tmdbPathSearchPeople:
            return idPage(personIds[name])
        case tmdbPathSearchKeywords:
            return idPage(keywordIds[name])
        default:
            return try moviePage(movies)
        }
    }

    var discoverRequests: [TMDBRequest] {
        return requests.filter { request in request.path == tmdbPathDiscoverMovies }
    }

    private func idPage(_ foundId: Int?) -> Data {
        guard let foundId else {
            return Data(#"{"results": []}"#.utf8)
        }
        return Data(#"{"results": [{"id": \#(foundId)}]}"#.utf8)
    }
}

private struct TestMoviePage: Encodable {
    let results: [Movie]
}

private func moviePage(_ movies: [Movie]) throws -> Data {
    let encoder = JSONEncoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    return try encoder.encode(TestMoviePage(results: movies))
}

private func makeFilters(
    genreIds: [Int] = [],
    fromYear: Int = noYear,
    toYear: Int = noYear,
    people: [String] = [],
    keywords: [String] = [],
    title: String = ""
) -> MovieFilters {
    return MovieFilters(
        genreIds: genreIds,
        fromYear: fromYear,
        toYear: toYear,
        people: people,
        keywords: keywords,
        title: title
    )
}

@MainActor
struct FilteredSearchTests {
    @Test func namesBecomeIdsInOneDiscoverRequest() async throws {
        let tmdb = TestTMDB()
        tmdb.personIds = ["Keanu Reeves": keanuId]
        tmdb.keywordIds = ["heist": heistKeywordId]
        tmdb.movies = testMovies
        let filters = makeFilters(
            genreIds: [genreIdAction], people: ["Keanu Reeves"], keywords: ["heist"])

        let found = try await searchMoviesByFilters(filters, fetch: tmdb.fetch)

        #expect(found == testMovies)
        let expected = tmdbDiscoverRequest(
            filters, personIds: [keanuId], keywordIds: [heistKeywordId])
        #expect(tmdb.discoverRequests == [expected])
    }

    @Test func looksUpEveryNameAtOnce() async throws {
        let tmdb = TestTMDB()
        tmdb.personIds = ["Keanu Reeves": keanuId, "Sandra Bullock": sandraId]
        tmdb.keywordIds = ["heist": heistKeywordId]
        let filters = makeFilters(
            people: ["Keanu Reeves", "Sandra Bullock"], keywords: ["heist"])

        _ = try await searchMoviesByFilters(filters, fetch: tmdb.fetch)

        #expect(tmdb.mostRequestsInFlight == 3)
        let discover = tmdb.discoverRequests.first
        #expect(discover?.parameters.first?.value == "\(keanuId),\(sandraId)")
    }

    @Test func unknownPersonFindsNothing() async throws {
        let tmdb = TestTMDB()
        tmdb.personIds = ["Keanu Reeves": keanuId]
        tmdb.movies = testMovies
        let filters = makeFilters(
            genreIds: [genreIdComedy], people: ["Keanu Reeves", "Nobody Known"])

        let found = try await searchMoviesByFilters(filters, fetch: tmdb.fetch)

        #expect(found.isEmpty)
        #expect(tmdb.discoverRequests.isEmpty)
    }

    @Test func onlyUnknownKeywordsFindNothing() async throws {
        let tmdb = TestTMDB()
        tmdb.movies = testMovies
        let filters = makeFilters(keywords: ["no such topic"])

        let found = try await searchMoviesByFilters(filters, fetch: tmdb.fetch)

        #expect(found.isEmpty)
        #expect(tmdb.discoverRequests.isEmpty)
    }

    @Test func unknownKeywordNextToGenreStillSearches() async throws {
        let tmdb = TestTMDB()
        tmdb.movies = testMovies
        let filters = makeFilters(genreIds: [genreIdComedy], keywords: ["no such topic"])

        let found = try await searchMoviesByFilters(filters, fetch: tmdb.fetch)

        #expect(found == testMovies)
        let expected = tmdbDiscoverRequest(filters, personIds: [], keywordIds: [])
        #expect(tmdb.discoverRequests == [expected])
    }

    @Test func titleSearchKeepsYearsAndGenres() async throws {
        let tmdb = TestTMDB()
        tmdb.movies = testMovies
        let filters = makeFilters(
            genreIds: [genreIdScienceFiction], fromYear: 1990, toYear: 1999, title: "Matrix")

        let found = try await searchMoviesByFilters(filters, fetch: tmdb.fetch)

        #expect(found.map(\.title) == ["The Matrix"])
        let expected = tmdbNameSearchRequest(path: "/3/search/movie", name: "Matrix")
        #expect(tmdb.requests == [expected])
    }
}

@MainActor
struct MoviesMatchingFiltersTests {
    @Test func withoutGenresAndYearsAllMatch() {
        let found = moviesMatchingFilters(testMovies, makeFilters(people: ["Keanu Reeves"]))

        #expect(found == testMovies)
    }

    @Test func anyOfTheGenresMatches() {
        let filters = makeFilters(genreIds: [genreIdDrama, genreIdCrime])

        let found = moviesMatchingFilters(testMovies, filters)

        let expected = testMovies.filter { movie in
            movie.genreIds.contains(genreIdDrama) || movie.genreIds.contains(genreIdCrime)
        }
        #expect(!found.isEmpty)
        #expect(found == expected)
    }

    @Test func movieWithoutYearDoesNotMatchYears() {
        let undated = Movie(
            id: 1, title: "Undated", overview: "", releaseDate: "", posterPath: nil,
            voteAverage: 0, genreIds: [])

        #expect(moviesMatchingFilters([undated], makeFilters(fromYear: 1990)).isEmpty)
        #expect(moviesMatchingFilters([undated], noMovieFilters) == [undated])
    }

    @Test func yearsIncludeBothEnds() {
        let filters = makeFilters(fromYear: 1994, toYear: 1999)

        let found = moviesMatchingFilters(testMovies, filters)

        #expect(found.map(\.title).contains("The Matrix"))
        #expect(found.map(\.title).contains("Pulp Fiction"))
        #expect(!found.map(\.title).contains("Inception"))
    }
}
