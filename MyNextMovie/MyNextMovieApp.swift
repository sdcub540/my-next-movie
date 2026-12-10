import SwiftData
import SwiftUI

@main
struct MyNextMovieApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: storedModelTypes)
    }
}

/// Connects the screens with requests that need the database context:
/// TMDB with the cache, syncing and clearing saved movies.
/// View models get functions without a context, so the context is added here.
private struct RootView: View {
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        AppTabs(
            account: makeAccountViewModel(),
            loadPopularMovies: loadPopularMoviesWithCache,
            loadDetails: loadDetailsWithCache
        )
    }

    private func makeAccountViewModel() -> AccountViewModel {
        return AccountViewModel(
            account: supabaseAccountService,
            syncSavedMovies: syncWithAccount,
            clearSavedMovies: clearDevice
        )
    }

    private func loadPopularMoviesWithCache() async throws -> [Movie] {
        return try await loadPopularMovies(cache: modelContext)
    }

    private func loadDetailsWithCache(movieId: Int) async throws -> MovieDetails {
        return try await loadTMDBMovieDetails(movieId: movieId, cache: modelContext)
    }

    private func syncWithAccount() async throws {
        try await syncSavedMovies(modelContext, cloud: supabaseSavedMoviesCloud)
    }

    private func clearDevice() {
        clearSavedMovies(modelContext)
    }
}

/// The tabs for a signed in user, the sign in screen otherwise.
/// Syncs at start, when the app comes back, and when a saved movie changes.
private struct AppTabs: View {
    @State private var account: AccountViewModel
    private let loadPopularMovies: MovieLoader
    private let loadDetails: MovieDetailsLoader

    @Environment(\.scenePhase) private var scenePhase
    @Query(filter: #Predicate<SavedMovie> { savedMovie in savedMovie.isInCloud == false })
    private var moviesNotInCloud: [SavedMovie]
    @Query private var removedMovies: [RemovedSavedMovie]

    init(
        account: AccountViewModel,
        loadPopularMovies: @escaping MovieLoader,
        loadDetails: @escaping MovieDetailsLoader
    ) {
        _account = State(initialValue: account)
        self.loadPopularMovies = loadPopularMovies
        self.loadDetails = loadDetails
    }

    @ViewBuilder
    var body: some View {
        if account.isSignedIn {
            tabs
        } else {
            SignInView(viewModel: account)
        }
    }

    private var tabs: some View {
        TabView {
            Tab("Movies", systemImage: symbolNameMovies) { moviesScreen }
            Tab("Saved", systemImage: symbolNameSaved) { savedScreen }
            Tab("Cinemas", systemImage: symbolNameCinema) { cinemaMap }
            Tab("Account", systemImage: symbolNameAccount) { AccountView(viewModel: account) }
            Tab("Search", systemImage: symbolNameSearch, role: .search) { searchScreen }
        }
        .task { await account.syncSavedMovies() }
        .onChange(of: scenePhase) { _, newPhase in syncWhenActive(newPhase) }
        .onChange(of: unsentChangeCount) { oldCount, newCount in
            syncWhenChangesGrow(oldCount, newCount)
        }
    }

    private var moviesScreen: some View {
        MovieListView(
            viewModel: MovieListViewModel(loadMovies: loadPopularMovies),
            loadDetails: loadDetails
        )
    }

    private var savedScreen: some View {
        SavedMoviesView(loadDetails: loadDetails)
    }

    private var cinemaMap: some View {
        let viewModel = CinemaMapViewModel(
            cinemas: wroclawCinemas,
            findUserLocation: findUserLocation,
            lastKnownLocation: lastKnownUserLocation
        )
        return CinemaMapView(viewModel: viewModel, findRoute: findMapKitRoute, placement: .tab)
    }

    private var searchScreen: some View {
        let viewModel = SearchViewModel(searchMovies: searchTMDBMovies)
        // Path A or B of lab 7, chosen with LOCAL_MODEL_URL in Config/Secrets.xcconfig.
        let wishViewModel = WishSearchViewModel(
            parseWish: chosenWishParser(),
            searchByFilters: searchTMDBMoviesByFilters,
            searchByText: searchTMDBMovies)
        return SearchView(
            viewModel: viewModel,
            wishViewModel: wishViewModel, loadDetails: loadDetails)
    }

    /// Saved movies the account does not have yet, plus movies to remove from it.
    private var unsentChangeCount: Int {
        return moviesNotInCloud.count + removedMovies.count
    }

    private func syncWhenActive(_ newPhase: ScenePhase) {
        if newPhase == .active {
            Task { await account.syncSavedMovies() }
        }
    }

    /// A smaller count is the result of a sync and needs no other one.
    private func syncWhenChangesGrow(_ oldCount: Int, _ newCount: Int) {
        if newCount > oldCount {
            Task { await account.syncSavedMovies() }
        }
    }
}
