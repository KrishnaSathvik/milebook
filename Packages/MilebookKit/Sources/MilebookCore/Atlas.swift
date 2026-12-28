import Foundation

/// A flight on the world map.
public struct WorldFlight: Hashable, Sendable {
    public var from: Coordinate
    public var to: Coordinate
    public var isEstimated: Bool
}

/// A whole travel history, ready to be asked about. Built once after each change, away from the screen,
/// and never changed afterwards.
public final class Atlas: Sendable {
    /// In the order they happened. Also the ones that wait for a check or were left out.
    public let journeys: [Journey]
    public let visits: [Visit]
    public let places: [UUID: Place]
    /// Newest first.
    public let trips: [Trip]
    public let entries: [JournalEntry]
    public let sources: [Source]

    public let totals: Totals
    public let counts: PlaceCounts
    /// Meters by day number. A journey over midnight is shared out by the hour.
    public let byDay: [Int: DistanceSum]
    /// Positions in `journeys` by the day they started, and by trip.
    private let onDay: [Int: [Int]]
    private let inTrip: [UUID: [Int]]
    private let visitsOnDay: [Int: [Int]]
    /// Days with a journey or a visit, in order.
    public let days: [Day]
    /// Each pair of airports once.
    public let flights: [WorldFlight]
    /// Where the latest trip ended, or the last place you were at.
    public let latestPlace: Place?

    public static let empty = Atlas(journeys: [], visits: [], places: [], trips: [], entries: [], sources: [])

