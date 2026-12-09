import MapKit
import SwiftUI

private let detailMapHeight: CGFloat = 240
private let lookAroundHeight: CGFloat = 200
private let routeLineWidth: CGFloat = 5

/// A cinema: the map with the route, the address, the way there and links.
struct CinemaDetailView: View {
    @State private var viewModel: CinemaDetailViewModel
    @State private var lookAroundScene: MKLookAroundScene?

    init(viewModel: CinemaDetailViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        List {
            routeMap
            addressSection
            wayThereSection
            linksSection
            lookAroundSection
        }
        .navigationTitle(viewModel.cinema.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: viewModel.travelMode) { await viewModel.loadRoute() }
        .task { lookAroundScene = await findLookAroundScene(viewModel.cinema) }
    }

    private var routeMap: some View {
        Map(initialPosition: .automatic) {
            cinemaMarker
            UserAnnotation()
            if viewModel.routeState == .loaded {
                routeLine
            }
        }
        .frame(height: detailMapHeight)
        .listRowInsets(EdgeInsets())
    }

    private var cinemaMarker: some MapContent {
        let coordinate = cinemaCoordinate(viewModel.cinema)
        return Marker(viewModel.cinema.name, systemImage: symbolNameCinema, coordinate: coordinate)
    }

    private var routeLine: some MapContent {
        MapPolyline(viewModel.route.line)
            .stroke(.blue, lineWidth: routeLineWidth)
    }

    private var addressSection: some View {
        Section {
            Text(viewModel.cinema.address)
            if viewModel.userLocation.isKnown {
                Text(distanceText).foregroundStyle(.secondary)
            }
        }
    }

    private var distanceText: String {
        let distance = distanceInMeters(from: viewModel.userLocation, to: viewModel.cinema)
        return formattedDistance(distance) + " away"
    }

    private var wayThereSection: some View {
        Section("Way There") {
            Picker("Travel mode", selection: $viewModel.travelMode) {
                Text("Walk").tag(TravelMode.walking)
                Text("Drive").tag(TravelMode.driving)
            }
            .pickerStyle(.segmented)
            routeStatus
        }
    }

    @ViewBuilder
    private var routeStatus: some View {
        if viewModel.canFindRoute {
            routeStateView
        } else {
            Label(
                "Turn on location to see distances and routes.", systemImage: symbolNameLocationOff
            )
            .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var routeStateView: some View {
        switch viewModel.routeState {
        case .idle, .loading:
            ProgressView()
                .frame(maxWidth: .infinity)
        case .loaded:
            Label(routeSummary(viewModel.route), systemImage: travelModeSymbol)
        case .failed:
            Label(viewModel.errorMessage, systemImage: symbolNameError)
                .foregroundStyle(.secondary)
        }
    }

    private var linksSection: some View {
        Section {
            Button(action: openInMaps) {
                Label("Directions in Maps", systemImage: symbolNameDirections)
            }
            if let phoneLink = phoneURL(viewModel.cinema) {
                Link(destination: phoneLink) { phoneLabel }
            }
            if let websiteLink = websiteURL(viewModel.cinema) {
                Link(destination: websiteLink) { websiteLabel }
            }
        }
    }

    private var phoneLabel: some View {
        Label(viewModel.cinema.phoneNumber, systemImage: symbolNamePhone)
    }

    private var websiteLabel: some View {
        Label("Website", systemImage: symbolNameWebsite)
    }

    private func openInMaps() {
        openCinemaInMaps(viewModel.cinema, travelMode: viewModel.travelMode)
    }

    @ViewBuilder
    private var lookAroundSection: some View {
        if let lookAroundScene {
            Section("Look Around") { lookAroundPreview(lookAroundScene) }
        }
    }

    private func lookAroundPreview(_ scene: MKLookAroundScene) -> some View {
        LookAroundPreview(initialScene: scene)
            .frame(height: lookAroundHeight)
            .listRowInsets(EdgeInsets())
    }

    private var travelModeSymbol: String {
        switch viewModel.travelMode {
        case .walking:
            return symbolNameWalking
        case .driving:
            return symbolNameDriving
        }
    }
}

#Preview {
    NavigationStack {
        CinemaDetailView(
            viewModel: CinemaDetailViewModel(
                cinema: wroclawCinemas[0],
                userLocation: fallbackUserLocation,
                findRoute: { _, _, _ in noRoute }
            )
        )
    }
}
