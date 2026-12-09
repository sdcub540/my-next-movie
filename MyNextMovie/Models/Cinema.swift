import CoreLocation
import Foundation

// Lab 6: the data types of the Cinemas tab are ready.
// Write the other constants and the functions from task 1 in this file.

/// Distance of a cinema before the app knows where the user is.
let unknownDistance: CLLocationDistance = -1

/// A cinema in Wrocław, a plain struct,
/// so the views and tests do not depend on `MKMapItem`.
struct Cinema: Identifiable, Hashable {
    let id: String
    let name: String
    let address: String  // empty when unknown
    let phoneNumber: String  // empty when unknown
    let website: String  // empty when unknown
    let latitude: CLLocationDegrees
    let longitude: CLLocationDegrees
    var distanceInMeters = unknownDistance
}

/// Where the user is. `isKnown` is false when the app does not know it.
struct UserLocation: Equatable {
    let latitude: CLLocationDegrees
    let longitude: CLLocationDegrees
    let isKnown: Bool
}

let noCinemaSelected = ""
let cinemaNotFound = -1

// Rynek, when the user's location is unknown.
let fallbackCoordinate = CLLocationCoordinate2D(latitude: 51.1100, longitude: 17.0320)
let fallbackUserLocation = UserLocation(
    latitude: fallbackCoordinate.latitude,
    longitude: fallbackCoordinate.longitude,
    isKnown: false
)

private let metersInKilometer: CLLocationDistance = 1000
private let phoneURLScheme = "tel:"

func cinemaCoordinate(_ cinema: Cinema) -> CLLocationCoordinate2D {
    return CLLocationCoordinate2D(latitude: cinema.latitude, longitude: cinema.longitude)
}

func userCoordinate(_ userLocation: UserLocation) -> CLLocationCoordinate2D {
    return CLLocationCoordinate2D(
        latitude: userLocation.latitude, longitude: userLocation.longitude)
}

/// Distance in a straight line, in meters.
func distanceInMeters(from userLocation: UserLocation, to cinema: Cinema) -> CLLocationDistance {
    let userPlace = CLLocation(latitude: userLocation.latitude, longitude: userLocation.longitude)
    let cinemaPlace = CLLocation(latitude: cinema.latitude, longitude: cinema.longitude)
    return cinemaPlace.distance(from: userPlace)
}

/// Every cinema with its distance from the user, the closest first.
func cinemasSortedByDistance(_ cinemas: [Cinema], from userLocation: UserLocation) -> [Cinema] {
    var measuredCinemas: [Cinema] = []
    for cinema in cinemas {
        var measuredCinema = cinema
        measuredCinema.distanceInMeters = distanceInMeters(from: userLocation, to: cinema)
        measuredCinemas.append(measuredCinema)
    }
    return measuredCinemas.sorted(by: isCloser)
}

/// The closer cinema first. Cinemas at the same distance are sorted by name.
func isCloser(_ firstCinema: Cinema, _ secondCinema: Cinema) -> Bool {
    if firstCinema.distanceInMeters == secondCinema.distanceInMeters {
        return firstCinema.name < secondCinema.name
    }
    return firstCinema.distanceInMeters < secondCinema.distanceInMeters
}

/// Position of the cinema in the list, `cinemaNotFound` when it is not there.
func positionOfCinema(_ cinemas: [Cinema], cinemaId: String) -> Int {
    for (position, cinema) in cinemas.enumerated() where cinema.id == cinemaId {
        return position
    }
    return cinemaNotFound
}

func containsCinema(_ cinemas: [Cinema], cinemaId: String) -> Bool {
    return positionOfCinema(cinemas, cinemaId: cinemaId) != cinemaNotFound
}

/// "850 m", "2.4 km", empty for `unknownDistance`.
func formattedDistance(_ distance: CLLocationDistance) -> String {
    if distance < 0 {
        return ""
    }
    if distance < metersInKilometer {
        return "\(Int(distance.rounded())) m"
    }
    return String(format: "%.1f km", distance / metersInKilometer)
}

/// A `tel:` link with only the digits and the plus of the phone number.
func phoneURL(_ cinema: Cinema) -> URL? {
    if !hasPhoneNumber(cinema) {
        return nil
    }
    var dialedNumber = ""
    for character in cinema.phoneNumber where character.isNumber || character == "+" {
        dialedNumber.append(character)
    }
    return URL(string: phoneURLScheme + dialedNumber)
}

func hasPhoneNumber(_ cinema: Cinema) -> Bool {
    return !cinema.phoneNumber.isEmpty
}

func websiteURL(_ cinema: Cinema) -> URL? {
    if !hasWebsite(cinema) {
        return nil
    }
    return URL(string: cinema.website)
}

func hasWebsite(_ cinema: Cinema) -> Bool {
    return !cinema.website.isEmpty
}
