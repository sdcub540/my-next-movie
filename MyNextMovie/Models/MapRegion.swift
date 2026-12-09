import MapKit

/// The area on which every cinema of Wrocław is visible.
let wroclawMapRegion = MKCoordinateRegion(
    center: CLLocationCoordinate2D(latitude: 51.0956, longitude: 17.0230),
    latitudinalMeters: 15500,
    longitudinalMeters: 14000
)

/// The same size, a new center.
func regionMoved(_ region: MKCoordinateRegion, to center: CLLocationCoordinate2D)
    -> MKCoordinateRegion
{
    return MKCoordinateRegion(center: center, span: region.span)
}

func isInRegion(_ coordinate: CLLocationCoordinate2D, _ region: MKCoordinateRegion) -> Bool {
    let latitudeOffset = abs(coordinate.latitude - region.center.latitude)
    let longitudeOffset = abs(coordinate.longitude - region.center.longitude)
    return latitudeOffset <= region.span.latitudeDelta / 2
        && longitudeOffset <= region.span.longitudeDelta / 2
}