    public init(journeys: [Journey], visits: [Visit], places: [Place], trips: [Trip], entries: [JournalEntry], sources: [Source]) {
        let journeys = journeys.sorted { ($0.startedAt, $0.endedAt) < ($1.startedAt, $1.endedAt) }
        let visits = visits.sorted { $0.arrivedAt < $1.arrivedAt }
        let byID = Dictionary(places.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        self.journeys = journeys
        self.visits = visits
        self.places = byID
        self.entries = entries.sorted { $0.date < $1.date }
        self.sources = sources.sorted { $0.importedAt > $1.importedAt }
        totals = Totals(journeys)

        var onDay: [Int: [Int]] = [:], inTrip: [UUID: [Int]] = [:], byDay: [Int: DistanceSum] = [:]
        for (i, j) in journeys.enumerated() {
            let start = j.day.number
            onDay[start, default: []].append(i)
            if let trip = j.tripID { inTrip[trip, default: []].append(i) }
            let counted = j.counted
            guard counted.total > 0 else { continue }
            let end = Day(j.endedAt, in: j.timeZone).number
            let hours = j.endedAt.timeIntervalSince(j.startedAt) / 3600
            guard end > start, hours > 4, end - start < 40 else { byDay[start, default: .zero] += counted; continue }
            for n in start...end {
                let from = max(Day(number: n).start(in: j.timeZone), j.startedAt), to = min(Day(number: n + 1).start(in: j.timeZone), j.endedAt)
                let share = max(to.timeIntervalSince(from), 0) / 3600 / hours
                byDay[n, default: .zero] += DistanceSum(recorded: counted.recorded * share, estimated: counted.estimated * share)
            }
        }
        var visitsOnDay: [Int: [Int]] = [:]
        for (i, v) in visits.enumerated() { visitsOnDay[Day(v.arrivedAt, in: v.timeZone).number, default: []].append(i) }
        (self.onDay, self.inTrip, self.byDay, self.visitsOnDay) = (onDay, inTrip, byDay, visitsOnDay)
        days = Set(onDay.keys).union(visitsOnDay.keys).union(byDay.keys).sorted().map(Day.init(number:))
        self.trips = trips.filter { inTrip[$0.id] != nil }.sorted { a, b in
            journeys[inTrip[a.id]![0]].startedAt > journeys[inTrip[b.id]![0]].startedAt
        }
        counts = PlaceCounts(visits: visits, places: byID, journeys: journeys)

        var flights: [WorldFlight] = [], seen = Set<WorldFlight>()
        for j in journeys where j.mode == .plane && !j.needsCheck && !j.leftOut {
            guard let a = j.fromPlaceID.flatMap({ byID[$0] })?.coordinate, let b = j.toPlaceID.flatMap({ byID[$0] })?.coordinate else { continue }
            // There and back is one line on the map.
            let ordered = (a.longitude, a.latitude) < (b.longitude, b.latitude) ? (a, b) : (b, a)
            let flight = WorldFlight(from: ordered.0, to: ordered.1, isEstimated: j.kind == .estimated)
            if seen.insert(flight).inserted { flights.append(flight) }
        }
        self.flights = flights
        latestPlace = (self.trips.first.flatMap { inTrip[$0.id]?.last }.flatMap { journeys[$0].toPlaceID } ?? journeys.last { !$0.needsCheck && !$0.leftOut && $0.toPlaceID != nil }?.toPlaceID
            ?? visits.last?.placeID).flatMap { byID[$0] }
    }

    public var isEmpty: Bool { journeys.isEmpty && visits.isEmpty }
    public var isExample: Bool { sources.contains { $0.kind == .example } }

    // MARK: Asking

    public func place(_ id: UUID?) -> Place? { id.flatMap { places[$0] } }
    public func journey(_ id: UUID) -> Journey? { journeys.first { $0.id == id } }
    public func trip(_ id: UUID?) -> Trip? { id.flatMap { id in trips.first { $0.id == id } } }
    public func journeys(on day: Day) -> [Journey] { (onDay[day.number] ?? []).map { journeys[$0] } }
    public func visits(on day: Day) -> [Visit] { (visitsOnDay[day.number] ?? []).map { visits[$0] } }
    public func journeys(in trip: UUID) -> [Journey] { (inTrip[trip] ?? []).map { journeys[$0] } }

    /// A trip without its lines, which are read only when a map needs them.
    public func detail(_ id: UUID, routes: [UUID: [RoutePiece]] = [:]) -> TripDetail? {
        guard let trip = trip(id) else { return nil }
        return TripDetail(trip: trip, legs: journeys(in: id).map { TripDetail.Leg(journey: $0, from: place($0.fromPlaceID), to: place($0.toPlaceID), route: routes[$0.id] ?? []) })
    }

    /// The trip that ended last.
    public var recentTrip: Trip? { trips.first }

    /// What Review journeys shows.
    public enum ReviewList: String, CaseIterable, Sendable { case all, uncertain, confirmed, leftOut }

    public func review(_ list: ReviewList) -> [Journey] {
        journeys.filter { j in
            guard j.checkReason != nil else { return false }
            return switch list {
            case .all: true
            case .uncertain: j.needsCheck && !j.leftOut
            case .confirmed: !j.needsCheck && !j.leftOut
            case .leftOut: j.leftOut
            }
        }.reversed()
    }

    /// The day before or after with something on it.
    public func neighbor(of day: Day, forward: Bool) -> Day? {
        let i = days.lowerBound { $0 >= day }
        if forward { return days[safe: i < days.count && days[i] == day ? i + 1 : i] }
        return days[safe: i - 1]
    }

    public var years: [Int] { totals.byYear.keys.sorted() }

    /// What to call a journey: "Aspen to Vail", "Drive in Denver" or just "Drive".
    public func title(_ j: Journey) -> String {
        if let name = j.name, !name.isEmpty { return name }
        guard let a = place(j.fromPlaceID), let b = place(j.toPlaceID) else { return j.mode.verb }
        let from = a.kind == .airport ? a.city ?? a.name : a.name, to = b.kind == .airport ? b.city ?? b.name : b.name
        return from == to ? "\(j.mode.verb) in \(from)" : "\(from) to \(to)"
    }

    /// Search over trips, places and cities.
    public struct Hits: Sendable { public var trips: [Trip] = [], places: [(place: Place, days: [Day])] = [] }

    public func search(_ text: String) -> Hits {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return Hits() }
        func fits(_ s: String?) -> Bool { s?.range(of: words, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        var hits = Hits()
        hits.trips = trips.filter { t in fits(t.name) || journeys(in: t.id).contains { fits(place($0.toPlaceID)?.name) || fits(place($0.toPlaceID)?.city) } }
        var found: [String: (Place, Set<Int>)] = [:]
        let states = Geography.shared.states
        for v in visits {
            guard let p = places[v.placeID], fits(p.name) || fits(p.city) || (p.country == "US" && fits(p.region.flatMap(states.name))) else { continue }
            // Many visits to one town are one line in the results.
            let key = fits(p.name) && p.kind != .stop ? p.name : "\(p.city ?? p.name)|\(p.region ?? "")|\(p.country ?? "")"
            found[key, default: (p, [])].1.insert(Day(v.arrivedAt, in: v.timeZone).number)
        }
        hits.places = found.values.map { ($0.0, $0.1.sorted(by: >).map(Day.init(number:))) }.sorted { $0.days.count > $1.days.count }
        return hits
    }
}

extension TravelMode {
    /// "Drive", "Flight": what one journey is called.
    public var verb: String {
        switch self {
        case .plane: "Flight"
        case .car: "Drive"
        case .train: "Train ride"
        case .walk: "Walk"
        case .bike: "Bike ride"
        case .run: "Run"
        case .motorcycle: "Motorcycle ride"
        case .bus: "Bus ride"
        case .subway: "Subway ride"
        case .boat: "Boat ride"
        case .other, .unknown: "Journey"
        }
    }

    /// "3 h 5 min driving"
    public var doing: String {
        switch self {
        case .plane: "flying"
        case .car: "driving"
        case .train: "by train"
        case .walk: "walking"
        case .bike: "biking"
        case .run: "running"
        case .motorcycle: "riding"
        case .bus: "by bus"
        case .subway: "by subway"
        case .boat: "by boat"
        case .other, .unknown: "traveling"
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

/// Countries, states, cities, parks and airports, counted from visits. Going through never counts.
public struct PlaceCounts: Hashable, Sendable {
    public struct Area: Hashable, Sendable, Identifiable {
        /// "CO", "US" or the name of a park.
        public var code: String
        public var first: Day
        public var arrivedBy: TravelMode?
        /// Days with a visit there.
        public var days: Int
        public var id: String { code }
    }

    public struct City: Hashable, Sendable, Identifiable {
        public var name: String, region: String?, country: String?
        public var coordinate: Coordinate
        public var first: Day
        public var days: Int
        public var id: String { "\(name)|\(region ?? "")|\(country ?? "")" }
    }

    /// Newest first.
    public var countries: [Area] = []
    /// US states, newest first.
    public var states: [Area] = []
    /// Codes of US states you only went through.
    public var passedStates: [String] = []
    /// By name.
    public var cities: [City] = []
    /// US national parks, newest first.
    public var parks: [Area] = []
    /// Airport codes with the number of flights, most used first.
    public var airports: [Area] = []

    public init() {}

    private struct Tally { var first: Day, by: TravelMode?, days: Set<Int> }

    public init(visits: some Sequence<Visit>, places: [UUID: Place], journeys: some Sequence<Journey> = [Journey]()) {
        var countries: [String: Tally] = [:], states: [String: Tally] = [:], parks: [String: Tally] = [:], airports: [String: Tally] = [:]
        var cities: [String: (City, Set<Int>)] = [:], passed = Set<String>()
        func add(_ key: String, _ day: Day, _ by: TravelMode?, _ all: inout [String: Tally]) {
            if all[key] == nil { all[key] = Tally(first: day, by: by, days: [day.number]); return }
            if day < all[key]!.first { (all[key]!.first, all[key]!.by) = (day, by) }
            all[key]!.days.insert(day.number)
        }
        for visit in visits {
            guard let place = places[visit.placeID] else { continue }
            if visit.onlyPassedThrough {
                if place.country == "US", let region = place.region { passed.insert(region) }
                continue
            }
            let day = Day(visit.arrivedAt, in: visit.timeZone)
            if let park = place.park { add(park, day, visit.arrivedBy, &parks) }
            if let country = place.country { add(country, day, visit.arrivedBy, &countries) }
            if place.country == "US", let region = place.region { add(region, day, visit.arrivedBy, &states) }
            if place.kind != .park, let name = place.kind == .city ? place.name : place.city {
                let city = City(name: name, region: place.region, country: place.country, coordinate: place.coordinate, first: day, days: 1)
                if cities[city.id] == nil { cities[city.id] = (city, [day.number]) } else {
                    cities[city.id]!.1.insert(day.number)
                    if day < cities[city.id]!.0.first { cities[city.id]!.0.first = day }
                }
            }
        }
        for j in journeys where !j.leftOut && !j.needsCheck {
            if j.mode == .plane {
                for id in [j.fromPlaceID, j.toPlaceID] { if let p = id.flatMap({ places[$0] }), p.kind == .airport { add(p.name, j.day, nil, &airports) } }
            } else {
                for region in j.regions where region.hasPrefix("US-") { passed.insert(String(region.dropFirst(3))) }
            }
        }
        func areas(_ all: [String: Tally]) -> [Area] {
            all.map { Area(code: $0.key, first: $0.value.first, arrivedBy: $0.value.by, days: $0.value.days.count) }.sorted { ($1.first, $0.code) < ($0.first, $1.code) }
        }
        self.countries = areas(countries)
        self.states = areas(states).filter { $0.code != "DC" }
        self.parks = areas(parks)
        self.airports = areas(airports).sorted { ($1.days, $0.code) < ($0.days, $1.code) }
        passedStates = passed.subtracting(states.keys).subtracting(["DC"]).sorted()
        self.cities = cities.values.map { var c = $0.0; c.days = $0.1.count; return c }.sorted { ($0.name, $0.region ?? "") < ($1.name, $1.region ?? "") }
    }
}
