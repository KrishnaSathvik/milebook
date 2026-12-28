import Foundation

public enum TravelMode: String, Codable, CaseIterable, Sendable {
    case plane, car, train, walk, bike
    // In the product brief, not drawn yet.
    case run, motorcycle, bus, subway, boat, other, unknown
}

/// Where a record came from. The original is always kept, so better code can read it again later.
public struct Source: Hashable, Codable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case googleTimeline, routeFile, photos, byHand, recordedHere, example
    }

    public var id: UUID
    public var kind: Kind
    public var name: String
    public var importedAt: Date

    public init(id: UUID = UUID(), kind: Kind, name: String, importedAt: Date) {
        self.id = id
        self.kind = kind
        self.name = name
        self.importedAt = importedAt
    }
}

public struct Place: Hashable, Codable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case city, airport, park, stop, other }

    public var id: UUID
    public var name: String
    public var kind: Kind
    public var coordinate: Coordinate
    /// The city this place is in, or its own name for a city.
    public var city: String?
    /// State or province, "CO".
    public var region: String?
    /// Two-letter country code, "US".
    public var country: String?

    public init(id: UUID = UUID(), name: String, kind: Kind, coordinate: Coordinate,
                city: String? = nil, region: String? = nil, country: String? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.coordinate = coordinate
        self.city = city
        self.region = region
        self.country = country
    }
}

public struct Visit: Hashable, Codable, Identifiable, Sendable {
    public var id: UUID
    public var placeID: UUID
    public var arrivedAt: Date
    /// Time zone of the place, so an evening stays an evening.
    public var timeZone: String
    /// Going through a place never counts as visiting it.
    public var onlyPassedThrough: Bool

    public init(id: UUID = UUID(), placeID: UUID, arrivedAt: Date, timeZone: String, onlyPassedThrough: Bool = false) {
        self.id = id
        self.placeID = placeID
        self.arrivedAt = arrivedAt
        self.timeZone = timeZone
        self.onlyPassedThrough = onlyPassedThrough
    }
}

public struct Trip: Hashable, Codable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    /// Name of a picture. Later this is a photo in the person's own library.
    public var coverPhoto: String?

    public init(id: UUID = UUID(), name: String, coverPhoto: String? = nil) {
        self.id = id
        self.name = name
        self.coverPhoto = coverPhoto
    }
}

/// One piece of a journey's line. A journey can mix recorded pieces with estimated gaps,
/// and each piece keeps its own kind, so a gap is never drawn solid.
public struct RoutePiece: Hashable, Codable, Sendable {
    public var isEstimated: Bool
    public var points: [Coordinate]

    public init(isEstimated: Bool, points: [Coordinate]) {
        self.isEstimated = isEstimated
        self.points = points
    }

    public var meters: Double { Geo.length(of: points) }
}

/// One movement from a place to another place.
public struct Journey: Hashable, Codable, Identifiable, Sendable {
    public var id: UUID
    public var tripID: UUID?
    public var sourceID: UUID
    public var fromPlaceID: UUID?
    public var toPlaceID: UUID?
    public var mode: TravelMode
    public var startedAt: Date
    public var endedAt: Date
    /// Time zone where it started. The day, month and year of a journey are read in this zone.
    public var timeZone: String
    /// Miles with location samples behind them, and miles that were worked out. Both in meters.
    public var distance: DistanceSum
    /// Time on the move, in seconds, without the stops. Nil when it isn't known.
    public var movingTime: Double?
    /// True until the person has settled a problem with it.
    public var needsCheck: Bool
    /// The person chose to keep it out of the totals.
    public var leftOut: Bool

    public init(id: UUID = UUID(), tripID: UUID? = nil, sourceID: UUID, fromPlaceID: UUID? = nil, toPlaceID: UUID? = nil,
                mode: TravelMode, startedAt: Date, endedAt: Date, timeZone: String, distance: DistanceSum,
                movingTime: Double? = nil, needsCheck: Bool = false, leftOut: Bool = false) {
        self.id = id
        self.tripID = tripID
        self.sourceID = sourceID
        self.fromPlaceID = fromPlaceID
        self.toPlaceID = toPlaceID
        self.mode = mode
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.timeZone = timeZone
        self.distance = distance
        self.movingTime = movingTime
        self.needsCheck = needsCheck
        self.leftOut = leftOut
    }

    public var kind: DistanceKind {
        if needsCheck { return .needsCheck }
        if distance.total <= 0 { return .placeOnly }
        return distance.estimated > 0 ? .estimated : .recorded
    }

    /// What this journey adds to a total. Nothing, until it has been checked.
    public var counted: DistanceSum {
        needsCheck || leftOut ? .zero : distance
    }
}

/// Everything about one trip that its screen shows.
public struct TripDetail: Hashable, Sendable {
    public struct Leg: Hashable, Identifiable, Sendable {
        public var journey: Journey
        public var from: Place?
        public var to: Place?
        public var route: [RoutePiece]
        public var id: UUID { journey.id }

        public init(journey: Journey, from: Place?, to: Place?, route: [RoutePiece]) {
            self.journey = journey
            self.from = from
            self.to = to
            self.route = route
        }
    }

    public var trip: Trip
    public var legs: [Leg]

    public init(trip: Trip, legs: [Leg]) {
        self.trip = trip
        self.legs = legs
    }

    public var distance: DistanceSum { legs.reduce(.zero) { $0 + $1.journey.counted } }

    /// Named stops in the order you reached them, each once. The last one is where the trip ends.
    public var stops: [Place] {
        var result: [Place] = []
        for place in legs.flatMap({ [$0.from, $0.to] }).compactMap({ $0 }) where !result.contains(where: { $0.id == place.id }) {
            result.append(place)
        }
        return result
    }

    public var end: Place? { legs.last?.to }
}
