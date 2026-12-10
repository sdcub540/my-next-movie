import Foundation
import Testing

@testable import MyNextMovie

private let testYear = 2026

private let keanuFilters = MovieFilters(
    genreIds: [genreIdComedy],
    fromYear: 1990,
    toYear: 1999,
    people: ["Keanu Reeves"],
    keywords: [],
    title: ""
)

/// Remembers what the view model asked for, so tests can check which search ran.
@MainActor
private final class SearchCalls {
    var filtersSearches: [MovieFilters] = []
    var textSearches: [String] = []
    var parsedWishes: [String] = []
}

/// The filters, or `NoConnection` for `nil`, like a model that is not reachable.
private func answerOrNoConnection(_ answer: MovieFilters?) throws -> MovieFilters {
    guard let answer else {
        throw NoConnection()
    }
    return answer
}

@MainActor
private func makeViewModel(
    calls: SearchCalls,
    parseWish: @escaping MovieWishParser,
    searchByFilters: FilteredMovieSearch? = nil
) -> WishSearchViewModel {
    return WishSearchViewModel(
        parseWish: parseWish,
        searchByFilters: searchByFilters ?? { filters in
            calls.filtersSearches.append(filters)
            return testMovies
        },
        searchByText: { query, _ in
            calls.textSearches.append(query)
            return [testMovies[0]]
        },
        currentYear: testYear
    )
}

@MainActor
struct WishSearchViewModelTests {
    @Test func searchesWithTheFiltersOfTheModel() async {
        let calls = SearchCalls()
        let viewModel = makeViewModel(calls: calls, parseWish: { _ in keanuFilters })
        viewModel.wish = "something light with Keanu from the 90s"

        await viewModel.search()

        #expect(viewModel.state == .loaded)
        #expect(viewModel.movies == testMovies)
        #expect(viewModel.filters == keanuFilters)
        #expect(calls.filtersSearches == [keanuFilters])
        #expect(calls.textSearches.isEmpty)
        #expect(!viewModel.isPlainSearch)
    }

    @Test func checksTheModelAnswerBeforeSearching() async {
        let calls = SearchCalls()
        let answer = MovieFilters(
            genreIds: [genreIdComedy, 99999],
            fromYear: 1999,
            toYear: 1990,
            people: [" Keanu Reeves "],
            keywords: [],
            title: ""
        )
        let viewModel = makeViewModel(calls: calls, parseWish: { _ in answer })
        viewModel.wish = "comedy with Keanu"

        await viewModel.search()

        #expect(calls.filtersSearches == [keanuFilters])
    }

    @Test func fallsBackToTextSearchWhenTheModelFails() async {
        let calls = SearchCalls()
        let viewModel = makeViewModel(calls: calls, parseWish: { _ in throw NoConnection() })
        viewModel.wish = "  matrix \n"

        await viewModel.search()

        #expect(calls.textSearches == ["matrix"])
        #expect(calls.filtersSearches.isEmpty)
        #expect(viewModel.isPlainSearch)
        #expect(viewModel.plainSearchReason == "No connection")
        #expect(viewModel.state == .loaded)
    }

    @Test func fallsBackToTextSearchWithoutFilters() async {
        let calls = SearchCalls()
        let viewModel = makeViewModel(calls: calls, parseWish: { _ in noMovieFilters })
        viewModel.wish = "matrix"

        await viewModel.search()

        #expect(calls.textSearches == ["matrix"])
        #expect(viewModel.isPlainSearch)
    }

    @Test func showsErrorWhenTheMovieSearchFails() async {
        let calls = SearchCalls()
        let viewModel = makeViewModel(
            calls: calls,
            parseWish: { _ in keanuFilters },
            searchByFilters: { _ in throw NoConnection() }
        )
        viewModel.wish = "comedy with Keanu"

        await viewModel.search()

        #expect(viewModel.state == .failed)
        #expect(viewModel.errorMessage == "No connection")
    }

    @Test func emptyWishDoesNothing() async {
        let calls = SearchCalls()
        let viewModel = makeViewModel(
            calls: calls,
            parseWish: { wish in
                calls.parsedWishes.append(wish)
                return keanuFilters
            })
        viewModel.wish = "  \n "

        await viewModel.search()

        #expect(viewModel.state == .idle)
        #expect(calls.parsedWishes.isEmpty)
        #expect(!viewModel.canSearch)
    }

    @Test func nextSearchForgetsThePlainSearchReason() async {
        let calls = SearchCalls()
        var answers: [MovieFilters?] = [nil, keanuFilters]
        let viewModel = makeViewModel(
            calls: calls,
            parseWish: { _ in try answerOrNoConnection(answers.removeFirst()) })
        viewModel.wish = "comedy with Keanu"
        await viewModel.search()

        await viewModel.search()

        #expect(!viewModel.isPlainSearch)
        #expect(viewModel.filters == keanuFilters)
    }
}
