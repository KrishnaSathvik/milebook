#if DEBUG
import MilebookCore
import MilebookStore
import Photos
import UIKit

/// For pictures and tests only: the example's travels as if they were the person's own, and a photo library to go with them.
enum SamplePhotos {
    static func loadTravels(into store: TravelStore?) {
        guard var e = try? ExampleData() else { return }
        e.source.kind = .googleTimeline
        e.source.name = "Google Maps Timeline"
        for i in e.trips.indices { e.trips[i] = Trip(id: e.trips[i].id, name: e.trips[i].name) }
        for i in e.journeys.indices { for s in e.journeys[i].stops.indices { e.journeys[i].stops[s].photo = nil } }
        // With photos on, the journal has the pictures that somebody would have added to it.
        if UserDefaults.standard.string(forKey: "mbPhotos") == nil { for i in e.entries.indices { e.entries[i].photo = nil } }
        // The example has one line for each city, which would look like a stay.
        let shown = Day(year: 2026, month: 8, day: 8)
        e.visits.removeAll { Day($0.arrivedAt, in: $0.timeZone) == shown }
        try? store?.save(source: e.source, places: e.places, visits: e.visits, trips: e.trips, journeys: e.journeys, routes: e.routes, entries: e.entries, notices: e.notices)
    }

    /// As big and in the same shape as a camera makes them.
    private static func camera(_ image: UIImage) -> UIImage {
        let size = CGSize(width: 2016, height: 1512), k = max(size.width / image.size.width, size.height / image.size.height), format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let w = image.size.width * k, h = image.size.height * k
            image.draw(in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
        }
    }

    /// Four photos with a time and a place. Puts them in the library of the simulator once.
    static func addIfAsked() async {
        guard AppSettings.shared.isTesting, [nil, "none"].contains(UserDefaults.standard.string(forKey: "mbPhotos")) == false else { return }
        let denver = "America/Denver", west = "America/Los_Angeles"
        func at(_ m: Int, _ d: Int, _ h: Int, _ min: Int, _ zone: String) -> Date { Day(year: 2026, month: m, day: d).start(in: zone).addingTimeInterval(Double(h * 3600 + min * 60)) }
        let all: [(name: String, date: Date, place: CLLocationCoordinate2D, loved: Bool)] = [
            ("ExampleDreamLake", at(8, 5, 8, 5, denver), .init(latitude: 40.3096, longitude: -105.6594), false),
            ("ExampleMaroonBells", at(8, 8, 7, 40, denver), .init(latitude: 39.0986, longitude: -106.9402), true),
            ("ExampleIndependencePass", at(8, 8, 9, 40, denver), .init(latitude: 39.1086, longitude: -106.5637), false),
            ("ExampleBixbyBridge", at(5, 23, 11, 45, west), .init(latitude: 36.3714, longitude: -121.9017), false),
        ]
        guard PhotoPlaces.photos(from: all[0].date, to: all[2].date).isEmpty else { return }
        try? await PHPhotoLibrary.shared().performChanges {
            for p in all {
                guard let image = UIImage(named: p.name).map(camera) else { continue }
                let new = PHAssetChangeRequest.creationRequestForAsset(from: image)
                (new.creationDate, new.location, new.isFavorite) = (p.date, CLLocation(latitude: p.place.latitude, longitude: p.place.longitude), p.loved)
            }
        }
    }
}
#endif
