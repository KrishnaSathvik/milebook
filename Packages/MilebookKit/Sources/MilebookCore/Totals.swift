import Foundation

/// Totals over a set of journeys. Everything here is worked out from the journeys and nothing is stored twice.
public struct Totals: Hashable, Sendable {
    public var lifetime = DistanceSum.zero
    public var byYear: [Int: DistanceSum] = [:]
    /// Year times 100 plus month: 202608 is August 2026.
    public var byMonth: [Int: DistanceSum] = [:]
    /// Miles per travel mode within each year.
    public var byModeInYear: [Int: [TravelMode: DistanceSum]] = [:]
    /// Journeys that wait for a check and are not in any number above.
    public var waitingForCheck = 0

    public init() {}

    public init(_ journeys: some Sequence<Journey>) {
        var calendars: [String: Calendar] = [:]
        for journey in journeys {
            if journey.needsCheck && !journey.leftOut { waitingForCheck += 1 }
            let counted = journey.counted
            guard counted.total > 0 else { continue }
            let calendar = calendars[journey.timeZone] ?? Self.calendar(journey.timeZone)
            calendars[journey.timeZone] = calendar
            let day = calendar.dateComponents([.year, .month], from: journey.startedAt)
            let year = day.year ?? 0, month = day.month ?? 0
            lifetime += counted
            byYear[year, default: .zero] += counted
            byMonth[year * 100 + month, default: .zero] += counted
            byModeInYear[year, default: [:]][journey.mode, default: .zero] += counted
        }
    }

    public static func calendar(_ timeZone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZone) ?? .gmt
        return calendar
    }
}

/// Countries, states and cities, counted from visits. Going through never counts.
public struct PlaceCounts: Hashable, Sendable {
    /// Two-letter codes.
    public var countries: [String] = []
    /// US states.
    public var states: [String] = []
    public var cities: [Place] = []

    public init() {}

    public init(visits: some Sequence<Visit>, places: [UUID: Place]) {
        var countries = Set<String>(), states = Set<String>(), cities: [String: Place] = [:]
        for visit in visits where !visit.onlyPassedThrough {
            guard let place = places[visit.placeID] else { continue }
            if let country = place.country { countries.insert(country) }
            if place.country == "US", let region = place.region { states.insert(region) }
            if place.kind == .city {
                cities["\(place.name)|\(place.region ?? "")|\(place.country ?? "")"] = place
            }
        }
        self.countries = countries.sorted()
        self.states = states.sorted()
        self.cities = cities.values.sorted { ($0.name, $0.region ?? "") < ($1.name, $1.region ?? "") }
    }
}
