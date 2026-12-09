import MapKit

typealias UserLocationFinder = () async -> UserLocation
typealias LastKnownLocationReader = () -> UserLocation

enum TravelMode {
    case walking
    case driving
}

/// The way to a cinema found by Maps.
struct CinemaRoute {
    let line: MKPolyline
    let distanceInMeters: CLLocationDistance
    let travelTime: TimeInterval
}

/// Before the route is found.
@MainActor
let noRoute = CinemaRoute(line: MKPolyline(), distanceInMeters: 0, travelTime: 0)

struct NoRouteFound: LocalizedError {
    var errorDescription: String? {
        return "Maps found no way to this cinema."
    }
}

/// The view model gets this function, so tests can pass a closure instead of MapKit.
typealias CinemaRouteFinder = @MainActor (UserLocation, Cinema, TravelMode) async throws ->
    CinemaRoute

/// The first route Maps finds from the user to the cinema.
@MainActor
func findMapKitRoute(
    userLocation: UserLocation,
    cinema: Cinema,
    travelMode: TravelMode
) async throws -> CinemaRoute {
    let path = try await findRoutePath(
        userLocation: userLocation, cinema: cinema, travelMode: travelMode)
    var coordinates = path.coordinates
    return CinemaRoute(
        line: MKPolyline(coordinates: &coordinates, count: coordinates.count),
        distanceInMeters: path.distanceInMeters,
        travelTime: path.travelTime
    )
}

/// The route as plain values, so it can come back from MapKit to the main actor.
private struct RoutePath: Sendable {
    let coordinates: [CLLocationCoordinate2D]
    let distanceInMeters: CLLocationDistance
    let travelTime: TimeInterval
}

nonisolated private func findRoutePath(
    userLocation: UserLocation,
    cinema: Cinema,
    travelMode: TravelMode
) async throws -> RoutePath {
    let request = MKDirections.Request()
    request.source = MKMapItem(placemark: MKPlacemark(coordinate: userCoordinate(userLocation)))
    request.destination = mapItemForCinema(cinema)
    request.transportType = transportTypeForMapKit(travelMode)
    let response = try await MKDirections(request: request).calculate()
    guard let route = response.routes.first else {
        throw NoRouteFound()
    }
    let pointCount = route.polyline.pointCount
    var coordinates = [CLLocationCoordinate2D](repeating: fallbackCoordinate, count: pointCount)
    route.polyline.getCoordinates(&coordinates, range: NSRange(location: 0, length: pointCount))
    return RoutePath(
        coordinates: coordinates,
        distanceInMeters: route.distance,
        travelTime: route.expectedTravelTime
    )
}

/// The cinema as a place in Maps, with its name.
func mapItemForCinema(_ cinema: Cinema) -> MKMapItem {
    let mapItem = MKMapItem(placemark: MKPlacemark(coordinate: cinemaCoordinate(cinema)))
    mapItem.name = cinema.name
    return mapItem
}

func transportTypeForMapKit(_ travelMode: TravelMode) -> MKDirectionsTransportType {
    switch travelMode {
    case .walking:
        return .walking
    case .driving:
        return .automobile
    }
}

/// Opens Apple Maps with the way to the cinema.
@MainActor
func openCinemaInMaps(_ cinema: Cinema, travelMode: TravelMode) {
    let directionsMode: String
    switch travelMode {
    case .walking:
        directionsMode = MKLaunchOptionsDirectionsModeWalking
    case .driving:
        directionsMode = MKLaunchOptionsDirectionsModeDriving
    }
    mapItemForCinema(cinema).openInMaps(launchOptions: [
        MKLaunchOptionsDirectionsModeKey: directionsMode
    ])
}

/// Look Around photos of the cinema, nil when Maps has none.
@MainActor
func findLookAroundScene(_ cinema: Cinema) async -> MKLookAroundScene? {
    let foundScene = await withCheckedContinuation { continuation in
        let request = MKLookAroundSceneRequest(coordinate: cinemaCoordinate(cinema))
        request.getSceneWithCompletionHandler { scene, _ in
            continuation.resume(returning: LookAroundSceneBox(scene: scene))
        }
    }
    return foundScene.scene
}

/// MapKit hands the scene over once and never changes it,
/// so it can be passed to the main actor. Swift 6.0 cannot see that by itself.
private struct LookAroundSceneBox: @unchecked Sendable {
    let scene: MKLookAroundScene?
}
