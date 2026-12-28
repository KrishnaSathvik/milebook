import Foundation

/// Puts journeys together into trips: from leaving home to coming back, with at least one night away.
public struct TripFinder {
    public struct Found: Sendable {
        public var name: String
        public var journeyIDs: [UUID]
    }

    /// Farther than this from home is away.
    static let away = 60_000.0
    /// Longer than this is a move, not a trip.
    static let longest = 45

    private let places: [UUID: Place]
    private let geography: Geography

    public init(places: [UUID: Place], geography: Geography = .shared) {
        self.places = places
        self.geography = geography
    }

    public func trips(journeys: [Journey], visits: [Visit]) -> [Found] {
        let nights = nights(journeys, visits)
        guard let first = nights.first?.day, let last = nights.last?.day, last > first else { return [] }
        let homes = homes(nights)
        let byDay = Dictionary(nights.map { ($0.day.number, $0.place) }, uniquingKeysWith: { a, _ in a })
        let moves = journeys.filter { !$0.leftOut }.sorted { $0.startedAt < $1.startedAt }
        var result: [Found] = []
        var start: Int?, spots: [Place] = [], known: Place?, unknownNights = 0
        for n in first.number...(last.number + 1) {
            if let here = byDay[n] { (known, unknownNights) = (here, 0) } else { unknownNights += 1; if unknownNights > 3 { known = nil } }
            let isAway = n <= last.number && known.map { p in homes[n / 30].map { Geo.quickDistance($0.coordinate, p.coordinate) > Self.away } ?? false } ?? false
            if isAway {
                if start == nil { (start, spots) = (n, []) }
                if byDay[n] != nil { spots.append(known!) }
            } else if let from = start {
                start = nil
                guard n - from <= Self.longest, !spots.isEmpty else { continue }
                // The night of day n is spent at home again, so the way back is on day n.
                let mine = moves.filter { $0.day.number >= from && $0.day.number <= n && $0.tripID == nil }
                let trip = trim(mine, home: homes[from / 30], firstNight: from, lastDay: n)
                guard !trip.isEmpty, trip.contains(where: { $0.distance.total > 40_000 }) else { continue }
                result.append(Found(name: name(spots), journeyIDs: trip.map(\.id)))
            }
        }
        return result
    }

    /// The commute on the morning of the departure, and the errand on the evening of the return, stay out.
    private func trim(_ journeys: [Journey], home: Place?, firstNight: Int, lastDay: Int) -> [Journey] {
        guard let home else { return journeys }
        func isFar(_ id: UUID?) -> Bool { id.flatMap { places[$0] }.map { Geo.quickDistance($0.coordinate, home.coordinate) > Self.away } ?? false }
        guard let first = journeys.firstIndex(where: { isFar($0.toPlaceID) }), let last = journeys.lastIndex(where: { isFar($0.fromPlaceID) || isFar($0.toPlaceID) }) else { return [] }
        return Array(journeys[first...max(first, last)])
    }

    // MARK: Nights

    private struct Night { var day: Day, place: Place }

    /// Where someone was at three in the morning.
    private func nights(_ journeys: [Journey], _ visits: [Visit]) -> [Night] {
        var result: [Int: Place] = [:]
        for v in visits.sorted(by: { $0.arrivedAt < $1.arrivedAt }) {
            guard let place = places[v.placeID] else { continue }
            let end = v.leftAt ?? v.arrivedAt
            let from = Day(v.arrivedAt.addingTimeInterval(-3 * 3600), in: v.timeZone).number, to = Day(end.addingTimeInterval(-3 * 3600), in: v.timeZone).number
            // The night after day n: from the evening of n to three in the morning of n + 1.
            if to > from { for n in from..<min(to, from + 400) { result[n] = place } }
        }
        // No visit, but the last journey of the day says where it ended.
        for j in journeys where !j.needsCheck {
            guard let place = j.toPlaceID.flatMap({ places[$0] }), place.kind != .airport else { continue }
            let n = Day(j.endedAt.addingTimeInterval(-3 * 3600), in: j.endTimeZone ?? j.timeZone).number
            let hour = Totals.calendar(j.endTimeZone ?? j.timeZone).component(.hour, from: j.endedAt)
            if result[n] == nil, hour >= 16 || hour < 3 { result[n] = place }
        }
        return result.map { Night(day: Day(number: $0.key), place: $0.value) }.sorted { $0.day < $1.day }
    }

    /// Home for each stretch of 30 days: where most nights around it were spent. People move, so it can change.
    private func homes(_ nights: [Night]) -> [Int: Place] {
        var clusters: [(place: Place, nights: [Int])] = []
        for n in nights {
            if let i = clusters.firstIndex(where: { Geo.quickDistance($0.place.coordinate, n.place.coordinate) < 25_000 }) {
                clusters[i].nights.append(n.day.number)
                if n.place.kind == .home { clusters[i].place = n.place }
            } else { clusters.append((n.place, [n.day.number])) }
        }
        var result: [Int: Place] = [:]
        guard let first = nights.first?.day.number, let last = nights.last?.day.number else { return [:] }
        for block in (first / 30)...(last / 30) {
            let middle = block * 30 + 15
            var best: (Int, Place)?
            for reach in [45, 100, 400] {
                for c in clusters {
                    let low = c.nights.lowerBound { $0 >= middle - reach }, high = c.nights.lowerBound { $0 > middle + reach }
                    if high - low > (best?.0 ?? 0) { best = (high - low, c.place) }
                }
                if let best, best.0 >= 10 { break }
            }
            result[block] = best?.1
        }
        return result
    }

    // MARK: Names

    /// "Aspen, Colorado", "Colorado and Utah", "Japan".
    func name(_ nights: [Place]) -> String {
        func country(_ code: String) -> String { Locale(identifier: "en_US").localizedString(forRegionCode: code) ?? code }
        func state(_ code: String) -> String { geography.states.name(code) ?? code }
        func list(_ all: [String]) -> String { all.count == 2 ? "\(all[0]) and \(all[1])" : all.dropLast().joined(separator: ", ") + " and " + (all.last ?? "") }
        let countries = nights.compactMap(\.country).uniqued()
        guard let only = countries.first else { return "Trip" }
        if countries.count > 1 { return countries.count <= 3 ? list(countries.map(country)) : "\(countries.count) countries" }
        let cities = nights.compactMap(\.city).uniqued()
        if only == "US" {
            let states = nights.compactMap(\.region).uniqued()
            if states.count > 3 { return "\(states.count) states" }
            if states.count > 1 { return list(states.map(state)) }
            if cities.count == 1, let s = states.first { return cities[0] == state(s) ? cities[0] : "\(cities[0]), \(state(s))" }
            if cities.count == 2 { return list(cities) }
            return states.first.map(state) ?? cities.first ?? "Trip"
        }
        if cities.count == 1 { return "\(cities[0]), \(country(only))" }
        return cities.count == 2 ? list(cities) : country(only)
    }
}

extension Array where Element: Hashable {
    /// Each element once, in the order it first came up.
    public func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
