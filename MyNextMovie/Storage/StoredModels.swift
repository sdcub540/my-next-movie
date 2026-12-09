import Foundation
import SwiftData

@Model
final class SavedMovie {
    @Attribute(.unique) var movieId: Int
    var title: String
    var savedAt: Date

    init(movie: Movie, savedAt: Date = Date.now) {
        self.movieId = movie.id
        self.title = movie.title
        self.savedAt = savedAt
    }
}

let storedModelTypes: [any PersistentModel.Type] = [SavedMovie.self]
