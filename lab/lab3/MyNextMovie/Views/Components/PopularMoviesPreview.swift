import SwiftUI

/// Loads popular movies from TMDB, then shows `content` with them.
/// Previews of a single movie use it, because they need a movie first.
struct PopularMoviesPreview<Content: View>: View {
    @ViewBuilder let content: ([Movie]) -> Content

    @State private var movies: [Movie] = []
    @State private var errorMessage = ""

    init(@ViewBuilder content: @escaping ([Movie]) -> Content) {
        self.content = content
    }

    var body: some View {
        loadedContent
            .task { await loadMovies() }
    }

    @ViewBuilder
    private var loadedContent: some View {
        if !errorMessage.isEmpty {
            Text(errorMessage)
        } else if movies.isEmpty {
            ProgressView()
        } else {
            content(movies)
        }
    }

    private func loadMovies() async {
        do {
            movies = try await fetchPopularMovies()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
