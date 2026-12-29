import Foundation

/// A made-up travel life, for the example in the app, previews and tests. The numbers are the ones in
/// DESIGN.md, section 7, and they add up. Nobody's real travels are in here.
public struct ExampleData: Sendable {
    public var source: Source
    public var places: [Place] = []
    public var visits: [Visit] = []
    public var trips: [Trip] = []
    public var journeys: [Journey] = []
    public var routes: [UUID: [RoutePiece]] = [:]
    public var entries: [JournalEntry] = []
    public var notices: [Notice] = []

    public static let coloradoTripID = id(1, 1)
    /// A drive across town, for pictures of the recording screen.
    public private(set) var demoDrive: [Coordinate] = []

    private struct File: Decodable {
        struct City: Decodable {
            var name: String, region: String, country: String, latitude: Double, longitude: Double
            init(from decoder: Decoder) throws {
                var c = try decoder.unkeyedContainer()
                name = try c.decode(String.self)
                region = try c.decode(String.self)
                country = try c.decode(String.self)
                latitude = try c.decode(Double.self)
                longitude = try c.decode(Double.self)
            }
        }
        /// Encoded lines along real roads and tracks.
        var coloradoLegs: [String]
        var highway1: [String]
        var train: String
        var review: [String: String]
        /// Day of the year, then miles by car, on foot, by bike and by plane. A sixth number means the car miles are estimated.
        var days2026: [[Double]]
        var cities: [City]
    }

    static let denver = "America/Denver"
    private static let mile = DistanceUnit.miles.meters

    /// The same id every time, so loading the example twice can't double it.
    static func id(_ group: UInt8, _ number: Int) -> UUID {
        UUID(uuid: (0x4D, 0x42, 0, 0, 0, 0, 0x40, group, 0x80, 0, 0, 0,
                    0, UInt8(number >> 16 & 0xFF), UInt8(number >> 8 & 0xFF), UInt8(number & 0xFF)))
    }

