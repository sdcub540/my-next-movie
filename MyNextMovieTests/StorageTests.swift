import Foundation
import SwiftData
import Testing

@testable import MyNextMovie

/// A fresh, empty database in memory. Keep the container in a variable until the test ends.
@MainActor
func makeTestContainer() throws -> ModelContainer {
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    return try ModelContainer(for: Schema(storedModelTypes), configurations: [configuration])
}

/// A fixed date `minutes` after the start of 1970, so tests know which date is newer.
func testDate(minutes: Int) -> Date {
    return Date(timeIntervalSince1970: 0).addingTimeInterval(TimeInterval(60 * minutes))
}

@MainActor
struct SavedMovieTests {
    @Test func toggleSavesThenRemoves() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let matrix = testMovies[0]

        toggleSavedMovie(context, matrix, now: testDate(minutes: 1))
        #expect(isMovieSaved(context, movieId: matrix.id))

        toggleSavedMovie(context, matrix, now: testDate(minutes: 2))
        #expect(!isMovieSaved(context, movieId: matrix.id))
    }

    @Test func savedCopyKeepsEveryField() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let interstellar = testMovies[2]

        toggleSavedMovie(context, interstellar, now: testDate(minutes: 1))
        let savedMovies = try context.fetch(FetchDescriptor<SavedMovie>())

        #expect(moviesFromSaved(savedMovies) == [interstellar])
    }

    @Test func removingMovieTheAccountHasLeavesAMark() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let matrix = testMovies[0]
        context.insert(SavedMovie(movie: matrix, savedAt: testDate(minutes: 1), isInCloud: true))

        toggleSavedMovie(context, matrix, now: testDate(minutes: 2))

        #expect(!isMovieSaved(context, movieId: matrix.id))
        #expect(fetchRemovalMarks(context, movieId: matrix.id).count == 1)
    }

    @Test func removingMovieOnlyOnDeviceLeavesNoMark() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let matrix = testMovies[0]

        toggleSavedMovie(context, matrix, now: testDate(minutes: 1))
        toggleSavedMovie(context, matrix, now: testDate(minutes: 2))

        #expect(!isMovieSaved(context, movieId: matrix.id))
        #expect(try context.fetchCount(FetchDescriptor<RemovedSavedMovie>()) == 0)
    }

    @Test func clearRemovesMoviesAndMarks() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let savedAt = testDate(minutes: 1)
        context.insert(SavedMovie(movie: testMovies[0], savedAt: savedAt, isInCloud: true))
        toggleSavedMovie(context, testMovies[0], now: testDate(minutes: 2))
        toggleSavedMovie(context, testMovies[1], now: testDate(minutes: 3))

        clearSavedMovies(context)

        #expect(try context.fetchCount(FetchDescriptor<SavedMovie>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<RemovedSavedMovie>()) == 0)
    }
}

@MainActor
struct SearchHistoryTests {
    @Test func newestSearchComesFirst() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        recordSearch(context, query: "matrix", now: testDate(minutes: 1))
        recordSearch(context, query: "alien", now: testDate(minutes: 2))

        #expect(queriesOf(recentSearches(context)) == ["alien", "matrix"])
    }

    @Test func repeatedSearchMovesToTop() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        recordSearch(context, query: "matrix", now: testDate(minutes: 1))
        recordSearch(context, query: "alien", now: testDate(minutes: 2))
        recordSearch(context, query: "matrix", now: testDate(minutes: 3))

        #expect(queriesOf(recentSearches(context)) == ["matrix", "alien"])
    }

    @Test func emptyAndSpacesAreNotRecorded() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        recordSearch(context, query: "", now: testDate(minutes: 1))
        recordSearch(context, query: "   ", now: testDate(minutes: 2))
        recordSearch(context, query: "  dune  ", now: testDate(minutes: 3))

        #expect(queriesOf(recentSearches(context)) == ["dune"])
    }

    @Test func keepsOnlyRecentSearches() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let searchCount = 13

        for minute in 1...searchCount {
            recordSearch(context, query: "search \(minute)", now: testDate(minutes: minute))
        }

        let storedCount = try context.fetchCount(FetchDescriptor<SearchHistoryEntry>())
        #expect(storedCount == maxSearchHistoryCount)
        #expect(recentSearches(context).first?.query == "search \(searchCount)")
    }

    @Test func clearRemovesEverything() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        recordSearch(context, query: "matrix", now: testDate(minutes: 1))
        recordSearch(context, query: "alien", now: testDate(minutes: 2))

        clearSearchHistory(context)

        #expect(recentSearches(context).isEmpty)
    }
}

@MainActor
struct ResponseCacheTests {
    private let cacheKey = "popular"
    private let oldData = Data("old".utf8)
    private let newData = Data("new".utf8)

    @Test func missingKeyGivesEmptyData() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        #expect(cachedResponseData(context, key: cacheKey).isEmpty)
    }

    @Test func storingAgainReplacesData() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        storeCachedResponse(context, key: cacheKey, data: oldData, now: testDate(minutes: 1))
        storeCachedResponse(context, key: cacheKey, data: newData, now: testDate(minutes: 2))

        #expect(cachedResponseData(context, key: cacheKey) == newData)
        #expect(try context.fetchCount(FetchDescriptor<CachedResponse>()) == 1)
    }

    @Test func freshAnswerIsReturnedAndCached() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        let data = try await fetchWithCacheFallback(context, key: cacheKey) { newData }

        #expect(data == newData)
        #expect(cachedResponseData(context, key: cacheKey) == newData)
    }

    @Test func cachedAnswerIsReturnedWhenOffline() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        storeCachedResponse(context, key: cacheKey, data: oldData, now: testDate(minutes: 1))

        let data = try await fetchWithCacheFallback(context, key: cacheKey) {
            throw NoConnection()
        }

        #expect(data == oldData)
    }

    @Test func errorIsRethrownWhenNothingCached() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        await #expect(throws: NoConnection.self) {
            try await fetchWithCacheFallback(context, key: cacheKey) { throw NoConnection() }
        }
    }
}

private func queriesOf(_ entries: [SearchHistoryEntry]) -> [String] {
    var queries: [String] = []
    for entry in entries {
        queries.append(entry.query)
    }
    return queries
}
