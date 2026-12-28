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

    public static let coloradoTripID = id(1, 1)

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
        var coloradoLegs: [String]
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
        addColorado(file.coloradoLegs)
        let flown = addFlights()
        addOtherTrips()
        addEverydayMiles(flown: flown)
        addMilesOf2026()
    }

    private mutating func add(_ mode: TravelMode, _ start: Date, hours: Double, recorded: Double, estimated: Double = 0,
                              from: UUID? = nil, to: UUID? = nil, trip: UUID? = nil, zone: String = denver) {
        journeys.append(Journey(
            id: Self.id(3, journeys.count + 1), tripID: trip, sourceID: source.id, fromPlaceID: from, toPlaceID: to,
            mode: mode, startedAt: start, endedAt: start.addingTimeInterval(hours * 3600), timeZone: zone,
            distance: DistanceSum(recorded: recorded, estimated: estimated)
        ))
    }

    // MARK: Places

    private mutating func addCities(_ cities: [File.City]) {
        let years = ["MX": 2015, "GB": 2016, "FR": 2016, "IT": 2016, "JP": 2019, "TH": 2019, "IS": 2022]
        let states = ["OR": (2026, 6, 12), "MS": (2025, 4, 18), "HI": (2023, 11, 4), "AK": (2018, 7, 6), "FL": (2017, 3, 11), "NY": (2014, 10, 3)]
        for (index, city) in cities.enumerated() {
            let place = Place(id: Self.id(2, index + 1), name: city.name, kind: .city,
                              coordinate: Coordinate(city.latitude, city.longitude),
                              city: city.name, region: city.region.isEmpty ? nil : city.region, country: city.country)
            places.append(place)
            let day: (Int, Int, Int)
            if index < 7 { day = (2026, 8, 4) }
            else if let year = years[city.country] { day = (year, 9, 3 + index % 9) }
            else { day = states[city.region] ?? (2014 + index % 12, 1 + index % 11, 1 + index % 27) }
            visits.append(Visit(id: Self.id(4, index + 1), placeID: place.id,
                                arrivedAt: Self.date(day.0, day.1, day.2), timeZone: Self.denver))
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
            visits.append(Visit(id: Self.id(4, 500 + index), placeID: place.id, arrivedAt: Self.date(2021, 7, 2 + index),
                                timeZone: Self.denver, onlyPassedThrough: true))
        }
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
    }

    private mutating func addOtherTrips() {
        let pacific = "America/Los_Angeles"
        trips.append(Trip(id: Self.id(1, 2), name: "Seattle to Los Angeles"))
        add(.train, Self.date(2026, 6, 12, 9, 50, zone: pacific), hours: 35, recorded: 1377 * Self.mile,
            from: place("Seattle"), to: place("Los Angeles"), trip: Self.id(1, 2), zone: pacific)
        trips.append(Trip(id: Self.id(1, 3), name: "Highway 1"))
        for day in 0..<3 {
            add(.car, Self.date(2026, 5, 23 + day, 10, zone: pacific), hours: 3, recorded: 84 * Self.mile,
                trip: Self.id(1, 3), zone: pacific)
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
            (2014, 10, "DEN", "JFK", true), (2015, 9, "DEN", "MEX", true), (2016, 9, "JFK", "LHR", true),
            (2016, 9, "LHR", "FCO", true), (2017, 3, "DEN", "MIA", true), (2018, 7, "SEA", "ANC", false),
            (2018, 7, "DEN", "SEA", true), (2019, 9, "SFO", "NRT", false), (2019, 9, "NRT", "BKK", false),
            (2022, 9, "JFK", "KEF", true), (2023, 11, "SFO", "HNL", true), (2023, 11, "DEN", "SFO", true),
        ]
        var flown: [Int: DistanceSum] = [:]
        for (index, f) in flights.enumerated() {
            let a = byCode[f.from]!, b = byCode[f.to]!
            let meters = Geo.distance(a.coordinate, b.coordinate)
            for (leg, ends) in [(a, b), (b, a)].enumerated() {
                let sum = f.recorded ? DistanceSum(recorded: meters) : DistanceSum(estimated: meters)
                add(.plane, Self.date(f.year, f.month, 3 + index % 2 + leg * 9), hours: meters / 830_000,
                    recorded: sum.recorded, estimated: sum.estimated, from: ends.0.id, to: ends.1.id)
                routes[journeys.last!.id] = [RoutePiece(isEstimated: !f.recorded,
                                                        points: Geo.shortestPath(ends.0.coordinate, ends.1.coordinate))]
                flown[f.year, default: .zero] += sum
            }
        }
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
        let share = (estimatedBefore2026 - flown.values.reduce(0) { $0 + $1.estimated }) / years.reduce(0) { $0 + $1.rest }
        for (year, rest) in years {
            for week in 0..<52 {
                let miles = rest / 52
                add(.car, Self.date(year, 1, 2).addingTimeInterval(Double(week) * 7 * 86_400), hours: miles / 70_000,
                    recorded: miles * (1 - share), estimated: miles * share)
            }
        }
    }

    private mutating func addMilesOf2026() {
        let done = Totals(journeys.filter { Totals.calendar($0.timeZone).component(.year, from: $0.startedAt) == 2026 })
        let quiet: [Int: Double] = [2: 363.25, 6: 338.25]
        let colorado = done.byModeInYear[2026]?[.car]?.total ?? 0
        let otherCar = (5214 * Self.mile - colorado - quiet.values.reduce(0, +) * Self.mile) / 10
        for month in 1...12 {
            let walk = 39 * Self.mile, bike = 9.75 * Self.mile
            let already = done.byMonth[202600 + month]?.total ?? 0
            let car = quiet[month].map { $0 * Self.mile } ?? otherCar
            let plane = Self.milesByMonthOf2026[month - 1] * Self.mile - walk - bike - car - already
            let estimated = 554 / 12 * Self.mile
            add(.walk, Self.date(2026, month, 5), hours: 13, recorded: walk)
            add(.bike, Self.date(2026, month, 7), hours: 1, recorded: bike)
            add(.car, Self.date(2026, month, 10), hours: 6, recorded: car - estimated, estimated: estimated)
            if plane > Self.mile { add(.plane, Self.date(2026, month, 16), hours: 3, recorded: plane) }
        }
    }
}
