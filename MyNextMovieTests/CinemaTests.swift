import CoreLocation
import MapKit
import Testing

@testable import MyNextMovie

@MainActor
struct CinemaTests {
    @Test func sortsCinemasClosestFirst() {
        let sortedCinemas = cinemasSortedByDistance(testCinemas, from: testUserLocation)

        #expect(
            namesOf(sortedCinemas) == [
                "DCF", "Kino Nowe Horyzonty", "Multikino Pasaż Grunwaldzki", "Helios Magnolia",
            ])
    }

    @Test func measuresDistanceOfEveryCinema() {
        let sortedCinemas = cinemasSortedByDistance(testCinemas, from: testUserLocation)

        for cinema in sortedCinemas {
            #expect(cinema.distanceInMeters > 0, "\(cinema.name)")
            let expectedDistance = distanceInMeters(from: testUserLocation, to: cinema)
            #expect(abs(cinema.distanceInMeters - expectedDistance) < 1)
        }
    }

    @Test func sortsCinemasAtTheSameDistanceByName() {
        let first = Cinema(
            id: "b", name: "B", address: "", phoneNumber: "", website: "", latitude: 51.1,
            longitude: 17.0)
        let second = Cinema(
            id: "a", name: "A", address: "", phoneNumber: "", website: "", latitude: 51.1,
            longitude: 17.0)

        let sortedCinemas = cinemasSortedByDistance([first, second], from: testUserLocation)

        #expect(namesOf(sortedCinemas) == ["A", "B"])
    }

    @Test func findsPositionOfCinema() {
        #expect(positionOfCinema(testCinemas, cinemaId: testCinemaDCF.id) == 2)
        #expect(positionOfCinema(testCinemas, cinemaId: "no-such-cinema") == cinemaNotFound)
        #expect(containsCinema(testCinemas, cinemaId: testCinemaHelios.id))
        #expect(!containsCinema(testCinemas, cinemaId: "no-such-cinema"))
    }

    @Test func unknownDistanceIsEmptyText() {
        #expect(formattedDistance(unknownDistance) == "")
        #expect(formattedDistance(850) == "850 m")
        #expect(formattedDistance(2_420) == "2.4 km")
    }

    @Test func phoneLinkHasOnlyDigits() {
        #expect(phoneURL(testCinemaNoweHoryzonty) == URL(string: "tel:+48717864566"))
        #expect(hasPhoneNumber(testCinemaNoweHoryzonty))
    }

    @Test func noPhoneOrWebsiteMeansNoLink() {
        #expect(phoneURL(testCinemaHelios) == nil)
        #expect(websiteURL(testCinemaHelios) == nil)
        #expect(!hasPhoneNumber(testCinemaHelios))
        #expect(!hasWebsite(testCinemaHelios))
        #expect(websiteURL(testCinemaNoweHoryzonty) == URL(string: "https://kinonh.pl"))
    }
}

@MainActor
struct WroclawCinemasTests {
    @Test func everyCinemaIsOnTheStartMap() {
        for cinema in wroclawCinemas {
            #expect(isInRegion(cinemaCoordinate(cinema), wroclawMapRegion), "\(cinema.name)")
        }
    }

    @Test func idsAreUnique() {
        let ids = Set(wroclawCinemas.map(\.id))

        #expect(ids.count == wroclawCinemas.count)
    }

    @Test func everyCinemaHasAddressAndWebsite() {
        for cinema in wroclawCinemas {
            #expect(!cinema.address.isEmpty, "\(cinema.name)")
            #expect(hasWebsite(cinema), "\(cinema.name)")
        }
    }

    @Test func pointOutsideRegionIsNotOnTheMap() {
        let warsaw = CLLocationCoordinate2D(latitude: 52.2297, longitude: 21.0122)

        #expect(!isInRegion(warsaw, wroclawMapRegion))
        #expect(
            isInRegion(
                regionMoved(wroclawMapRegion, to: warsaw).center,
                regionMoved(wroclawMapRegion, to: warsaw)))
    }
}

@MainActor
struct MapKitConversionTests {
    @Test func mapItemForCinemaKeepsNameAndPosition() {
        let mapItem = mapItemForCinema(testCinemaDCF)

        #expect(mapItem.name == testCinemaDCF.name)
        #expect(mapItem.placemark.coordinate.latitude == testCinemaDCF.latitude)
        #expect(mapItem.placemark.coordinate.longitude == testCinemaDCF.longitude)
    }

    @Test func travelModeBecomesMapKitTransportType() {
        #expect(transportTypeForMapKit(.walking) == .walking)
        #expect(transportTypeForMapKit(.driving) == .automobile)
    }
}
