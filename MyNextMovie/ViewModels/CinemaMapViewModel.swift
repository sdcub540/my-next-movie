import MapKit
import Observation

/// State of the Cinemas tab: the cinemas, where the user is and the selected cinema.
/// The cinemas are on screen at once, sorted by name, and closest first once the user is found.
@MainActor
@Observable
final class CinemaMapViewModel {
    private(set) var cinemas: [Cinema]
    private(set) var userLocation = fallbackUserLocation
    var selectedCinemaId = noCinemaSelected
    private(set) var isLocating = false
    var visibleRegion = wroclawMapRegion

    private let findUserLocation: UserLocationFinder
    private let lastKnownLocation: LastKnownLocationReader
    private var hasAskedForLocation = false

    init(
        cinemas: [Cinema],
        findUserLocation: @escaping UserLocationFinder,
        lastKnownLocation: @escaping LastKnownLocationReader = { fallbackUserLocation }
    ) {
        self.cinemas = cinemas.sorted { firstCinema, secondCinema in
            firstCinema.name < secondCinema.name
        }
        self.findUserLocation = findUserLocation
        self.lastKnownLocation = lastKnownLocation
    }

    /// The app asked for the location, but it has none.
    var isLocationUnavailable: Bool {
        return hasAskedForLocation && !isLocating && !userLocation.isKnown
    }

    /// The last known location at once, then a fresh one.
    /// An unknown location never replaces a known one.
    func locateUser() async {
        isLocating = true
        show(lastKnownLocation())
        show(await findUserLocation())
        isLocating = false
        hasAskedForLocation = true
    }

    func locateUserIfNeeded() async {
        if hasAskedForLocation || isLocating {
            return
        }
        await locateUser()
    }

    /// Selects the cinema, or clears the selection when it is selected already.
    func toggleCinema(_ cinema: Cinema) {
        if selectedCinemaId == cinema.id {
            selectedCinemaId = noCinemaSelected
        } else {
            selectedCinemaId = cinema.id
        }
    }

    private func show(_ location: UserLocation) {
        if !location.isKnown {
            return
        }
        userLocation = location
        cinemas = cinemasSortedByDistance(cinemas, from: location)
    }
}
