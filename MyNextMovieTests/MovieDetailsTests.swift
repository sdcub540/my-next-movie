import Foundation
import Testing

@testable import MyNextMovie

/// The Matrix: an actor without a photo, a director listed twice, an unofficial trailer
/// before the official one, an empty certification before "16" in Poland,
/// and in Poland one service to stream and one to rent.
private let matrixDetailsJSON = """
    {
      "id": 603,
      "tagline": "Believe the unbelievable.",
      "runtime": 136,
      "credits": {
        "cast": [
          {"id": 6384, "name": "Keanu Reeves", "character": "Neo", "profile_path": "/8RZL.jpg"},
          {"id": 9999, "name": "Unknown Agent", "character": "Agent", "profile_path": null}
        ],
        "crew": [
          {"id": 9340, "name": "Lana Wachowski", "job": "Director"},
          {"id": 9340, "name": "Lana Wachowski", "job": "Writer"},
          {"id": 9339, "name": "Lilly Wachowski", "job": "Director"},
          {"id": 9340, "name": "Lana Wachowski", "job": "Director"}
        ]
      },
      "videos": {
        "results": [
          {"key": "fanTrailer1", "site": "YouTube", "type": "Trailer", "official": false},
          {"key": "vKQi3bBA1y8", "site": "YouTube", "type": "Trailer", "official": true}
        ]
      },
      "release_dates": {
        "results": [
          {"iso_3166_1": "PL", "release_dates": [
            {"certification": "", "release_date": "1999-06-18T00:00:00.000Z", "type": 3},
            {"certification": "16", "release_date": "1999-11-05T00:00:00.000Z", "type": 4}
          ]},
          {"iso_3166_1": "US", "release_dates": [
            {"certification": "R", "release_date": "1999-03-31T00:00:00.000Z", "type": 3}
          ]}
        ]
      },
      "watch/providers": {
        "results": {
          "PL": {
            "link": "https://www.themoviedb.org/movie/603-the-matrix/watch?locale=PL",
            "flatrate": [
              {"provider_id": 119, "provider_name": "Amazon Prime Video", "logo_path": "/gMZd.png"}
            ],
            "rent": [
              {"provider_id": 2, "provider_name": "Apple TV", "logo_path": "/peURl.png"}
            ]
          }
        }
      },
      "recommendations": {
        "results": [
          {
            "id": 604,
            "title": "The Matrix Reloaded",
            "overview": "Neo and the rebels fight the machines.",
            "release_date": "2003-05-15",
            "poster_path": "/9TGHDvWrqKBzwDxDodHYXEmOE6J.jpg",
            "vote_average": 7.1,
            "genre_ids": [28, 878]
          }
        ]
      }
    }
    """

/// An announced movie: no runtime and empty lists.
private let announcedMovieDetailsJSON = """
    {
      "id": 1000,
      "tagline": "",
      "runtime": null,
      "credits": {"cast": [], "crew": []},
      "videos": {"results": []},
      "release_dates": {"results": []},
      "watch/providers": {"results": {}},
      "recommendations": {"results": []}
    }
    """

@MainActor
struct MovieDetailsDecodingTests {
    @Test func decodesTaglineAndRuntime() throws {
        let details = try decodeMatrixDetails()

        #expect(details.id == 603)
        #expect(details.tagline == "Believe the unbelievable.")
        #expect(details.runtime == 136)
    }

    @Test func decodesCastWithAndWithoutPhoto() throws {
        let cast = try decodeMatrixDetails().credits.cast

        #expect(cast[0].profilePath == "/8RZL.jpg")
        #expect(cast[1].profilePath == nil)
    }

    @Test func decodesWatchProvidersUnderSlashKey() throws {
        let polishProviders = try #require(decodeMatrixDetails().watchProviders.results["PL"])

        #expect(polishProviders.flatrate?.first?.providerName == "Amazon Prime Video")
        #expect(polishProviders.rent?.first?.providerId == 2)
        #expect(polishProviders.buy == nil)
    }

