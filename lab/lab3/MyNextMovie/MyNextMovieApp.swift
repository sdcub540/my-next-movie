import SwiftUI

@main
struct MyNextMovieApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

private struct RootView: View {
    var body: some View {
        TabView {
            Tab("Movies", systemImage: symbolNameMovies) { moviesScreen }
            Tab("Search", systemImage: symbolNameSearch, role: .search) { searchScreen }
        }
    }

    private var moviesScreen: some View {
        MovieListView(
            viewModel: MovieListViewModel(loadMovies: fetchPopularMovies),
            loadDetails: fetchMovieDetails
        )
    }

    private var searchScreen: some View {
        SearchView(
            viewModel: SearchViewModel(searchMovies: searchTMDBMovies),
            loadDetails: fetchMovieDetails
        )
    }
}
