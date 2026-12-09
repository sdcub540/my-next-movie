import Foundation
import SwiftData

func createStorage() -> ModelContext {
    let container = try! ModelContainer(for: SavedMovie.self)
    return ModelContext(container)
}

extension ModelContext {
    func insert(_ savedMovie: SavedMovie) {
        insert(savedMovie)
    }

    func delete(_ savedMovie: SavedMovie) {
        delete(savedMovie)
    }

    func savedMovies() -> [SavedMovie] {
        let descriptor = FetchDescriptor<SavedMovie>(
            sortBy: [SortDescriptor(\.savedAt, order: .reverse)]
        )
        return (try? fetch(descriptor)) ?? []
    }

    func isSaved(_ movieId: Int) -> Bool {
        var descriptor = FetchDescriptor<SavedMovie>(
            predicate: #Predicate { $0.movieId == movieId }
        )
        descriptor.fetchLimit = 1
        return ((try? fetch(descriptor)) ?? []).isEmpty == false
    }
}
