import Foundation
import SwiftData

let maxSearchHistoryCount = 10

// Every function takes the context and the current date as parameters.
// The app passes its own context and `Date.now`, tests an in-memory database and fixed dates.

// MARK: Saved movies

/// Saved copies of the movie: an empty array or one copy.
@MainActor
func fetchSavedMovies(_ context: ModelContext, movieId: Int) -> [SavedMovie] {
    let descriptor = FetchDescriptor<SavedMovie>(
        predicate: #Predicate { savedMovie in savedMovie.movieId == movieId }
    )
    return (try? context.fetch(descriptor)) ?? []
}

@MainActor
func isMovieSaved(_ context: ModelContext, movieId: Int) -> Bool {
    return !fetchSavedMovies(context, movieId: movieId).isEmpty
}

/// Saves the movie, or removes it when it is already saved.
/// Removing a movie the account has leaves a `RemovedSavedMovie`, so the next sync
/// removes it from the account too. A movie the account never had goes without a mark.
@MainActor
func toggleSavedMovie(_ context: ModelContext, _ movie: Movie, now: Date) {
    let savedCopies = fetchSavedMovies(context, movieId: movie.id)
    if savedCopies.isEmpty {
        context.insert(SavedMovie(movie: movie, savedAt: now, isInCloud: false))
        return
    }
    for savedCopy in savedCopies {
        if savedCopy.isInCloud {
            addRemovalMark(context, movieId: savedCopy.movieId)
        }
        context.delete(savedCopy)
    }
}

/// Marks the movie as removed on this device, once.
@MainActor
func addRemovalMark(_ context: ModelContext, movieId: Int) {
    if fetchRemovalMarks(context, movieId: movieId).isEmpty {
        context.insert(RemovedSavedMovie(movieId: movieId))
    }
}

@MainActor
func fetchRemovalMarks(_ context: ModelContext, movieId: Int) -> [RemovedSavedMovie] {
    let descriptor = FetchDescriptor<RemovedSavedMovie>(
        predicate: #Predicate { removedMovie in removedMovie.movieId == movieId }
    )
    return (try? context.fetch(descriptor)) ?? []
}

/// After signing out: removes every saved movie and every removal mark from this device.
/// The account keeps its movies.
@MainActor
func clearSavedMovies(_ context: ModelContext) {
    let savedMovies = (try? context.fetch(FetchDescriptor<SavedMovie>())) ?? []
    for savedMovie in savedMovies {
        context.delete(savedMovie)
    }
    let removalMarks = (try? context.fetch(FetchDescriptor<RemovedSavedMovie>())) ?? []
    for removalMark in removalMarks {
        context.delete(removalMark)
    }
}

func movieFromSaved(_ savedMovie: SavedMovie) -> Movie {
    return Movie(
        id: savedMovie.movieId,
        title: savedMovie.title,
        overview: savedMovie.overview,
        releaseDate: savedMovie.releaseDate,
        posterPath: savedMovie.posterPath,
        voteAverage: savedMovie.voteAverage,
        genreIds: savedMovie.genreIds
    )
}

func moviesFromSaved(_ savedMovies: [SavedMovie]) -> [Movie] {
    var movies: [Movie] = []
    for savedMovie in savedMovies {
        movies.append(movieFromSaved(savedMovie))
    }
    return movies
}

// MARK: Search history

/// Remembers a submitted search. A query already in the history gets the new date
/// and moves to the top. Only `maxSearchHistoryCount` newest searches stay.
@MainActor
func recordSearch(_ context: ModelContext, query: String, now: Date) {
    let trimmedQuery = query.trimmingCharacters(in: .whitespaces)
    if trimmedQuery.isEmpty {
        return
    }
    let descriptor = FetchDescriptor<SearchHistoryEntry>(
        predicate: #Predicate { entry in entry.query == trimmedQuery }
    )
    let existingEntries = (try? context.fetch(descriptor)) ?? []
    if let existingEntry = existingEntries.first {
        existingEntry.searchedAt = now
    } else {
        context.insert(SearchHistoryEntry(query: trimmedQuery, searchedAt: now))
    }
    removeOldSearches(context)
}

/// Newest first, at most `maxSearchHistoryCount`.
@MainActor
func recentSearches(_ context: ModelContext) -> [SearchHistoryEntry] {
    return Array(allSearchesNewestFirst(context).prefix(maxSearchHistoryCount))
}

@MainActor
func clearSearchHistory(_ context: ModelContext) {
    for entry in allSearchesNewestFirst(context) {
        context.delete(entry)
    }
}

/// Keeps the `maxSearchHistoryCount` newest searches and removes the older ones.
/// `fetchOffset` skips objects that are not on disk yet, so the entries are counted here.
@MainActor
private func removeOldSearches(_ context: ModelContext) {
    let entries = allSearchesNewestFirst(context)
    for position in entries.indices {
        if position >= maxSearchHistoryCount {
            context.delete(entries[position])
        }
    }
}

/// Sorted in Swift, so entries changed since the last save are in the right place.
@MainActor
private func allSearchesNewestFirst(_ context: ModelContext) -> [SearchHistoryEntry] {
    let entries = (try? context.fetch(FetchDescriptor<SearchHistoryEntry>())) ?? []
    return entries.sorted { firstEntry, secondEntry in
        firstEntry.searchedAt > secondEntry.searchedAt
    }
}

// MARK: Response cache

/// Stores the JSON under the key. One key holds one answer, a new one replaces the old one.
@MainActor
func storeCachedResponse(_ context: ModelContext, key: String, data: Data, now: Date) {
    if let cachedResponse = fetchCachedResponses(context, key: key).first {
        cachedResponse.data = data
        cachedResponse.fetchedAt = now
        return
    }
    context.insert(CachedResponse(key: key, data: data, fetchedAt: now))
}

/// Stored JSON, empty `Data()` when there is none.
@MainActor
func cachedResponseData(_ context: ModelContext, key: String) -> Data {
    return fetchCachedResponses(context, key: key).first?.data ?? Data()
}

/// Fresh data from `fetch`, stored for later. When `fetch` fails, the stored data.
/// When nothing is stored either, the error from `fetch`.
@MainActor
func fetchWithCacheFallback(
    _ context: ModelContext,
    key: String,
    fetch: () async throws -> Data
) async throws -> Data {
    do {
        let freshData = try await fetch()
        storeCachedResponse(context, key: key, data: freshData, now: Date.now)
        return freshData
    } catch {
        let cachedData = cachedResponseData(context, key: key)
        if cachedData.isEmpty {
            throw error
        }
        return cachedData
    }
}

@MainActor
private func fetchCachedResponses(_ context: ModelContext, key: String) -> [CachedResponse] {
    let descriptor = FetchDescriptor<CachedResponse>(
        predicate: #Predicate { cachedResponse in cachedResponse.key == key }
    )
    return (try? context.fetch(descriptor)) ?? []
}
