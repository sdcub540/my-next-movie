import Foundation
import SwiftData

// SwiftData is the source for the screens, Supabase is the copy in the cloud.
// The user can save or remove a movie during every `await`, so after each one
// the database is read again and only movie ids cross an `await`.

/// Brings the device and the account to the same list, in three steps:
/// 1. movies removed on the device are removed from the account,
/// 2. the account list comes to the device,
/// 3. new movies from the device go to the account.
/// Throws when a request fails. Changes not sent stay marked for the next sync.
@MainActor
func syncSavedMovies(_ context: ModelContext, cloud: SavedMoviesCloud) async throws {
    try await sendRemovals(context, cloud: cloud)
    try await receiveAccountMovies(context, cloud: cloud)
    try await sendNewMovies(context, cloud: cloud)
}

func cloudMovieFromSaved(_ savedMovie: SavedMovie) -> CloudSavedMovie {
    return CloudSavedMovie(
        id: savedMovie.movieId,
        title: savedMovie.title,
        overview: savedMovie.overview,
        releaseDate: savedMovie.releaseDate,
        posterPath: savedMovie.posterPath,
        voteAverage: savedMovie.voteAverage,
        genreIds: savedMovie.genreIds,
        savedAt: savedMovie.savedAt
    )
}

func movieFromCloud(_ cloudMovie: CloudSavedMovie) -> Movie {
    return Movie(
        id: cloudMovie.id,
        title: cloudMovie.title,
        overview: cloudMovie.overview,
        releaseDate: cloudMovie.releaseDate,
        posterPath: cloudMovie.posterPath,
        voteAverage: cloudMovie.voteAverage,
        genreIds: cloudMovie.genreIds
    )
}

/// Step 1: every removal mark goes to the account, then the mark is deleted.
@MainActor
private func sendRemovals(_ context: ModelContext, cloud: SavedMoviesCloud) async throws {
    for movieId in removedMovieIds(context) {
        try await cloud.removeMovie(movieId)
        for removalMark in fetchRemovalMarks(context, movieId: movieId) {
            context.delete(removalMark)
        }
    }
}

/// Step 2: the account is the pattern for the device. A movie the account no longer has
/// leaves the device, a movie only the account has comes to it.
@MainActor
private func receiveAccountMovies(_ context: ModelContext, cloud: SavedMoviesCloud) async throws {
    let cloudMovies = try await cloud.fetchMovies()
    var cloudMovieIds: Set<Int> = []
    for cloudMovie in cloudMovies {
        cloudMovieIds.insert(cloudMovie.id)
    }
    for savedMovie in allSavedMovies(context) {
        if savedMovie.isInCloud && !cloudMovieIds.contains(savedMovie.movieId) {
            context.delete(savedMovie)
        }
    }
    let removedIds = Set(removedMovieIds(context))
    for cloudMovie in cloudMovies {
        if !removedIds.contains(cloudMovie.id) {
            keepAccountMovie(context, cloudMovie)
        }
    }
}

/// Marks the device copy as being in the account, or adds the movie when the device lacks it.
@MainActor
private func keepAccountMovie(_ context: ModelContext, _ cloudMovie: CloudSavedMovie) {
    let savedCopies = fetchSavedMovies(context, movieId: cloudMovie.id)
    if savedCopies.isEmpty {
        let movie = movieFromCloud(cloudMovie)
        context.insert(SavedMovie(movie: movie, savedAt: cloudMovie.savedAt, isInCloud: true))
        return
    }
    for savedCopy in savedCopies {
        savedCopy.isInCloud = true
    }
}

/// Step 3: every movie the account does not have yet goes in one request.
@MainActor
private func sendNewMovies(_ context: ModelContext, cloud: SavedMoviesCloud) async throws {
    var newCloudMovies: [CloudSavedMovie] = []
    var newMovieIds: [Int] = []
    for savedMovie in savedMoviesNotInCloud(context) {
        newCloudMovies.append(cloudMovieFromSaved(savedMovie))
        newMovieIds.append(savedMovie.movieId)
    }
    if newCloudMovies.isEmpty {
        return
    }
    try await cloud.uploadMovies(newCloudMovies)
    for movieId in newMovieIds {
        markSent(context, movieId: movieId)
    }
}

/// A movie removed while it was being sent gets a removal mark,
/// so it leaves the account with the next sync.
@MainActor
private func markSent(_ context: ModelContext, movieId: Int) {
    let savedCopies = fetchSavedMovies(context, movieId: movieId)
    if savedCopies.isEmpty {
        addRemovalMark(context, movieId: movieId)
        return
    }
    for savedCopy in savedCopies {
        savedCopy.isInCloud = true
    }
}

@MainActor
private func removedMovieIds(_ context: ModelContext) -> [Int] {
    let removalMarks = (try? context.fetch(FetchDescriptor<RemovedSavedMovie>())) ?? []
    var movieIds: [Int] = []
    for removalMark in removalMarks {
        movieIds.append(removalMark.movieId)
    }
    return movieIds
}

@MainActor
private func allSavedMovies(_ context: ModelContext) -> [SavedMovie] {
    return (try? context.fetch(FetchDescriptor<SavedMovie>())) ?? []
}

@MainActor
private func savedMoviesNotInCloud(_ context: ModelContext) -> [SavedMovie] {
    let descriptor = FetchDescriptor<SavedMovie>(
        predicate: #Predicate { savedMovie in savedMovie.isInCloud == false }
    )
    return (try? context.fetch(descriptor)) ?? []
}
