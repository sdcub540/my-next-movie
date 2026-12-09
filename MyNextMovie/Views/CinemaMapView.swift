import SwiftUI

struct CinemaMapView: View {
    let cinemas = [
        Cinema(id: 1, name: "Cinema 1", address: "123 Main St", latitude: 51.5074, longitude: -0.1278),
        Cinema(id: 2, name: "Cinema 2", address: "456 Oak Ave", latitude: 51.5174, longitude: -0.1378),
    ]

    var body: some View {
        NavigationStack {
            List(cinemas) { cinema in
                VStack(alignment: .leading, spacing: 4) {
                    Text(cinema.name)
                        .font(.headline)
                    Text(cinema.address)
                        .font(.caption)
                        .foregroundColor(.gray)
                }
            }
            .navigationTitle("Cinemas")
        }
    }
}

#Preview {
    CinemaMapView()
}
