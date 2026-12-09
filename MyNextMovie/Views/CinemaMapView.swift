import MapKit
import SwiftUI

private let mapHeightFraction: CGFloat = 0.45

/// Where the cinema map is shown. Only the sheet has a "Done" button.
enum CinemaMapPlacement {
    case tab
    case sheet
}

/// The cinemas of Wrocław on a map and in a list, the closest first.
struct CinemaMapView: View {
    @State private var viewModel: CinemaMapViewModel
    @State private var cameraPosition = MapCameraPosition.region(wroclawMapRegion)
    @State private var path: [Cinema] = []
    @Environment(\.dismiss) private var dismiss

    private let findRoute: CinemaRouteFinder
    private let placement: CinemaMapPlacement

    init(
        viewModel: CinemaMapViewModel,
        findRoute: @escaping CinemaRouteFinder,
        placement: CinemaMapPlacement
    ) {
        _viewModel = State(initialValue: viewModel)
        self.findRoute = findRoute
        self.placement = placement
    }

    var body: some View {
        NavigationStack(path: $path) {
            mapAndList
                .navigationTitle("Cinemas")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { doneButton }
                .navigationDestination(for: Cinema.self) { cinema in cinemaDetail(cinema) }
        }
        .task { await viewModel.locateUserIfNeeded() }
    }

    /// A pin selects the row and scrolls the list to it.
    private var mapAndList: some View {
        ScrollViewReader { scrollProxy in
            mapAboveList.onChange(of: viewModel.selectedCinemaId) { _, cinemaId in
                scrollList(scrollProxy, to: cinemaId)
            }
        }
    }

    private var mapAboveList: some View {
        VStack(spacing: 0) {
            cinemaMap
            if viewModel.isLocationUnavailable {
                LocationOffNote()
            }
            cinemaList
        }
    }

    private var cinemaMap: some View {
        Map(position: $cameraPosition, selection: mapSelection) {
            UserAnnotation()
            ForEach(viewModel.cinemas) { cinema in cinemaMarker(cinema) }
        }
        .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControls {
            MapUserLocationButton()
            MapCompass()
        }
        .onMapCameraChange { context in viewModel.visibleRegion = context.region }
        .containerRelativeFrame(.vertical) { height, _ in height * mapHeightFraction }
    }

    private func cinemaMarker(_ cinema: Cinema) -> some MapContent {
        Marker(cinema.name, systemImage: symbolNameCinema, coordinate: cinemaCoordinate(cinema))
            .tag(cinema.id)
    }

    private var cinemaList: some View {
        List(viewModel.cinemas) { cinema in
            CinemaRow(
                cinema: cinema,
                isSelected: viewModel.selectedCinemaId == cinema.id,
                select: { selectFromList(cinema) },
                openDetails: { path.append(cinema) }
            )
            .id(cinema.id)
        }
        .listStyle(.plain)
    }

    @ToolbarContentBuilder
    private var doneButton: some ToolbarContent {
        if placement == .sheet {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }

    private func cinemaDetail(_ cinema: Cinema) -> some View {
        let detailViewModel = CinemaDetailViewModel(
            cinema: cinema,
            userLocation: viewModel.userLocation,
            findRoute: findRoute
        )
        return CinemaDetailView(viewModel: detailViewModel)
    }

    /// The map selection is optional, the view model uses `noCinemaSelected` instead of nil.
    private var mapSelection: Binding<String?> {
        return Binding(
            get: { selectedCinemaIdOnMap() },
            set: { cinemaId in selectFromMap(cinemaId) }
        )
    }

    private func selectedCinemaIdOnMap() -> String? {
        if viewModel.selectedCinemaId == noCinemaSelected {
            return nil
        }
        return viewModel.selectedCinemaId
    }

    private func selectFromMap(_ cinemaId: String?) {
        viewModel.selectedCinemaId = cinemaId ?? noCinemaSelected
    }

    private func scrollList(_ scrollProxy: ScrollViewProxy, to cinemaId: String) {
        withAnimation { scrollProxy.scrollTo(cinemaId) }
    }

    /// A row selects the cinema and moves the map to it.
    private func selectFromList(_ cinema: Cinema) {
        viewModel.toggleCinema(cinema)
        if viewModel.selectedCinemaId != cinema.id {
            return
        }
        let movedRegion = regionMoved(viewModel.visibleRegion, to: cinemaCoordinate(cinema))
        withAnimation { cameraPosition = .region(movedRegion) }
    }
}

private struct LocationOffNote: View {
    var body: some View {
        Label("Turn on location to see distances and routes.", systemImage: symbolNameLocationOff)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, spacingSmall)
            .background(Color(.secondarySystemBackground))
    }
}

/// Name, address and distance. The info button opens the cinema's screen.
private struct CinemaRow: View {
    let cinema: Cinema
    let isSelected: Bool
    let select: () -> Void
    let openDetails: () -> Void

    var body: some View {
        HStack(spacing: spacingMedium) {
            Button(action: select) { description }
                .buttonStyle(.plain)
            Button(action: openDetails) {
                Image(systemName: symbolNameDetails).font(.title3)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Details of \(cinema.name)")
        }
        .listRowBackground(isSelected ? Color.accentColor.opacity(0.15) : nil)
    }

    private var description: some View {
        HStack {
            nameAndAddress
            Spacer()
            Text(formattedDistance(cinema.distanceInMeters))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }

    private var nameAndAddress: some View {
        VStack(alignment: .leading, spacing: spacingExtraSmall) {
            Text(cinema.name)
                .font(.headline)
            Text(cinema.address)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    CinemaMapView(
        viewModel: CinemaMapViewModel(
            cinemas: wroclawCinemas,
            findUserLocation: { fallbackUserLocation }
        ),
        findRoute: { _, _, _ in noRoute },
        placement: .tab
    )
}
