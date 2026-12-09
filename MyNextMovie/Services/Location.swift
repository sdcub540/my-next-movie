import CoreLocation

private let locationTimeoutSeconds = 10

/// A fresh location of the user. After a refusal, or after 10 seconds, `fallbackUserLocation`.
func findUserLocation() async -> UserLocation {
    return await withTaskGroup(of: UserLocation.self) { group in
        group.addTask { await waitForLiveLocation() }
        group.addTask { await waitForLocationTimeout() }
        let firstResult = await group.next() ?? fallbackUserLocation
        group.cancelAll()
        return firstResult
    }
}

/// The location Core Location remembers, at once. Unknown when it has none.
func lastKnownUserLocation() -> UserLocation {
    guard let location = CLLocationManager().location else {
        return fallbackUserLocation
    }
    return userLocationFrom(location)
}

private func waitForLiveLocation() async -> UserLocation {
    let session = CLServiceSession(authorization: .whenInUse)
    defer { session.invalidate() }
    do {
        for try await update in CLLocationUpdate.liveUpdates() {
            if let location = update.location {
                return userLocationFrom(location)
            }
            if update.authorizationDenied || update.authorizationDeniedGlobally {
                return fallbackUserLocation
            }
        }
    } catch {
        return fallbackUserLocation
    }
    return fallbackUserLocation
}

private func waitForLocationTimeout() async -> UserLocation {
    try? await Task.sleep(for: .seconds(locationTimeoutSeconds))
    return fallbackUserLocation
}

private func userLocationFrom(_ location: CLLocation) -> UserLocation {
    return UserLocation(
        latitude: location.coordinate.latitude,
        longitude: location.coordinate.longitude,
        isKnown: true
    )
}