    @Test func decodesCountryCodeOfReleaseDates() throws {
        let details = try decodeMatrixDetails()

        #expect(details.releaseDates.results[0].countryCode == "PL")
    }

    @Test func decodesRecommendationsAsMovies() throws {
        let recommendedMovies = try decodeMatrixDetails().recommendations.results

        #expect(recommendedMovies.count == 1)
        #expect(recommendedMovies[0].title == "The Matrix Reloaded")
        #expect(recommendedMovies[0].genreIds == [genreIdAction, genreIdScienceFiction])
    }

    @Test func decodesAnnouncedMovieWithoutRuntime() throws {
        let details = try decodeTMDBMovieDetails(Data(announcedMovieDetailsJSON.utf8))

        #expect(details.runtime == nil)
        #expect(formattedRuntime(details) == "")
        #expect(!hasWatchProviders(watchProviders(details, regionCode: "PL")))
    }
}

@MainActor
struct MovieDetailsTests {
    @Test func runtimeInHoursAndMinutes() {
        #expect(formattedRuntime(makeMovieDetails(runtime: 136)) == "2h 16m")
        #expect(formattedRuntime(makeMovieDetails(runtime: 120)) == "2h 0m")
    }

    @Test func runtimeUnderAnHourHasOnlyMinutes() {
        #expect(formattedRuntime(makeMovieDetails(runtime: 45)) == "45m")
    }

    @Test func runtimeIsEmptyWhenUnknown() {
        #expect(formattedRuntime(makeMovieDetails(runtime: nil)) == "")
        #expect(formattedRuntime(makeMovieDetails(runtime: 0)) == "")
    }

    @Test func directorsAreListedOnceEach() throws {
        #expect(directorNames(try decodeMatrixDetails()) == "Lana Wachowski, Lilly Wachowski")
    }

    @Test func directorsAreEmptyWithoutDirector() {
        let writerOnly = makeMovieDetails(crew: [CrewMember(id: 1, name: "Writer", job: "Writer")])

        #expect(directorNames(writerOnly) == "")
    }

    @Test func certificationSkipsEmptyOnes() throws {
        let details = try decodeMatrixDetails()

        #expect(ageCertification(details, regionCode: "PL") == "16")
        #expect(ageCertification(details, regionCode: "US") == "R")
    }

    @Test func certificationIsEmptyForOtherCountry() throws {
        #expect(ageCertification(try decodeMatrixDetails(), regionCode: "DE") == "")
    }

    @Test func officialTrailerWins() throws {
        #expect(trailerKey(try decodeMatrixDetails()) == "vKQi3bBA1y8")
    }

    @Test func unofficialTrailerWhenNoOfficial() {
        let details = makeMovieDetails(videos: [
            Video(key: "teaser", site: "YouTube", type: "Teaser", official: true),
            Video(key: "fanTrailer", site: "YouTube", type: "Trailer", official: false),
        ])

        #expect(trailerKey(details) == "fanTrailer")
    }

    @Test func trailerOnOtherSiteIsSkipped() {
        let details = makeMovieDetails(videos: [
            Video(key: "vimeoTrailer", site: "Vimeo", type: "Trailer", official: true)
        ])

        #expect(trailerKey(details) == "")
        #expect(trailerURL(details) == nil)
        #expect(!hasTrailer(details))
    }

    @Test func trailerURLPointsToYouTube() throws {
        let details = try decodeMatrixDetails()

        #expect(trailerURL(details) == URL(string: "https://www.youtube.com/watch?v=vKQi3bBA1y8"))
        #expect(hasTrailer(details))
    }

    @Test func factsLineAddsRuntimeAndCertification() throws {
        let factsLine = movieFactsLine(testMovies[0], try decodeMatrixDetails(), regionCode: "PL")

        #expect(factsLine == "1999 · ★ 8.2 · 2h 16m · 16")
    }

