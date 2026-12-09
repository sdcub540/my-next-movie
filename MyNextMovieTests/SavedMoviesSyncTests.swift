import Foundation
import SwiftData
import Testing

@testable import MyNextMovie

/// Pretends to be the `saved_movies` table of one account.
/// A class, so the closures in `SavedMoviesCloud` and the test see the same rows.
private final class TestCloud {
    var movies: [CloudSavedMovie] = []
    var isOffline = false
    /// Every movie sent with `uploadMovies`, also those the account already had.
    var uploadedMovieCount = 0

    func makeCloud() -> SavedMoviesCloud {
        return SavedMoviesCloud(
            fetchMovies: { try self.fetchMovies() },
            uploadMovies: { cloudMovies in try self.upload(cloudMovies) },
            removeMovie: { movieId in try self.remove(movieId) }
        )
    }

    var movieIds: Set<Int> {
        var ids: Set<Int> = []
        for movie in movies {
            ids.insert(movie.id)
        }
        return ids
    }

    private func fetchMovies() throws -> [CloudSavedMovie] {
        try checkConnection()
        return movies
    }

    /// Like `upsert` with `ignoreDuplicates`: a movie the account has stays unchanged.
    private func upload(_ cloudMovies: [CloudSavedMovie]) throws {
        try checkConnection()
        uploadedMovieCount += cloudMovies.count
        for cloudMovie in cloudMovies {
            if !movieIds.contains(cloudMovie.id) {
                movies.append(cloudMovie)
            }
        }
    }

    private func remove(_ movieId: Int) throws {
        try checkConnection()
        movies.removeAll { cloudMovie in cloudMovie.id == movieId }
    }

    private func checkConnection() throws {
        if isOffline {
            throw NoConnection()
        }
    }
}

@MainActor
struct SavedMoviesSyncTests {
    private let matrix = testMovies[0]
    private let inception = testMovies[1]
    private let interstellar = testMovies[2]

    @Test func movieSavedOnDeviceGoesToAccount() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        toggleSavedMovie(context, matrix, now: testDate(minutes: 1))

        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        #expect(testCloud.movieIds == [matrix.id])
        #expect(fetchSavedMovies(context, movieId: matrix.id).first?.isInCloud == true)
    }

    @Test func movieIsSentOnlyOnce() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        toggleSavedMovie(context, matrix, now: testDate(minutes: 1))

        try await syncSavedMovies(context, cloud: testCloud.makeCloud())
        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        #expect(testCloud.uploadedMovieCount == 1)
    }

    @Test func movieFromAccountComesToDevice() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        testCloud.movies = [makeCloudMovie(inception, minutes: 5)]

        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        let savedCopy = try #require(fetchSavedMovies(context, movieId: inception.id).first)
        #expect(movieFromSaved(savedCopy) == inception)
        #expect(savedCopy.savedAt == testDate(minutes: 5))
        #expect(savedCopy.isInCloud)
    }

    @Test func deviceAndAccountListsAreMerged() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        testCloud.movies = [makeCloudMovie(inception, minutes: 1)]
        toggleSavedMovie(context, matrix, now: testDate(minutes: 2))

        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        #expect(savedMovieIds(context) == [matrix.id, inception.id])
        #expect(testCloud.movieIds == [matrix.id, inception.id])
    }

    @Test func movieRemovedOnDeviceIsRemovedFromAccount() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        toggleSavedMovie(context, matrix, now: testDate(minutes: 1))
        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        toggleSavedMovie(context, matrix, now: testDate(minutes: 2))
        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        #expect(testCloud.movies.isEmpty)
        #expect(try context.fetchCount(FetchDescriptor<RemovedSavedMovie>()) == 0)
    }

    @Test func movieRemovedOnAnotherDeviceIsRemovedHere() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        toggleSavedMovie(context, matrix, now: testDate(minutes: 1))
        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        testCloud.movies = []
        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        #expect(!isMovieSaved(context, movieId: matrix.id))
    }

    @Test func changesMadeOfflineAreSentWithTheNextSync() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        toggleSavedMovie(context, matrix, now: testDate(minutes: 1))
        toggleSavedMovie(context, inception, now: testDate(minutes: 2))
        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        testCloud.isOffline = true
        toggleSavedMovie(context, matrix, now: testDate(minutes: 3))
        toggleSavedMovie(context, interstellar, now: testDate(minutes: 4))
        await #expect(throws: NoConnection.self) {
            try await syncSavedMovies(context, cloud: testCloud.makeCloud())
        }
        #expect(testCloud.movieIds == [matrix.id, inception.id])

        testCloud.isOffline = false
        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        #expect(testCloud.movieIds == [inception.id, interstellar.id])
        #expect(savedMovieIds(context) == [inception.id, interstellar.id])
    }

    @Test func movieRemovedAndSavedAgainOfflineStays() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        toggleSavedMovie(context, matrix, now: testDate(minutes: 1))
        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        toggleSavedMovie(context, matrix, now: testDate(minutes: 2))
        toggleSavedMovie(context, matrix, now: testDate(minutes: 3))
        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        #expect(testCloud.movies.map(\.savedAt) == [testDate(minutes: 3)])
        let savedCopy = try #require(fetchSavedMovies(context, movieId: matrix.id).first)
        #expect(savedCopy.savedAt == testDate(minutes: 3))
        #expect(savedCopy.isInCloud)
    }
}

@MainActor
struct CloudSavedMovieTests {
    @Test func encodesColumnNamesInSnakeCase() throws {
        let data = try JSONEncoder().encode(makeCloudMovie(testMovies[0], minutes: 1))
        let row = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])

        for column in ["release_date", "poster_path", "vote_average", "genre_ids", "saved_at"] {
            #expect(row[column] != nil)
        }
        #expect(row["releaseDate"] == nil)
    }

    @Test func cloudCopyKeepsEveryMovieField() {
        let pulpFiction = testMovies[3]
        let savedAt = testDate(minutes: 1)
        let savedMovie = SavedMovie(movie: pulpFiction, savedAt: savedAt, isInCloud: false)

        #expect(movieFromCloud(cloudMovieFromSaved(savedMovie)) == pulpFiction)
    }
}

private func makeCloudMovie(_ movie: Movie, minutes: Int) -> CloudSavedMovie {
    return CloudSavedMovie(
        id: movie.id,
        title: movie.title,
        overview: movie.overview,
        releaseDate: movie.releaseDate,
        posterPath: movie.posterPath,
        voteAverage: movie.voteAverage,
        genreIds: movie.genreIds,
        savedAt: testDate(minutes: minutes)
    )
}

@MainActor
private func savedMovieIds(_ context: ModelContext) -> Set<Int> {
    let savedMovies = (try? context.fetch(FetchDescriptor<SavedMovie>())) ?? []
    var movieIds: Set<Int> = []
    for savedMovie in savedMovies {
        movieIds.insert(savedMovie.movieId)
    }
    return movieIds
}
