import Foundation
import Testing

@testable import MyNextMovie

/// The year the tests pretend it is, so they do not change with the calendar.
private let testYear = 2026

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

struct MovieFiltersValidationTests {
    @Test func keepsValidFilters() {
        let filters = makeFilters(
            genreIds: [genreIdComedy],
            fromYear: 1990,
            toYear: 1999,
            people: ["Keanu Reeves"],
            keywords: ["time travel"],
            title: "Speed"
        )

        #expect(validatedFilters(filters, currentYear: testYear) == filters)
    }

    @Test func dropsUnknownAndRepeatedGenres() {
        let filters = makeFilters(genreIds: [genreIdComedy, 12345, genreIdComedy, genreIdDrama])

        let checked = validatedFilters(filters, currentYear: testYear)

        #expect(checked.genreIds == [genreIdComedy, genreIdDrama])
    }

    @Test func keepsAtMostThreeOfEach() {
        let filters = makeFilters(
            genreIds: [genreIdAction, genreIdComedy, genreIdDrama, genreIdHorror],
            people: ["A", "B", "C", "D"],
            keywords: ["heist", "ghost", "robot", "space"]
        )

        let checked = validatedFilters(filters, currentYear: testYear)

        #expect(checked.genreIds == [genreIdAction, genreIdComedy, genreIdDrama])
        #expect(checked.people == ["A", "B", "C"])
        #expect(checked.keywords == ["heist", "ghost", "robot"])
    }

    @Test func dropsYearsOutOfRange() {
        let tooEarly = makeFilters(fromYear: 1500, toYear: testYear + yearsAheadOfToday + 1)
        let edges = makeFilters(
            fromYear: earliestMovieYear, toYear: testYear + yearsAheadOfToday)

        let checkedTooEarly = validatedFilters(tooEarly, currentYear: testYear)
        let checkedEdges = validatedFilters(edges, currentYear: testYear)

        #expect(checkedTooEarly.fromYear == noYear)
        #expect(checkedTooEarly.toYear == noYear)
        #expect(checkedEdges == edges)
    }

    @Test func swapsYearsInWrongOrder() {
        let filters = makeFilters(fromYear: 1999, toYear: 1990)

        let checked = validatedFilters(filters, currentYear: testYear)

        #expect(checked.fromYear == 1990)
        #expect(checked.toYear == 1999)
    }

    @Test func trimsAndDropsEmptyOrRepeatedNames() {
        let filters = makeFilters(
            people: ["  Keanu Reeves ", "", "keanu reeves", "Sandra Bullock"],
            keywords: [" ", "heist\n"],
            title: "  Speed "
        )

        let checked = validatedFilters(filters, currentYear: testYear)

        #expect(checked.people == ["Keanu Reeves", "Sandra Bullock"])
        #expect(checked.keywords == ["heist"])
        #expect(checked.title == "Speed")
    }

    @Test func emptyFiltersHaveNoFilter() {
        #expect(!hasAnyFilter(noMovieFilters))
        #expect(hasAnyFilter(makeFilters(toYear: 1999)))
        #expect(hasAnyFilter(makeFilters(title: "Speed")))
    }

    @Test func onlyUnknownGenresLeaveNoFilter() {
        let filters = makeFilters(genreIds: [1, 2, 3])

        let checked = validatedFilters(filters, currentYear: testYear)

        #expect(!hasAnyFilter(checked))
    }
}

struct MovieFiltersTextTests {
    @Test func summaryListsEveryFilter() {
        let filters = makeFilters(
            genreIds: [genreIdComedy],
            fromYear: 1990,
            toYear: 1999,
            people: ["Keanu Reeves"],
            keywords: ["heist"],
            title: "Speed"
        )

        let summary = filtersSummary(filters)

        #expect(summary == "Comedy · 1990–1999 · Keanu Reeves · heist · Speed")
        #expect(filtersSummary(noMovieFilters).isEmpty)
    }

    @Test func yearRangeTextCoversEveryCase() {
        #expect(yearRangeText(fromYear: 1990, toYear: 1999) == "1990\u{2013}1999")
        #expect(yearRangeText(fromYear: 1990, toYear: noYear) == "1990 or later")
        #expect(yearRangeText(fromYear: noYear, toYear: 1999) == "up to 1999")
        #expect(yearRangeText(fromYear: 1994, toYear: 1994) == "1994")
        #expect(yearRangeText(fromYear: noYear, toYear: noYear).isEmpty)
    }

    @Test func decodesAnswerOfTheFunction() throws {
        let json = """
            {"genreIds": [35], "fromYear": 1990, "toYear": 1999,
             "people": ["Keanu Reeves"], "keywords": [], "title": ""}
            """

        let filters = try JSONDecoder().decode(MovieFilters.self, from: Data(json.utf8))

        let expected = makeFilters(
            genreIds: [genreIdComedy], fromYear: 1990, toYear: 1999, people: ["Keanu Reeves"])
        #expect(filters == expected)
    }

    @Test func errorAnswerShowsItsMessage() {
        let limitAnswer = Data(#"{"message": "You can ask 50 times a day."}"#.utf8)

        let limitMessage = functionErrorMessage(statusCode: 429, data: limitAnswer)
        let otherMessage = functionErrorMessage(statusCode: 500, data: Data("oops".utf8))

        #expect(limitMessage == "You can ask 50 times a day.")
        #expect(otherMessage.contains("500"))
    }
}

struct DiscoverRequestTests {
    @Test func withoutFiltersHasNoParameters() {
        let request = tmdbDiscoverRequest(noMovieFilters, personIds: [], keywordIds: [])

        #expect(request == TMDBRequest(path: tmdbPathDiscoverMovies, parameters: []))
    }

    @Test func anyGenreAndKeywordButEveryPerson() {
        let filters = makeFilters(genreIds: [genreIdComedy, genreIdAction])

        let request = tmdbDiscoverRequest(filters, personIds: [6384, 18277], keywordIds: [1, 2])

        let expected = [
            URLQueryItem(name: "with_genres", value: "35|28"),
            URLQueryItem(name: "with_people", value: "6384,18277"),
            URLQueryItem(name: "with_keywords", value: "1|2"),
        ]
        #expect(request.parameters == expected)
    }

    @Test func yearsCoverWholeYears() {
        let filters = makeFilters(fromYear: 1990, toYear: 1999)

        let request = tmdbDiscoverRequest(filters, personIds: [], keywordIds: [])

        let expected = [
            URLQueryItem(name: "primary_release_date.gte", value: "1990-01-01"),
            URLQueryItem(name: "primary_release_date.lte", value: "1999-12-31"),
        ]
        #expect(request.parameters == expected)
    }

    @Test func nameSearchSendsTheName() {
        let request = tmdbNameSearchRequest(path: tmdbPathSearchPeople, name: "Keanu Reeves")

        let expected = TMDBRequest(
            path: tmdbPathSearchPeople,
            parameters: [URLQueryItem(name: "query", value: "Keanu Reeves")]
        )
        #expect(request == expected)
    }

    @Test func firstIdIsTheBestMatch() throws {
        let found = Data(#"{"results": [{"id": 6384}, {"id": 1}]}"#.utf8)
        let notFound = Data(#"{"results": []}"#.utf8)

        #expect(try decodeFirstTMDBId(found) == 6384)
        #expect(try decodeFirstTMDBId(notFound) == noTMDBId)
    }
}
