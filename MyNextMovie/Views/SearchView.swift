import SwiftData
import SwiftUI

/// How long to wait after the last keystroke before searching.
private let searchDelayAfterTyping = Duration.milliseconds(300)

private let searchInputKeySeparator = "|"
/// The movie-filters function takes at most 200 Unicode code points.
private let maxWishLength = 200
private let askingAIText = "Asking the AI\u{2026}"

struct SearchView: View {
    @State private var viewModel: SearchViewModel
    @State private var wishViewModel: WishSearchViewModel
    @State private var isShowingAIResults = false
    private let loadDetails: MovieDetailsLoader

    @Environment(\.modelContext) private var modelContext

    init(
        viewModel: SearchViewModel,
        wishViewModel: WishSearchViewModel,
        loadDetails: @escaping MovieDetailsLoader
    ) {
        _viewModel = State(initialValue: viewModel)
        _wishViewModel = State(initialValue: wishViewModel)
        self.loadDetails = loadDetails
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                genreFilter
                aiLine
                content.frame(maxHeight: .infinity)
            }
            .navigationTitle("Search")
            .searchable(text: $viewModel.query, prompt: "Title, keyword or a wish")
            .onSubmit(of: .search, askAI)
            .onChange(of: viewModel.query) {
                isShowingAIResults = false
            }
            .onChange(of: viewModel.selectedGenreId) {
                isShowingAIResults = false
            }
            .navigationDestination(for: Movie.self) { movie in
                MovieDetailView(movie: movie, loadDetails: loadDetails)
            }
            .task(id: searchInputKey(viewModel.query, viewModel.selectedGenreId)) {
                await searchAfterPause()
            }
        }
    }

    private var genreFilter: some View {
        GenreFilter(selectedGenreId: viewModel.selectedGenreId, toggleGenre: viewModel.toggleGenre)
    }

    /// The "Ask AI" button while there is text, the filters of the AI after asking.
    @ViewBuilder
    private var aiLine: some View {
        if isShowingAIResults {
            Text(aiSummary)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
                .padding(.bottom, spacingSmall)
        } else if hasQuery {
            Button("Ask AI", systemImage: symbolNameWish, action: askAI)
                .buttonStyle(.bordered)
                .padding(.bottom, spacingSmall)
        }
    }

    @ViewBuilder
    private var content: some View {
        if isShowingAIResults {
            aiContent
        } else {
            plainContent
        }
    }

    @ViewBuilder
    private var aiContent: some View {
        switch wishViewModel.state {
        case .idle, .loading:
            ProgressView()
        case .loaded:
            SearchResults(movies: wishViewModel.movies, query: wishViewModel.wish)
        case .failed:
            ErrorView(title: "Search failed", message: wishViewModel.errorMessage) {
                Task { await wishViewModel.search() }
            }
        }
    }

    @ViewBuilder
    private var plainContent: some View {
        switch viewModel.state {
        case .idle:
            SearchStartView(selectQuery: selectQuery)
        case .loading:
            ProgressView()
        case .loaded:
            SearchResults(movies: viewModel.movies, query: viewModel.query)
        case .failed:
            ErrorView(title: "Search failed", message: viewModel.errorMessage) {
                Task { await viewModel.search() }
            }
        }
    }

    private var hasQuery: Bool {
        return !viewModel.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The filters the AI found, or why the sentence was searched as a title.
    private var aiSummary: String {
        if wishViewModel.state == .loading {
            return askingAIText
        }
        if wishViewModel.isPlainSearch {
            return wishViewModel.plainSearchReason
        }
        return filtersSummary(wishViewModel.filters)
    }

    /// The button and the Search key (Return) both ask the AI.
    /// Records the search, not after every letter.
    private func askAI() {
        recordSearch(modelContext, query: viewModel.query, now: Date.now)
        // at most 200 characters
        let scalars = viewModel.query.unicodeScalars.prefix(maxWishLength)
        wishViewModel.wish = String(String.UnicodeScalarView(scalars))
        isShowingAIResults = true
        Task { await wishViewModel.search() }
    }

    /// Puts a query from the history into the search field and records it again.
    private func selectQuery(_ query: String) {
        viewModel.query = query
        recordSearch(modelContext, query: query, now: Date.now)
    }

    /// Waits until the user stops typing. Every keystroke cancels the previous wait.
    private func searchAfterPause() async {
        try? await Task.sleep(for: searchDelayAfterTyping)
        if Task.isCancelled {
            return
        }
        await viewModel.search()
    }
}

/// Changes whenever the search input changes, which restarts the search task.
private func searchInputKey(_ query: String, _ selectedGenreId: Int) -> String {
    return String(selectedGenreId) + searchInputKeySeparator + query
}

/// Recent searches before the user types, or a hint when there are none.
/// Tapping a search puts it into the search field.
private struct SearchStartView: View {
    let selectQuery: (String) -> Void

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SearchHistoryEntry.searchedAt, order: .reverse)
    private var historyEntries: [SearchHistoryEntry]

    @ViewBuilder
    var body: some View {
        if historyEntries.isEmpty {
            ContentUnavailableView(
                "Find a movie",
                systemImage: symbolNameSearch,
                description: Text("Search by title or keyword, or pick a genre.")
            )
        } else {
            historyList
        }
    }

    private var historyList: some View {
        List {
            Section {
                ForEach(historyEntries.prefix(maxSearchHistoryCount)) { historyRow($0) }
            } header: {
                sectionHeader
            }
        }
        .listStyle(.plain)
    }

    private var sectionHeader: some View {
        HStack {
            Text("Recent Searches")
            Spacer()
            Button("Clear") { clearSearchHistory(modelContext) }
        }
    }

    private func historyRow(_ entry: SearchHistoryEntry) -> some View {
        Button {
            selectQuery(entry.query)
        } label: {
            Label(entry.query, systemImage: symbolNameRecentSearch)
        }
        .foregroundStyle(.primary)
    }
}

/// Every genre from `genreTable` as a chip in one row that scrolls sideways.
/// Tapping a chip selects its genre, tapping it again clears the selection.
private struct GenreFilter: View {
    let selectedGenreId: Int
    let toggleGenre: (Int) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: spacingSmall) {
                ForEach(genreTable) { genre in genreFilterChip(genre.id) }
            }
            .padding(.horizontal)
            .padding(.vertical, spacingSmall)
        }
    }

    private func genreFilterChip(_ genreId: Int) -> some View {
        Button {
            toggleGenre(genreId)
        } label: {
            GenreChip(genreId: genreId, isSelected: genreId == selectedGenreId)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    SearchView(
        viewModel: SearchViewModel(searchMovies: searchTMDBMovies),
        wishViewModel: WishSearchViewModel(
            parseWish: chosenWishParser(),
            searchByFilters: searchTMDBMoviesByFilters,
            searchByText: searchTMDBMovies
        ),
        loadDetails: fetchMovieDetails
    )
    .modelContainer(for: storedModelTypes, inMemory: true)
}