    static func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0, zone: String = denver) -> Date {
        Totals.calendar(zone).date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    public init() throws {
        guard let url = Bundle.module.url(forResource: "example", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        source = Source(id: Self.id(0, 1), kind: .example, name: "Example", importedAt: Self.date(2026, 12, 28))
        addCities(file.cities)
        addParks()
        addColorado(file.coloradoLegs)
        let flown = addFlights()
        addOtherTrips(file)
        addTripVisits()
        addEverydayMiles(flown: flown)
        addMilesOf2026(file.days2026)
        addReview(file.review)
        demoDrive = file.review["demo"].map(Polyline.decode) ?? []
        addMemories()
    }

    private mutating func add(_ mode: TravelMode, _ start: Date, hours: Double, recorded: Double, estimated: Double = 0,
                              from: UUID? = nil, to: UUID? = nil, trip: UUID? = nil, zone: String = denver, endZone: String? = nil) {
        journeys.append(Journey(
            id: Self.id(3, journeys.count + 1), tripID: trip, sourceID: source.id, fromPlaceID: from, toPlaceID: to,
            mode: mode, startedAt: start, endedAt: start.addingTimeInterval(hours * 3600), timeZone: zone,
            endTimeZone: endZone, distance: DistanceSum(recorded: recorded, estimated: estimated)
        ))
    }

    // MARK: Places

    private mutating func addCities(_ cities: [File.City]) {
        let years = ["MX": 2015, "GB": 2016, "FR": 2016, "IT": 2016, "JP": 2019, "TH": 2019, "IS": 2022]
        let states = ["OR": (2026, 6, 12), "MS": (2025, 4, 18), "HI": (2023, 11, 4), "AK": (2018, 6, 14), "FL": (2017, 3, 11), "NY": (2014, 10, 3)]
        for (index, city) in cities.enumerated() {
            let place = Place(id: Self.id(2, index + 1), name: city.name, kind: .city,
                              coordinate: Coordinate(city.latitude, city.longitude),
                              city: city.name, region: city.region.isEmpty ? nil : city.region, country: city.country)
            places.append(place)
            let day: (Int, Int, Int)
            if index < 7 { day = (2026, 8, 4) }
            else if let year = years[city.country] { day = (year, 9, 3 + index % 9) }
            else { day = states[city.region] ?? (2014 + index % 12, 1 + index % 11, 1 + index % 27) }
            let by: TravelMode = city.country != "US" || ["HI", "AK", "NY", "FL"].contains(city.region) ? .plane : city.region == "OR" ? .train : .car
            visits.append(Visit(id: Self.id(4, index + 1), placeID: place.id, sourceID: source.id, arrivedAt: Self.date(day.0, day.1, day.2),
                                leftAt: Self.date(day.0, day.1, day.2, 20), timeZone: Self.denver, arrivedBy: by))
        }
        // States you only went through: never counted as visited.
        let passed: [(String, String, Double, Double)] = [
            ("Pocatello", "ID", 42.8713, -112.4455), ("Dillon", "MT", 45.2163, -112.6375),
            ("Texarkana", "AR", 33.4418, -94.0377), ("Newark", "DE", 39.6837, -75.7497),
        ]
        for (index, p) in passed.enumerated() {
            let place = Place(id: Self.id(2, 500 + index), name: p.0, kind: .city, coordinate: Coordinate(p.2, p.3),
                              city: p.0, region: p.1, country: "US")
            places.append(place)
            visits.append(Visit(id: Self.id(4, 500 + index), placeID: place.id, sourceID: source.id, arrivedAt: Self.date(2021, 7, 2 + index),
                                timeZone: Self.denver, onlyPassedThrough: true))
        }
    }

    private mutating func addParks() {
        let parks: [(String, String, Double, Double, (Int, Int, Int))] = [
            ("Rocky Mountain", "CO", 40.4415, -105.7542, (2026, 8, 5)), ("Zion", "UT", 37.2594, -112.9507, (2025, 5, 11)),
            ("Yosemite", "CA", 37.7456, -119.5936, (2024, 9, 21)), ("Grand Canyon", "AZ", 36.0575, -112.1430, (2023, 4, 8)),
            ("Mount Rainier", "WA", 46.7860, -121.7350, (2022, 8, 13)), ("Yellowstone", "WY", 44.4605, -110.8281, (2021, 7, 5)),
            ("Great Smoky Mountains", "TN", 35.5628, -83.4985, (2019, 5, 25)), ("Everglades", "FL", 25.3950, -80.5831, (2017, 3, 12)),
            ("Arches", "UT", 38.7436, -109.4993, (2015, 6, 20)),
        ]
        for (index, p) in parks.enumerated() {
            let place = Place(id: Self.id(2, 700 + index), name: p.0, kind: .park, coordinate: Coordinate(p.2, p.3), region: p.1, country: "US", park: p.0)
            places.append(place)
            visits.append(Visit(id: Self.id(4, 700 + index), placeID: place.id, sourceID: source.id, arrivedAt: Self.date(p.4.0, p.4.1, p.4.2, 11),
                                leftAt: Self.date(p.4.0, p.4.1, p.4.2, 16), timeZone: Self.denver, arrivedBy: .car))
        }
    }

    private mutating func addStop(_ name: String, _ c: Coordinate, _ region: String) -> UUID {
        let place = Place(id: Self.id(2, 800 + places.count { $0.kind == .stop }), name: name, kind: .stop, coordinate: c, region: region, country: "US")
        places.append(place)
        return place.id
    }

    private func place(_ name: String) -> UUID { places.first { $0.name == name }!.id }

    // MARK: Trips

    private mutating func addColorado(_ encoded: [String]) {
        trips.append(Trip(id: Self.coloradoTripID, name: "Colorado loop", coverPhoto: "example-maroon-bells"))
        let stops = ["Denver", "Estes Park", "Steamboat Springs", "Glenwood Springs", "Aspen", "Vail", "Denver"]
        let times: [(hour: Int, minute: Int, hours: Double, moving: Double)] = [
            (9, 5, 1.9, 98), (8, 30, 6.2, 232), (10, 10, 3.1, 141), (14, 20, 1.2, 62), (8, 40, 4.9, 185), (11, 15, 2.4, 108),
        ]
        for (index, line) in encoded.enumerated() {
            let points = Polyline.decode(line)
            let t = times[index]
            add(.car, Self.date(2026, 8, 4 + index, t.hour, t.minute), hours: t.hours,
                recorded: Geo.length(of: points), from: place(stops[index]), to: place(stops[index + 1]),
                trip: Self.coloradoTripID)
            journeys[journeys.count - 1].movingTime = t.moving * 60
            routes[journeys.last!.id] = [RoutePiece(isEstimated: false, points: points)]
        }
        func stop(_ name: String, _ c: Coordinate, _ leg: Int, _ from: (Int, Int), _ to: (Int, Int), note: String? = nil, photo: String? = nil) {
            let journey = journeys.count - 6 + leg, line = routes[journeys[journey].id]![0].points
            journeys[journey].stops.append(JourneyStop(
                name: name, coordinate: c, arrivedAt: Self.date(2026, 8, 4 + leg, from.0, from.1), leftAt: Self.date(2026, 8, 4 + leg, to.0, to.1),
                along: Geo.distanceAlong(line, to: c), note: note, photo: photo))
        }
        stop("Trail Ridge", Coordinate(40.4415, -105.7542), 1, (9, 40), (11, 5), note: "Alpine visitor center")
        stop("Granby", Coordinate(40.0861, -105.9395), 1, (12, 20), (13, 5), note: "Lunch")
        stop("Independence Pass", Coordinate(39.1086, -106.5637), 4, (9, 32), (10, 14), photo: "example-independence-pass")
        stop("Leadville", Coordinate(39.2508, -106.2925), 4, (11, 24), (12, 31), note: "Lunch")
        stop("Idaho Springs", Coordinate(39.7425, -105.5136), 5, (12, 33), (13, 9))
    }

    private mutating func addOtherTrips(_ file: File) {
        let pacific = "America/Los_Angeles"
        trips.append(Trip(id: Self.id(1, 2), name: "Seattle to Los Angeles"))
        add(.train, Self.date(2026, 6, 12, 9, 50, zone: pacific), hours: 35, recorded: 1377 * Self.mile,
            from: place("Seattle"), to: place("Los Angeles"), trip: Self.id(1, 2), zone: pacific)
        routes[journeys.last!.id] = [RoutePiece(isEstimated: false, points: Polyline.decode(file.train))]

        trips.append(Trip(id: Self.id(1, 3), name: "Highway 1", coverPhoto: "example-bixby-bridge"))
        let lines = file.highway1.map(Polyline.decode)
        let ends = [addStop("Capitola", lines[0].first!, "CA"), addStop("Big Sur", lines[0].last!, "CA"),
                    addStop("Morro Bay", lines[1].last!, "CA"), addStop("Gaviota", lines[2].last!, "CA")]
        let length = lines.reduce(0) { $0 + Geo.length(of: $1) }
        for (day, line) in lines.enumerated() {
            add(.car, Self.date(2026, 5, 23 + day, [9, 10, 9][day], [30, 15, 50][day], zone: pacific), hours: [4.6, 5.2, 3.4][day],
                recorded: 252 * Self.mile * Geo.length(of: line) / length, from: ends[day], to: ends[day + 1], trip: Self.id(1, 3), zone: pacific)
            journeys[journeys.count - 1].movingTime = [1.9, 2.8, 2.2][day] * 3600
            routes[journeys.last!.id] = [RoutePiece(isEstimated: false, points: line)]
            // Everything on the trips has been looked at once.
            journeys[journeys.count - 1].checkReason = day < 2 ? .distance : nil
        }
        for i in journeys.indices where journeys[i].tripID == Self.coloradoTripID { journeys[i].checkReason = .distance }
        let bixby = Coordinate(36.3714, -121.9017)
        journeys[journeys.count - 3].stops = [JourneyStop(name: "Bixby Bridge", coordinate: bixby, arrivedAt: Self.date(2026, 5, 23, 11, 40, zone: pacific),
                                                         leftAt: Self.date(2026, 5, 23, 12, 45, zone: pacific), along: Geo.distanceAlong(lines[0], to: bixby),
                                                         photo: "example-bixby-bridge")]
    }

    /// The trips by train and along the coast stop somewhere too.
    private mutating func addTripVisits() {
        for (n, j) in journeys.enumerated() where j.tripID != nil && j.tripID != Self.coloradoTripID {
            for (k, id) in [j.fromPlaceID, j.toPlaceID].enumerated() {
                guard let id else { continue }
                let time = k == 0 ? j.startedAt : j.endedAt
                visits.append(Visit(id: Self.id(4, 900 + n * 2 + k), placeID: id, sourceID: source.id, arrivedAt: time, leftAt: time, timeZone: j.timeZone, arrivedBy: j.mode))
            }
        }
    }

    // MARK: Flights

    /// Real airports, shortest paths. Returns the miles flown per year, in meters.
    private mutating func addFlights() -> [Int: DistanceSum] {
        let airports: [(String, String, Double, Double, String?, String)] = [
            ("DEN", "Denver", 39.8561, -104.6737, "CO", "US"), ("JFK", "New York", 40.6413, -73.7781, "NY", "US"),
            ("LHR", "London", 51.47, -0.4543, nil, "GB"), ("FCO", "Rome", 41.8003, 12.2389, nil, "IT"),
            ("KEF", "Reykjavík", 63.985, -22.6056, nil, "IS"), ("MIA", "Miami", 25.7959, -80.2906, "FL", "US"),
            ("MEX", "Mexico City", 19.4363, -99.0721, nil, "MX"), ("SEA", "Seattle", 47.4502, -122.3088, "WA", "US"),
            ("ANC", "Anchorage", 61.1743, -149.9961, "AK", "US"), ("SFO", "San Francisco", 37.6189, -122.375, "CA", "US"),
            ("HNL", "Honolulu", 21.3187, -157.9242, "HI", "US"), ("NRT", "Tokyo", 35.7647, 140.3864, nil, "JP"),
            ("BKK", "Bangkok", 13.69, 100.7501, nil, "TH"),
        ]
        var byCode: [String: Place] = [:]
        for (index, a) in airports.enumerated() {
            let place = Place(id: Self.id(2, 600 + index), name: a.0, kind: .airport, coordinate: Coordinate(a.2, a.3),
                              city: a.1, region: a.4, country: a.5)
            places.append(place)
            byCode[a.0] = place
        }
        let flights: [(year: Int, month: Int, from: String, to: String, recorded: Bool)] = [
            (2014, 10, "DEN", "JFK", false), (2015, 9, "DEN", "MEX", true), (2016, 9, "JFK", "LHR", true),
            (2016, 9, "LHR", "FCO", false), (2017, 3, "DEN", "MIA", true), (2018, 6, "SEA", "ANC", false),
            (2018, 6, "DEN", "SEA", true), (2019, 9, "SFO", "NRT", true), (2019, 9, "NRT", "BKK", true),
            (2022, 9, "JFK", "KEF", true), (2023, 11, "SFO", "HNL", true), (2023, 11, "DEN", "SFO", true),
        ]
        var flown: [Int: DistanceSum] = [:]
        for (index, f) in flights.enumerated() {
            let a = byCode[f.from]!, b = byCode[f.to]!
            let meters = Geo.distance(a.coordinate, b.coordinate)
            for (leg, ends) in [(a, b), (b, a)].enumerated() {
                if f.to == "ANC" && leg == 0 { continue } // added below with its times
                let sum = f.recorded ? DistanceSum(recorded: meters) : DistanceSum(estimated: meters)
                add(.plane, Self.date(f.year, f.month, 3 + index % 2 + leg * 9), hours: meters / 830_000,
                    recorded: sum.recorded, estimated: sum.estimated, from: ends.0.id, to: ends.1.id)
                routes[journeys.last!.id] = [RoutePiece(isEstimated: !f.recorded,
                                                        points: Geo.shortestPath(ends.0.coordinate, ends.1.coordinate))]
                flown[f.year, default: .zero] += sum
            }
        }
        let a = byCode["SEA"]!, b = byCode["ANC"]!, meters = Geo.distance(a.coordinate, b.coordinate)
        add(.plane, Self.date(2018, 6, 14, 9, 35, zone: "America/Los_Angeles"), hours: 11.0 / 3, recorded: 0, estimated: meters, from: a.id, to: b.id,
            zone: "America/Los_Angeles", endZone: "America/Anchorage")
        routes[journeys.last!.id] = [RoutePiece(isEstimated: true, points: Geo.shortestPath(a.coordinate, b.coordinate))]
        flown[2018, default: .zero] += DistanceSum(estimated: meters)
        return flown
    }

    // MARK: Everyday miles, so that every year adds up

    public static let milesByYear: [Int: Double] = [
        2014: 4310, 2015: 6120, 2016: 9480, 2017: 11260, 2018: 14730, 2019: 17905, 2020: 3240,
        2021: 6870, 2022: 12415, 2023: 15640, 2024: 14118, 2025: 16702, 2026: 15416,
    ]
    public static let milesByMonthOf2026: [Double] = [640, 412, 1508, 980, 1335, 1764, 1190, 1422, 905, 2210, 1874, 1176]

    private mutating func addEverydayMiles(flown: [Int: DistanceSum]) {
        let years = (2014...2025).map { year in
            (year: year, rest: Self.milesByYear[year]! * Self.mile - (flown[year]?.total ?? 0))
        }
        let estimatedBefore2026 = (26_266.0 - 554) * Self.mile
        // More was worked out in the early years, when phones recorded less.
        let weights: [Int: Double] = [2015: 2900, 2016: 640, 2017: 3100, 2018: 500, 2019: 1700, 2020: 595, 2021: 1275, 2022: 2300, 2023: 1960, 2024: 1530, 2025: 1190]
        let scale = (estimatedBefore2026 - flown.values.reduce(0) { $0 + $1.estimated }) / weights.values.reduce(0, +)
        for (year, rest) in years {
            let share = min((weights[year] ?? 0) * scale / max(rest, 1), 1)
            for week in 0..<52 {
                let miles = rest / 52
                add(.car, Self.date(year, 1, 2).addingTimeInterval(Double(week) * 7 * 86_400), hours: miles / 70_000,
                    recorded: miles * (1 - share), estimated: miles * share)
            }
        }
    }

    private mutating func addMilesOf2026(_ days: [[Double]]) {
        for row in days {
            let day = Day(number: Day(year: 2026, month: 1, day: 1).number + Int(row[0]) - 1).start(in: Self.denver)
            let isEstimated = row.count > 5
            for (index, mode) in [TravelMode.car, .walk, .bike, .plane].enumerated() where row[index + 1] > 0.05 {
                let miles = row[index + 1], meters = miles * Self.mile
                let hours = [miles / 38, miles / 3, miles / 11, 0.6 + miles / 480][index]
                add(mode, day.addingTimeInterval([8.2, 17.5, 16, 7][index] * 3600), hours: hours,
                    recorded: isEstimated && index == 0 ? 0 : meters, estimated: isEstimated && index == 0 ? meters : 0)
            }
        }
        // The estimated car miles of the year come to 554, the rest of those days was recorded.
        let marked = journeys.indices.filter { journeys[$0].distance.estimated > 0 && journeys[$0].day.year == 2026 }
        let share = 554 * Self.mile / marked.reduce(0) { $0 + journeys[$1].distance.estimated }
        for i in marked {
            let total = journeys[i].distance.estimated
            journeys[i].distance = DistanceSum(recorded: total * (1 - share), estimated: total * share)
        }
    }

    // MARK: Things that need a look

    private mutating func addReview(_ lines: [String: String]) {
        func ends(_ a: (String, Coordinate), _ b: (String, Coordinate)) -> (UUID, UUID) { (addStop(a.0, a.1, "CO"), addStop(b.0, b.1, "CO")) }
        let missing = Polyline.decode(lines["missing"]!), twice = Polyline.decode(lines["duplicate"]!), wrong = Polyline.decode(lines["check"]!)
        var (a, b) = ends(("Union Station", missing.first!), ("Cheesman Park", missing.last!))
        add(.unknown, Self.date(2026, 1, 14, 17, 40), hours: 0.4, recorded: 0, estimated: Geo.length(of: missing), from: a, to: b)
        settleLast(.missingRoute, RoutePiece(isEstimated: true, points: missing))
        (a, b) = ends(("Civic Center", twice.first!), ("Denver Zoo", twice.last!))
        add(.car, Self.date(2026, 1, 12, 10, 5), hours: 0.24, recorded: Geo.length(of: twice), from: a, to: b)
        settleLast(.duplicate, RoutePiece(isEstimated: false, points: twice))
        journeys[journeys.count - 1].checkDetail = "Two phones recorded this drive at the same time."
        (a, b) = ends(("Union Station", wrong.first!), ("City Park", wrong.last!))
        add(.car, Self.date(2026, 1, 10, 13, 20), hours: 0.3, recorded: Geo.length(of: wrong), from: a, to: b)
        settleLast(.distance, RoutePiece(isEstimated: false, points: wrong))
        journeys[journeys.count - 1].originalMeters = 1116 * Self.mile
        journeys[journeys.count - 1].checkDetail = "For a moment your phone thought it was in Kansas City, so the recorded miles are too high."
        // One that was left out on purpose.
        (a, b) = ends(("Denver Zoo", twice.last!), ("Civic Center", twice.first!))
        add(.car, Self.date(2026, 1, 8, 15, 10), hours: 0.25, recorded: Geo.length(of: twice), from: a, to: b)
        settleLast(.duplicate, RoutePiece(isEstimated: false, points: twice.reversed()))
        journeys[journeys.count - 1].needsCheck = false
        journeys[journeys.count - 1].leftOut = true
    }

    private mutating func settleLast(_ reason: CheckReason, _ piece: RoutePiece) {
        journeys[journeys.count - 1].needsCheck = true
        journeys[journeys.count - 1].checkReason = reason
        routes[journeys.last!.id] = [piece]
    }

    // MARK: Memories

    private mutating func addMemories() {
        entries = [
            JournalEntry(id: Self.id(5, 1), tripID: Self.id(1, 3), date: Self.date(2026, 5, 23, 11, 40, zone: "America/Los_Angeles"), timeZone: "America/Los_Angeles",
                         title: "Bixby Bridge", text: "We pulled over before the bridge and stayed an hour. Not a cloud, and the water went from navy to green right under the cliffs. Best sandwich of the trip, eaten on the hood.",
                         placeName: "Big Sur", coordinate: Coordinate(36.3714, -121.9017), photo: "example-bixby-bridge"),
            JournalEntry(id: Self.id(5, 2), date: Self.date(2024, 6, 2, 8, 15), timeZone: Self.denver, title: "Dream Lake", text: "Snow on the trail in June, and nobody else at the water.",
                         placeName: "Dream Lake, Colorado", coordinate: Coordinate(40.3096, -105.6594), photo: "example-dream-lake"),
        ]
        notices = [
            Notice(id: Self.id(6, 1), kind: .recap, date: Self.date(2026, 12, 28, 9), title: "Your 2026 recap is ready", detail: "15,416 miles, one new state and a loop through Colorado.", about: "2026"),
            Notice(id: Self.id(6, 2), kind: .newState, date: Self.date(2026, 6, 12, 14), title: "First visit to Oregon", detail: "State number 25, by train.", about: "OR", isRead: true),
        ]
    }
}
