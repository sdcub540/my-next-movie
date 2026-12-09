import MapKit
import Observation

private let secondsInMinute: TimeInterval = 60
private let summarySeparator = " \u{00B7} "

/// State of a cinema's screen: the way there on foot or by car.
@MainActor
@Observable
final class CinemaDetailViewModel {
    let cinema: Cinema
    let userLocation: UserLocation
    var travelMode = TravelMode.walking
    private(set) var routeState = LoadState.idle
    private(set) var route = noRoute
    private(set) var errorMessage = ""

    private let findRoute: CinemaRouteFinder

    init(cinema: Cinema, userLocation: UserLocation, findRoute: @escaping CinemaRouteFinder) {
        self.cinema = cinema
        self.userLocation = userLocation
        self.findRoute = findRoute
    }

    /// A route needs to know where the user is.
    var canFindRoute: Bool {
        return userLocation.isKnown
    }

    func loadRoute() async {
        if !canFindRoute {
            return
        }
        routeState = .loading
        do {
            route = try await findRoute(userLocation, cinema, travelMode)
            routeState = .loaded
        } catch {
            errorMessage = error.localizedDescription
            routeState = .failed
        }
    }
}

/// "12 min".
func formattedTravelTime(_ travelTime: TimeInterval) -> String {
    let minutes = max(1, Int((travelTime / secondsInMinute).rounded()))
    return "\(minutes) min"
}

/// "12 min · 950 m".
func routeSummary(_ route: CinemaRoute) -> String {
    return formattedTravelTime(route.travelTime) + summarySeparator
        + formattedDistance(route.distanceInMeters)
}
