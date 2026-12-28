import MapKit
import MilebookCore
import SwiftUI

/// Finds a place to start from or go to: places you know, towns that are in the app, and addresses from Apple when you are online.
struct PlacePicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let title: String
    let choose: (Place) -> Void
    @State private var text = ""
    @State private var addresses: [MKLocalSearchCompletion] = []
    @State private var finder = AddressFinder()
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(spacing: 0) {
            SheetTop(title: title)
            SearchField(prompt: "City, address or place", text: $text).focused($isTyping).padding(.horizontal, MB.Spacing.margin).padding(.bottom, 6)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(known) { p in row(p.kind == .home ? "house" : p.kind == .work ? "briefcase" : "clock", placeName(p), under(p)) { done(p) } }
                    ForEach(cities, id: \.self) { c in
                        row("building.2", c.name, [c.country == "US" ? c.region.flatMap { Geography.shared.states.name($0) } : c.region, countryName(c.country)].compactMap { $0 }.joined(separator: ", ")) {
                            done(Place(name: c.name, kind: .city, coordinate: c.coordinate, city: c.name, region: c.region, country: c.country))
                        }
                    }
                    ForEach(addresses, id: \.self) { a in row("mappin", a.title, a.subtitle) { Task { await look(up: a) } } }
                    if !text.isEmpty && known.isEmpty && cities.isEmpty && addresses.isEmpty {
                        Text(model.connection.isOnline ? "Nothing found. Try the name of the nearest town." : "You are offline, so only towns can be found. Try the nearest one.")
                            .mbType(.secondary).foregroundStyle(MB.Colors.textSecondary).padding(.vertical, MB.Spacing.margin)
                    }
                }
                .padding(.horizontal, 18)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .milebookSheet()
        .onAppear { isTyping = true; finder.found = { addresses = $0 } }
        .onChange(of: text) { if model.settings.looksUpNames { finder.look(for: text) } }
    }

    private func row(_ symbol: String, _ title: String, _ detail: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button(action: action) { IconRow(symbol: symbol, title: title, detail: detail.isEmpty ? nil : detail, hasChevron: false) }.buttonStyle(RowButtonStyle()).accessibilityIdentifier("pick-\(title)")
            Hairline()
        }
    }

    private func under(_ p: Place) -> String {
        let region = p.country == "US" ? p.region.flatMap { Geography.shared.states.name($0) } : p.country.map(countryName)
        return [p.city == p.name ? nil : p.city, region].compactMap { $0 }.joined(separator: ", ")
    }

    private var known: [Place] {
        let words = text.trimmingCharacters(in: .whitespaces)
        var seen = Set<String>()
        let all = words.isEmpty
            ? model.atlas.journeys.suffix(60).reversed().flatMap { [model.atlas.place($0.toPlaceID), model.atlas.place($0.fromPlaceID)] }.compactMap { $0 }
            : model.atlas.places.values.filter { $0.name.range(of: words, options: [.caseInsensitive, .diacriticInsensitive]) != nil }.sorted { $0.name.count < $1.name.count }
        return Array(all.filter { $0.kind != .airport && $0.kind != .park && seen.insert($0.name + ($0.region ?? "")).inserted }.prefix(words.isEmpty ? 8 : 4))
    }

    private var cities: [Geography.City] {
        let words = text.trimmingCharacters(in: .whitespaces), here = known
        guard words.count > 1 else { return [] }
        return Geography.shared.cities(matching: words, limit: 12).filter { c in !here.contains { $0.kind == .city && $0.name == c.name && $0.region == c.region } }
    }

    private func done(_ p: Place) { choose(p); dismiss() }

    private func look(up a: MKLocalSearchCompletion) async {
        guard let item = try? await MKLocalSearch(request: .init(completion: a)).start().mapItems.first else { model.problem = "That address could not be found. Try the nearest town."; return }
        let c = Coordinate(item.placemark.coordinate.latitude, item.placemark.coordinate.longitude), at = Geography.shared.address(of: c)
        done(Place(name: item.name ?? a.title, kind: .stop, coordinate: c, city: at.city, region: at.region, country: at.country, park: Geography.shared.parks.area(at: c)?.code))
    }
}

private final class AddressFinder: NSObject, MKLocalSearchCompleterDelegate {
    var found: (([MKLocalSearchCompletion]) -> Void)?
    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    func look(for text: String) { if text.count > 2 { completer.queryFragment = text } else { found?([]) } }
    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) { found?(Array(completer.results.prefix(8))) }
    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) { found?([]) }
}

/// The likely way between two places.
struct LikelyRoute: Equatable {
    var points: [Coordinate]
    var meters: Double
    var seconds: Double
    /// "I-70"
    var by: String?

    /// Apple knows the roads. Without a connection, and for trains and boats, it is a straight line and a bit.
    /// "I-70 W" is just "I-70".
    static func road(_ name: String) -> String? {
        var words = name.split(separator: " ").map(String.init)
        if words.count > 1, ["N", "S", "E", "W", "NE", "NW", "SE", "SW"].contains(words.last!) { words.removeLast() }
        return words.isEmpty ? nil : words.joined(separator: " ")
    }

    static func find(from a: Coordinate, to b: Coordinate, mode: TravelMode, online: Bool) async -> LikelyRoute {
        if mode == .plane {
            let meters = Geo.distance(a, b)
            return LikelyRoute(points: Geo.shortestPath(a, b), meters: meters, seconds: meters / 230 + 1500)
        }
        let straight = Geo.distance(a, b)
        if online, AppSettings.shared.loadsMaps, straight < 6_000_000, ![.train, .boat, .subway].contains(mode) {
            let request = MKDirections.Request()
            request.source = MKMapItem(placemark: MKPlacemark(coordinate: .init(latitude: a.latitude, longitude: a.longitude)))
            request.destination = MKMapItem(placemark: MKPlacemark(coordinate: .init(latitude: b.latitude, longitude: b.longitude)))
            request.transportType = [.walk, .run, .bike].contains(mode) && straight < 200_000 ? .walking : .automobile
            if let r = try? await MKDirections(request: request).calculate().routes.first {
                var line = [CLLocationCoordinate2D](repeating: .init(), count: r.polyline.pointCount)
                r.polyline.getCoordinates(&line, range: NSRange(location: 0, length: line.count))
                let points = line.map { Coordinate($0.latitude, $0.longitude) }.simplified(8)
                let seconds = mode == .bike ? r.distance / 4.7 : mode == .run ? r.distance / 2.7 : r.expectedTravelTime
                return LikelyRoute(points: points, meters: r.distance, seconds: seconds, by: road(r.name))
            }
        }
        let meters = straight * mode.detour
        let speed: Double = switch mode { case .walk: 1.35; case .run: 2.7; case .bike: 4.7; case .train: 28; case .boat: 9; case .subway: 9; case .bus: 17; default: 20 }
        return LikelyRoute(points: [a, b], meters: meters, seconds: max(meters / speed, 300))
    }
}
