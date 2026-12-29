import Foundation

public enum TravelMode: String, Codable, CaseIterable, Sendable {
    case plane, car, train, walk, bike
    // In the product brief, not drawn.
    case run, motorcycle, bus, subway, boat, other, unknown

    /// The fastest this can really go, in meters per second. Anything above is a mistake in the data.
    public var topSpeed: Double {
        switch self {
        case .walk: 4
        case .run: 9
        case .bike: 25
        case .car, .motorcycle, .bus: 70
        case .subway: 45
        case .boat: 35
        case .train: 125
        case .plane, .other, .unknown: 330
        }
    }

    /// How much longer a real way is than a straight line. Used only for estimates.
    public var detour: Double {
        switch self {
        case .plane: 1
        case .boat, .train, .subway: 1.12
        default: 1.25
        }
    }

    /// Rides that can stop for lunch and go on as the same journey.
    public var hasStopsOnTheWay: Bool { [.car, .motorcycle, .bus, .bike].contains(self) }
}

/// Where a record came from. The original is always kept, so better code can read it again later.
public struct Source: Hashable, Codable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case googleTimeline, routeFile, photos, byHand, recordedHere, example, backup
    }

    public var id: UUID
    public var kind: Kind
    public var name: String
    public var importedAt: Date
    /// Name of the untouched original file, kept beside the database.
    public var original: String?

    public init(id: UUID = UUID(), kind: Kind, name: String, importedAt: Date, original: String? = nil) {
        self.id = id
        self.kind = kind
        self.name = name
        self.importedAt = importedAt
        self.original = original
    }
}

public struct Place: Hashable, Codable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case city, airport, park, stop, home, work, other }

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
    /// The US national park it is in.
    public var park: String?
    /// Left out of everything you share, with a wide circle around it.
    public var isPrivate: Bool
    /// The name is only the nearest town, so a better one may be looked up later.
    public var isNameGuessed: Bool
    /// What the place is called in the file it came from. Two files that agree on it mean the same place.
    public var reference: String?

    public init(id: UUID = UUID(), name: String, kind: Kind, coordinate: Coordinate,
                city: String? = nil, region: String? = nil, country: String? = nil, park: String? = nil,
                isPrivate: Bool = false, isNameGuessed: Bool = false, reference: String? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.coordinate = coordinate
        self.city = city
        self.region = region
        self.country = country
        self.park = park
        self.isPrivate = isPrivate
        self.isNameGuessed = isNameGuessed
        self.reference = reference
    }
}

public struct Visit: Hashable, Codable, Identifiable, Sendable {
    public var id: UUID
    public var placeID: UUID
    public var sourceID: UUID?
    public var arrivedAt: Date
    public var leftAt: Date?
    /// Time zone of the place, so an evening stays an evening.
    public var timeZone: String
    /// Going through a place never counts as visiting it.
    public var onlyPassedThrough: Bool
    /// How you got there, when that is known.
    public var arrivedBy: TravelMode?

    public init(id: UUID = UUID(), placeID: UUID, sourceID: UUID? = nil, arrivedAt: Date, leftAt: Date? = nil,
                timeZone: String, onlyPassedThrough: Bool = false, arrivedBy: TravelMode? = nil) {
        self.id = id
        self.placeID = placeID
        self.sourceID = sourceID
        self.arrivedAt = arrivedAt
        self.leftAt = leftAt
        self.timeZone = timeZone
        self.onlyPassedThrough = onlyPassedThrough
        self.arrivedBy = arrivedBy
    }
}

public struct Trip: Hashable, Codable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    /// "example-…" is a picture in the app, anything else is a file in the app's own photo folder.
    public var coverPhoto: String?
    /// Milebook put this trip together, so it may be put together again after another import.
    public var isAutomatic: Bool
    public var coverChoice: CoverChoice

    /// Who decided about the cover photo.
    public enum CoverChoice: String, Codable, Sendable {
        /// Nobody yet, so Milebook may pick one when it is allowed to see the person's photos.
        case open
        /// Milebook picked it. It goes away again when the person no longer shares their photos.
        case automatic
        /// The person chose this photo, or chose to have none. Milebook leaves it alone.
        case byHand
    }

    public init(id: UUID = UUID(), name: String, coverPhoto: String? = nil, isAutomatic: Bool = false, coverChoice: CoverChoice? = nil) {
        self.id = id
        self.name = name
        self.coverPhoto = coverPhoto
        self.isAutomatic = isAutomatic
        self.coverChoice = coverChoice ?? (coverPhoto == nil ? .open : .byHand)
    }

    /// Backups from before Milebook could pick photos don't say who chose.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let photo = try c.decodeIfPresent(String.self, forKey: .coverPhoto)
        self.init(id: try c.decode(UUID.self, forKey: .id), name: try c.decode(String.self, forKey: .name), coverPhoto: photo,
                  isAutomatic: try c.decode(Bool.self, forKey: .isAutomatic), coverChoice: try c.decodeIfPresent(CoverChoice.self, forKey: .coverChoice))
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

/// A stop on the way that is too short to end the journey: lunch, a pass, a view.
public struct JourneyStop: Hashable, Codable, Sendable {
    public var name: String
    public var coordinate: Coordinate
    public var arrivedAt: Date
    public var leftAt: Date
    /// Meters from the start of the journey.
    public var along: Double
    public var note: String?
    public var photo: String?

