import Foundation
import Testing

@testable import MyNextMovie

private let popularMoviesJSON = """
    {
      "page": 1,
      "results": [
        {
          "id": 603,
          "title": "The Matrix",
          "overview": "A hacker learns that the world is a simulation.",
          "release_date": "1999-03-31",
          "poster_path": "/f89U3ADr1oiB1s9GkdPOEpXUk5H.jpg",
          "vote_average": 8.2,
          "genre_ids": [28, 878]
        },
        {
          "id": 1,
          "title": "No Poster",
          "overview": "",
          "release_date": "",
          "poster_path": null,
          "vote_average": 0,
          "genre_ids": []
        }
      ]
    }
    """

private let tmdbErrorJSON = """
    {"status_code": 7, "status_message": "Invalid API key"}
    """

private let testAPIKey = "test-key"

@MainActor
struct TMDBTests {
    @Test func decodesSnakeCaseKeys() throws {
        let movies = try decodeTMDBMovies(Data(popularMoviesJSON.utf8))

        #expect(movies.count == 2)
        #expect(movies[0].releaseDate == "1999-03-31")
        #expect(movies[0].posterPath == "/f89U3ADr1oiB1s9GkdPOEpXUk5H.jpg")
        #expect(movies[0].voteAverage == 8.2)
        #expect(movies[0].genreIds == [genreIdAction, genreIdScienceFiction])
    }

    @Test func decodesMissingPosterAsNil() throws {
        let movies = try decodeTMDBMovies(Data(popularMoviesJSON.utf8))

        #expect(movies[1].posterPath == nil)
    }

    @Test func decodingFailsForOtherJSON() {
        #expect(throws: DecodingError.self) {
            try decodeTMDBMovies(Data(tmdbErrorJSON.utf8))
        }
    }

    @Test func popularURLHasAPIKey() {
        let popularAddress = tmdbPopularURL(apiKey: testAPIKey)

        #expect(
            popularAddress?.absoluteString
                == "https://api.themoviedb.org/3/movie/popular?api_key=test-key"
        )
    }

    @Test func searchWithTextUsesSearchEndpoint() throws {
        let searchURL = try #require(
            tmdbSearchURL(query: "matrix", genreId: noGenreId, apiKey: testAPIKey)
        )

        #expect(searchURL.path() == "/3/search/movie")
        #expect(queryValue(searchURL, "query") == "matrix")
    }

    @Test func searchWithGenreOnlyUsesDiscoverEndpoint() throws {
        let searchURL = try #require(
            tmdbSearchURL(query: "  ", genreId: genreIdAnimation, apiKey: testAPIKey)
        )

        #expect(searchURL.path() == "/3/discover/movie")
        #expect(queryValue(searchURL, "with_genres") == String(genreIdAnimation))
        #expect(queryValue(searchURL, "query") == nil)
    }

    @Test func searchTextIsPercentEncoded() throws {
        let searchURL = try #require(
            tmdbSearchURL(query: "pan tadeusz", genreId: noGenreId, apiKey: testAPIKey)
        )

        #expect(searchURL.absoluteString.contains("query=pan%20tadeusz"))
    }

    @Test func detailsURLAppendsEveryPart() throws {
        let detailsURL = try #require(tmdbMovieDetailsURL(movieId: 603, apiKey: testAPIKey))
        let appendedParts = queryValue(detailsURL, "append_to_response") ?? ""

        #expect(detailsURL.path() == "/3/movie/603")
        #expect(queryValue(detailsURL, "api_key") == testAPIKey)
        for part in ["credits", "videos", "release_dates", "watch/providers", "recommendations"] {
            #expect(appendedParts.split(separator: ",").contains(Substring(part)))
        }
    }

    @Test func okResponsePasses() throws {
        try checkTMDBResponse(try makeResponse(statusCode: 200))
    }

    @Test func unauthorizedResponseMentionsAPIKey() throws {
        let response = try makeResponse(statusCode: 401)

        #expect(throws: TMDBError.self) {
            try checkTMDBResponse(response)
        }
        let thrownError = tmdbErrorThrown { try checkTMDBResponse(response) }

        #expect(thrownError?.message.contains("API key") == true)
    }

    @Test func otherErrorResponseShowsStatus() throws {
        let response = try makeResponse(statusCode: 404)

        #expect(throws: TMDBError.self) {
            try checkTMDBResponse(response)
        }
        let thrownError = tmdbErrorThrown { try checkTMDBResponse(response) }

        #expect(thrownError?.message.contains("404") == true)
    }
}

/// The TMDBError thrown by `body`, nil when it throws nothing or another error.
/// (`#expect(throws:)` returns the error only in Swift 6.1 and later.)
private func tmdbErrorThrown(_ body: () throws -> Void) -> TMDBError? {
    do {
        try body()
        return nil
    } catch {
        return error as? TMDBError
    }
}

/// A response with any status code, as if TMDB sent it.
private func makeResponse(statusCode: Int) throws -> HTTPURLResponse {
    let address = try #require(tmdbPopularURL(apiKey: testAPIKey))
    let response = HTTPURLResponse(
        url: address,
        statusCode: statusCode,
        httpVersion: nil,
        headerFields: nil
    )
    return try #require(response)
}

/// Value of the address parameter with the given name, nil when there is none.
private func queryValue(_ address: URL, _ parameterName: String) -> String? {
    let parameters = URLComponents(url: address, resolvingAgainstBaseURL: false)?.queryItems ?? []
    for parameter in parameters {
        if parameter.name == parameterName {
            return parameter.value
        }
    }
    return nil
}
