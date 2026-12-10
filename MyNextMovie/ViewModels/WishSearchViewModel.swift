import Foundation
import Observation

private let noFiltersReason = "The AI found no filters, so these are title results."

/// "I'm in the mood for..." search: a language model turns the sentence into filters,
/// TMDB finds the movies. When the model fails, the sentence is searched as a title.
@MainActor
@Observable
final class WishSearchViewModel {
    var wish = ""
    private(set) var state = LoadState.idle
    private(set) var movies: [Movie] = []
    private(set) var errorMessage = ""
    /// The filters of the last search, after `validatedFilters`.
    private(set) var filters = noMovieFilters
    /// Why the last search was a plain title search. Empty after a search by filters.
    private(set) var plainSearchReason = ""

    private let parseWish: MovieWishParser
    private let searchByFilters: FilteredMovieSearch
    private let searchByText: MovieSearch
    private let currentYear: Int

    init(
        parseWish: @escaping MovieWishParser,
        searchByFilters: @escaping FilteredMovieSearch,
        searchByText: @escaping MovieSearch,
        currentYear: Int = yearOfToday()
    ) {
        self.parseWish = parseWish
        self.searchByFilters = searchByFilters
        self.searchByText = searchByText
        self.currentYear = currentYear
    }

    var isPlainSearch: Bool {
        return !plainSearchReason.isEmpty
    }

    var canSearch: Bool {
        return !trimmedWish.isEmpty && state != .loading
    }

    func search() async {
        let wishToSearch = trimmedWish
        if wishToSearch.isEmpty {
            return
        }
        state = .loading
        filters = noMovieFilters
        plainSearchReason = ""
        let modelFilters = await askModel(wishToSearch)
        do {
            if isPlainSearch {
                movies = try await searchByText(wishToSearch, noGenreId)
            } else {
                filters = modelFilters
                movies = try await searchByFilters(modelFilters)
            }
            state = .loaded
        } catch {
            errorMessage = error.localizedDescription
            state = .failed
        }
    }

    /// The checked filters of the model. Sets `plainSearchReason` when there are none.
    private func askModel(_ wishToSearch: String) async -> MovieFilters {
        do {
            let answer = try await parseWish(wishToSearch)
            let checkedFilters = validatedFilters(answer, currentYear: currentYear)
            if !hasAnyFilter(checkedFilters) {
                plainSearchReason = noFiltersReason
            }
            return checkedFilters
        } catch {
            plainSearchReason = error.localizedDescription
            return noMovieFilters
        }
    }

    private var trimmedWish: String {
        return wish.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