    public init(name: String, coordinate: Coordinate, arrivedAt: Date, leftAt: Date, along: Double,
                note: String? = nil, photo: String? = nil) {
        self.name = name
        self.coordinate = coordinate
        self.arrivedAt = arrivedAt
        self.leftAt = leftAt
        self.along = along
        self.note = note
        self.photo = photo
    }
}

/// Why a journey waits in Review journeys.
public enum CheckReason: String, Codable, CaseIterable, Sendable {
    /// You were at one place and then at another, and nothing was recorded in between.
    case missingRoute
    /// Another record has the same journey at the same time.
    case duplicate
    /// The miles in the file can't be right.
    case distance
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
    /// Time zone where it ended, when it is another one.
    public var endTimeZone: String?
    /// Miles with location samples behind them, and miles that were worked out. Both in meters.
    public var distance: DistanceSum
    /// Time on the move, in seconds, without the stops. Nil when it isn't known.
    public var movingTime: Double?
    /// True until the person has settled a problem with it.
    public var needsCheck: Bool
    /// The person chose to keep it out of the totals.
    public var leftOut: Bool
    /// What was wrong with it. Stays after it has been settled, so Review journeys can still show it.
    public var checkReason: CheckReason?
    /// One sentence on what went wrong, for the Check distance screen.
    public var checkDetail: String?
    /// Meters as the source had them, when they were not believed.
    public var originalMeters: Double?
    public var duplicateOf: UUID?
    /// The mode is a guess until this is true.
    public var isModeSure: Bool
    public var stops: [JourneyStop]
    /// States you went through on the ground, "US-CO". Only counted as passed through.
    public var regions: [String]
    public var flightNumber: String?
    public var name: String?
    /// False when only the day is known, as with most old flights.
    public var isTimeKnown: Bool

    public init(id: UUID = UUID(), tripID: UUID? = nil, sourceID: UUID, fromPlaceID: UUID? = nil, toPlaceID: UUID? = nil,
                mode: TravelMode, startedAt: Date, endedAt: Date, timeZone: String, endTimeZone: String? = nil, distance: DistanceSum,
                movingTime: Double? = nil, needsCheck: Bool = false, leftOut: Bool = false,
                checkReason: CheckReason? = nil, checkDetail: String? = nil, originalMeters: Double? = nil, duplicateOf: UUID? = nil,
                isModeSure: Bool = true, stops: [JourneyStop] = [], regions: [String] = [], flightNumber: String? = nil, name: String? = nil, isTimeKnown: Bool = true) {
        self.id = id
        self.tripID = tripID
        self.sourceID = sourceID
        self.fromPlaceID = fromPlaceID
        self.toPlaceID = toPlaceID
        self.mode = mode
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.timeZone = timeZone
        self.endTimeZone = endTimeZone
        self.distance = distance
        self.movingTime = movingTime
        self.needsCheck = needsCheck
        self.leftOut = leftOut
        self.checkReason = checkReason
        self.checkDetail = checkDetail
        self.originalMeters = originalMeters
        self.duplicateOf = duplicateOf
        self.isModeSure = isModeSure
        self.stops = stops
        self.regions = regions
        self.flightNumber = flightNumber
        self.name = name
        self.isTimeKnown = isTimeKnown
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

    /// Time on the move, or the whole time when stops are not known.
    public var travelTime: Double { movingTime ?? max(endedAt.timeIntervalSince(startedAt), 0) }

    public var day: Day { Day(startedAt, in: timeZone) }
}

/// A photo and a few lines about one place on one day.
public struct JournalEntry: Hashable, Codable, Identifiable, Sendable {
    public var id: UUID
    public var tripID: UUID?
    public var date: Date
    public var timeZone: String
    public var title: String
    public var text: String
    public var placeName: String
    public var coordinate: Coordinate?
    public var photo: String?

    public init(id: UUID = UUID(), tripID: UUID? = nil, date: Date, timeZone: String, title: String, text: String,
                placeName: String = "", coordinate: Coordinate? = nil, photo: String? = nil) {
        self.id = id
        self.tripID = tripID
        self.date = date
        self.timeZone = timeZone
        self.title = title
        self.text = text
        self.placeName = placeName
        self.coordinate = coordinate
        self.photo = photo
    }

    public var day: Day { Day(date, in: timeZone) }
}

/// A line under the bell.
public struct Notice: Hashable, Codable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case importDone, review, newState, newCountry, park, milestone, journeyDone, recap, tracking
    }

    public var id: UUID
    public var kind: Kind
    public var date: Date
    public var title: String
    public var detail: String
    /// What it is about, so a tap can open it: a journey, a state code or a year.
    public var about: String?
    public var isRead: Bool

    public init(id: UUID = UUID(), kind: Kind, date: Date, title: String, detail: String, about: String? = nil, isRead: Bool = false) {
        self.id = id
        self.kind = kind
        self.date = date
        self.title = title
        self.detail = detail
        self.about = about
        self.isRead = isRead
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

    public var firstDay: Day? { legs.first?.journey.day }
    public var lastDay: Day? { legs.last.map { Day($0.journey.endedAt, in: $0.journey.endTimeZone ?? $0.journey.timeZone) } }

    /// Which day of the trip this is, counted from 1, and how many there are.
    public func dayNumber(_ day: Day) -> (Int, Int)? {
        guard let firstDay, let lastDay, day >= firstDay, day <= lastDay else { return nil }
        return (day.number - firstDay.number + 1, lastDay.number - firstDay.number + 1)
    }
}