    @Test func factsLineBeforeDetailsLoad() {
        let factsLine = movieFactsLine(testMovies[0], emptyMovieDetails, regionCode: "PL")

        #expect(factsLine == "1999 · ★ 8.2")
    }

    @Test func profileURLIsNilWithoutPhoto() throws {
        let cast = try decodeMatrixDetails().credits.cast

        #expect(profileURL(cast[0]) == URL(string: "https://image.tmdb.org/t/p/w185/8RZL.jpg"))
        #expect(profileURL(cast[1]) == nil)
    }
}

private func decodeMatrixDetails() throws -> MovieDetails {
    return try decodeTMDBMovieDetails(Data(matrixDetailsJSON.utf8))
}

func makeMovieDetails(
    runtime: Int? = nil,
    videos: [Video] = [],
    crew: [CrewMember] = [],
    releaseDates: [CountryReleaseDates] = []
) -> MovieDetails {
    return MovieDetails(
        id: 1,
        tagline: "",
        runtime: runtime,
        credits: Credits(cast: [], crew: crew),
        videos: VideoList(results: videos),
        releaseDates: ReleaseDateList(results: releaseDates),
        watchProviders: WatchProviderList(results: [:]),
        recommendations: TMDBMoviePage(results: [])
    )
}

/// November 6, 2026, the day the tests pretend is today.
private let inCinemasToday = Date(timeIntervalSince1970: 1_793_923_200)

@MainActor
struct InCinemasTests {
    @Test func recentCinemaPremiereIsInCinemas() {
        let details = makeReleaseDetails(
            country: "PL", releaseDate: "2026-10-17T00:00:00.000Z", type: 3)

        #expect(isInCinemas(details, regionCode: "PL", today: inCinemasToday))
    }

    @Test func limitedReleaseCountsToo() {
        let details = makeReleaseDetails(
            country: "PL", releaseDate: "2026-11-01T00:00:00.000Z", type: 2)

        #expect(isInCinemas(details, regionCode: "PL", today: inCinemasToday))
    }

    @Test func oldPremiereIsNotInCinemas() {
        // 43 days before today.
        let details = makeReleaseDetails(
            country: "PL", releaseDate: "2026-09-24T00:00:00.000Z", type: 3)

        #expect(!isInCinemas(details, regionCode: "PL", today: inCinemasToday))
    }

    @Test func futurePremiereIsNotInCinemasYet() {
        let details = makeReleaseDetails(
            country: "PL", releaseDate: "2026-11-20T00:00:00.000Z", type: 3)

        #expect(!isInCinemas(details, regionCode: "PL", today: inCinemasToday))
        #expect(daysSinceReleaseDay("2026-11-20T00:00:00.000Z", today: inCinemasToday) == -1)
    }

    @Test func digitalReleaseIsNotCinema() {
        let details = makeReleaseDetails(
            country: "PL", releaseDate: "2026-10-30T00:00:00.000Z", type: 4)

        #expect(!isInCinemas(details, regionCode: "PL", today: inCinemasToday))
    }

    @Test func premiereInAnotherCountryDoesNotCount() {
        let details = makeReleaseDetails(
            country: "US", releaseDate: "2026-10-30T00:00:00.000Z", type: 3)

        #expect(!isInCinemas(details, regionCode: "PL", today: inCinemasToday))
    }

    @Test func unreadableDateIsNotInCinemas() {
        let details = makeReleaseDetails(country: "PL", releaseDate: "soon", type: 3)

        #expect(!isInCinemas(details, regionCode: "PL", today: inCinemasToday))
        #expect(daysSinceReleaseDay("soon", today: inCinemasToday) == -1)
    }
}

private func makeReleaseDetails(country: String, releaseDate: String, type: Int) -> MovieDetails {
    let release = ReleaseDate(certification: "", releaseDate: releaseDate, type: type)
    return makeMovieDetails(
        releaseDates: [CountryReleaseDates(countryCode: country, releaseDates: [release])]
    )
}
