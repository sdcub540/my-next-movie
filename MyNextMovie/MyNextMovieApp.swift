import SwiftUI
import SwiftData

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
            Tab("Movies", systemImage: symbolNameMovies) {
                MovieListView(viewModel: MovieListViewModel(loadMovies: fetchPopularMovies))
            }
            Tab("Search", systemImage: symbolNameSearch, role: .search) {
                SearchView(viewModel: SearchViewModel(searchMovies: searchTMDBMovies))
            }
            Tab("Cinemas", systemImage: "map.fill") {
                CinemaMapView()
            }
            Tab("Saved", systemImage: "bookmark") {
                SavedMoviesView()
            }
            Tab("Account", systemImage: "person.crop.circle") {
                AccountView()
            }
        }
    }
}
