import MapKit
import Testing

@testable import MyNextMovie

/// Somewhere known, but not where the tests pretend the user stands.
@MainActor
private let oldUserLocation = UserLocation(latitude: 51.1188, longitude: 16.9906, isKnown: true)

@MainActor
struct CinemaMapViewModelTests {
    @Test func showsCinemasAtOnceByName() {
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas, findUserLocation: { testUserLocation })

        #expect(
            namesOf(viewModel.cinemas) == [
                "DCF", "Helios Magnolia", "Kino Nowe Horyzonty", "Multikino Pasaż Grunwaldzki",
            ])
    }

    @Test func sortsByDistanceOnceUserIsFound() async {
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas, findUserLocation: { testUserLocation })

        await viewModel.locateUser()

        #expect(viewModel.cinemas.first?.name == "DCF")
        #expect(viewModel.userLocation == testUserLocation)
    }

    @Test func lastKnownLocationIsUsedWhenNoFreshOneComes() async {
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: { fallbackUserLocation },
            lastKnownLocation: { testUserLocation }
        )

        await viewModel.locateUser()

        #expect(viewModel.userLocation == testUserLocation)
        #expect(!viewModel.isLocationUnavailable)
    }

    @Test func freshLocationReplacesLastKnownOne() async {
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: { testUserLocation },
            lastKnownLocation: { oldUserLocation }
        )

        await viewModel.locateUser()

        #expect(viewModel.userLocation == testUserLocation)
        #expect(viewModel.cinemas.first?.name == "DCF")
    }

    @Test func saysWhenLocationIsUnavailable() async {
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas, findUserLocation: { fallbackUserLocation })
        #expect(!viewModel.isLocationUnavailable)

        await viewModel.locateUser()

        #expect(viewModel.isLocationUnavailable)
        #expect(namesOf(viewModel.cinemas).first == "DCF")
    }

    @Test func asksForLocationOnlyOnce() async {
        let counter = CallCounter()
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: {
                counter.count += 1
                return testUserLocation
            }
        )

        await viewModel.locateUserIfNeeded()
        await viewModel.locateUserIfNeeded()

        #expect(counter.count == 1)
    }

    @Test func togglesSelection() {
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas, findUserLocation: { testUserLocation })

        viewModel.toggleCinema(testCinemaDCF)
        #expect(viewModel.selectedCinemaId == testCinemaDCF.id)

        viewModel.toggleCinema(testCinemaHelios)
        #expect(viewModel.selectedCinemaId == testCinemaHelios.id)

        viewModel.toggleCinema(testCinemaHelios)
        #expect(viewModel.selectedCinemaId == noCinemaSelected)
    }
}

@MainActor
struct CinemaDetailViewModelTests {
    @Test func findsNoRouteWithoutLocation() async {
        let counter = CallCounter()
        let viewModel = CinemaDetailViewModel(
            cinema: testCinemaDCF,
            userLocation: fallbackUserLocation,
            findRoute: { _, _, _ in
                counter.count += 1
                return makeTestRoute()
            }
        )

        await viewModel.loadRoute()

        #expect(!viewModel.canFindRoute)
        #expect(viewModel.routeState == .idle)
        #expect(counter.count == 0)
    }

    @Test func findsRouteForSelectedTravelMode() async {
        var requestedModes: [TravelMode] = []
        var requestedCinemaIds: [String] = []
        let viewModel = CinemaDetailViewModel(
            cinema: testCinemaDCF,
            userLocation: testUserLocation,
            findRoute: { _, cinema, travelMode in
                requestedModes.append(travelMode)
                requestedCinemaIds.append(cinema.id)
                return makeTestRoute()
            }
        )

        viewModel.travelMode = .driving
        await viewModel.loadRoute()

        #expect(requestedModes == [.driving])
        #expect(requestedCinemaIds == [testCinemaDCF.id])
        #expect(viewModel.routeState == .loaded)
        #expect(viewModel.route.distanceInMeters == 950)
    }

    @Test func showsErrorWhenRouteFails() async {
        let viewModel = CinemaDetailViewModel(
            cinema: testCinemaDCF,
            userLocation: testUserLocation,
            findRoute: { _, _, _ in throw NoRouteFound() }
        )

        await viewModel.loadRoute()

        #expect(viewModel.routeState == .failed)
        #expect(viewModel.errorMessage == "Maps found no way to this cinema.")
    }

    @Test func routeSummaryHasTimeAndDistance() {
        #expect(routeSummary(makeTestRoute()) == "12 min \u{00B7} 950 m")
        #expect(formattedTravelTime(12 * 60) == "12 min")
    }
}

@MainActor
private final class CallCounter {
    var count = 0
}

@MainActor
private func makeTestRoute() -> CinemaRoute {
    return CinemaRoute(line: MKPolyline(), distanceInMeters: 950, travelTime: 12 * 60)
}
