import SwiftUI
import SwiftData

struct SavedMoviesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor<SavedMovie>(\.savedAt, order: .reverse)])
    private var savedMovies: [SavedMovie]

    var body: some View {
        NavigationStack {
            Group {
                if savedMovies.isEmpty {
                    ContentUnavailableView(
                        "No saved movies",
                        systemImage: "bookmark",
                        description: Text("Save movies from the other tabs.")
                    )
                } else {
                    List {
                        ForEach(savedMovies) { saved in
                            Text(saved.title)
                        }
                        .onDelete(perform: deleteSavedMovies)
                    }
                }
            }
            .navigationTitle("Saved")
        }
    }

    private func deleteSavedMovies(offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(savedMovies[index])
        }
        try? modelContext.save()
    }
}

#Preview {
    SavedMoviesView()
        .modelContainer(for: SavedMovie.self)
}
