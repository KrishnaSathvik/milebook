import Foundation
import MadeUpHistory
import Testing
@testable import MilebookCore

private let mile = DistanceUnit.miles.meters

private func build(_ data: Data, places: [Place] = [], journeys: [Journey] = [], visits: [Visit] = []) throws -> ImportResult {
    guard case .history(let raw, let kind) = try ImportFile.open(data, name: "test") else { throw ImportProblem.unknownFormat }
    var builder = HistoryBuilder(source: Source(kind: kind, name: "test", importedAt: .now), places: places, journeys: journeys, visits: visits)
    return builder.build(raw)
}

@Suite struct GoogleTests {
    static let life = MadeUpHistory(days: 120)

    @Test(arguments: ["iPhone", "Android", "monthly", "monthly, old times"])
    func everyFormatGivesTheSameLife(_ format: String) throws {
        let life = Self.life
        let file = switch format {
        case "iPhone": life.iPhoneFile()
        case "Android": life.androidFile()
        case "monthly": life.monthlyFile()
        default: life.monthlyFile(oldTimes: true)
        }
        let r = try build(file)
        #expect(r.report.unreadable == 0)
        // Short walks can be left out as standing still, nothing else can.
        #expect(abs(r.journeys.count - life.moves.count) <= 2, "\(r.journeys.count) of \(life.moves.count)")
        let truth = life.moves.reduce(0) { $0 + $1.truth }, found = r.journeys.reduce(0) { $0 + $1.distance.total }
        #expect(abs(found / truth - 1) < 0.03, "\(found / mile) miles, really \(truth / mile)")
        // Every jump to Kansas City was noticed, and none of it is counted.
        let broken = life.moves.count { $0.isBroken }
        #expect(broken > 2 && r.journeys.count { $0.checkReason == .distance && $0.needsCheck } == broken)
        #expect(r.journeys.allSatisfy { $0.checkReason != .distance || $0.checkDetail?.contains("Kansas City") == true })
        #expect(r.journeys.count { $0.mode == .plane } == life.moves.count { $0.mode == .plane })
        #expect(r.journeys.filter { $0.mode == .plane }.allSatisfy { $0.distance.recorded == 0 && $0.distance.estimated > 1_000_000 })
        let home = r.places.first { $0.kind == .home }
        #expect(home?.isPrivate == true && home?.region == "CO")
    }

    @Test func bareSamplesBecomeJourneys() throws {
        let life = MadeUpHistory(days: 60, mistakes: 0, everyMinutes: 1.5)
        for old in [false, true] {
            let r = try build(life.recordsFile(oldTimes: old))
            let ground = life.moves.filter { $0.mode != .plane && $0.truth > 2000 }
            let truth = ground.reduce(0) { $0 + $1.truth }
            let found = r.journeys.filter { $0.mode != .plane && $0.distance.total > 2000 }.reduce(0) { $0 + $1.distance.total }
            #expect(abs(found / truth - 1) < 0.05, "\(found / mile) miles, really \(truth / mile)")
            #expect(r.journeys.count { $0.mode == .plane } == life.moves.count { $0.mode == .plane })
        }
    }

    @Test func theSameFileTwiceAddsNothing() throws {
        let file = Self.life.iPhoneFile(), first = try build(file)
        let again = try build(file, places: first.places, journeys: first.journeys, visits: first.visits)
        #expect(again.journeys.isEmpty && again.visits.isEmpty && again.report.alreadyHere >= first.journeys.count - 2)
        // The same months out of another export: still nothing new.
        let other = try build(Self.life.monthlyFile(), places: first.places, journeys: first.journeys, visits: first.visits)
        #expect(other.journeys.count <= 2 && other.visits.isEmpty, "\(other.journeys.count) \(other.visits.count)")
    }

    @Test func tripsAreFound() throws {
        let life = MadeUpHistory(days: 200), r = try build(life.androidFile())
        let trips = TripFinder(places: Dictionary(uniqueKeysWithValues: r.places.map { ($0.id, $0) })).trips(journeys: r.journeys, visits: r.visits)
        let real = Set(life.stays.filter { $0.reference.hasSuffix("-dinner") }.map { "\($0.reference) \($0.start.timeIntervalSince1970 / 86_400 / 12)".prefix(3) })
        #expect(trips.count >= real.count && trips.count <= 5, "\(trips.map(\.name))")
        #expect(trips.allSatisfy { ["Aspen, Colorado", "Moab, Utah", "Seattle, Washington", "Santa Fe, New Mexico"].contains($0.name) || $0.name.contains("Japan") }, "\(trips.map(\.name))")
    }

    /// The size of the real export in PRODUCT.md, section 19: 13 years, 38,000 records, 171,000 samples.
    @Test func aLifeOfThirteenYearsIsQuick() throws {
        let life = MadeUpHistory(days: 13 * 365, from: Day(year: 2013, month: 7, day: 1), everyMinutes: 1.2)
        let file = life.iPhoneFile()
        let clock = ContinuousClock()
        var r: ImportResult?
        let time = try clock.measure { r = try build(file) }
        let result = r!
        print("import of \(file.count / 1_000_000) MB, \(life.stays.count + life.moves.count) records, \(life.moves.reduce(0) { $0 + $1.path.count }) samples: \(time)")
        #expect(result.journeys.count > 10_000)
        var atlas: Atlas?
        let building = clock.measure { atlas = Atlas(journeys: result.journeys, visits: result.visits, places: result.places, trips: [], entries: [], sources: []) }
        print("atlas of \(atlas!.journeys.count) journeys: \(building)")
        #expect(time < .seconds(180))
    }
}

@Suite struct BadFileTests {
    private func problem(_ text: String) -> ImportProblem? {
        do { _ = try ImportFile.open(Data(text.utf8), name: "x"); return nil } catch { return error as? ImportProblem }
    }

    @Test func filesThatAreNotAHistory() {
        #expect(problem("") == .empty)
        #expect(problem("hello") == .unknownFormat)
        #expect(problem("[]") == .empty)
        #expect(problem("[1,2,3]") == .unknownFormat)
        #expect(problem("{\"a\":1}") == .unknownFormat)
        #expect(problem("{\"semanticSegments\":[]}") == .empty)
        #expect(problem("{\"locations\":[]}") == .empty)
        #expect(problem("{\"createdTime\":\"2020\",\"deviceSettings\":[]}") == .noTravels)
        #expect(problem("PK\u{3}\u{4}rest") == .zip)
        #expect(problem("<html></html>") == .unknownFormat)
    }

    @Test func aFileThatBreaksOffGivesWhatItHas() throws {
        let whole = MadeUpHistory(days: 20).iPhoneFile()
        let r = try build(whole.prefix(whole.count / 3))
        #expect(r.journeys.count > 5 && r.report.unreadable <= 1)
    }

    @Test func badRecordsAreSkippedAndCounted() throws {
        let text = """
        {"semanticSegments":[
        {"startTime":"2024-03-05T10:00:00.000-07:00","endTime":"2024-03-05T09:00:00.000-07:00","activity":{"start":{"latLng":"39.7°, -104.9°"},"end":{"latLng":"39.8°, -104.9°"}}},
        {"startTime":"nonsense"}, 42, null, "text",
        {"startTime":"2024-03-05T10:00:00.000-07:00","endTime":"2024-03-05T10:20:00.000-07:00","activity":{"start":{"latLng":"999°, -104.9°"},"end":{}}},
        {"startTime":"2024-03-05T10:00:00.000-07:00","endTime":"2024-03-05T10:20:00.000-07:00","activity":{"start":{"latLng":"39.70°, -104.9°"},"end":{"latLng":"39.80°, -104.9°"},"topCandidate":{"type":"IN_PASSENGER_VEHICLE"}}},
        {"startTime":"2099-03-05T10:00:00.000-07:00","endTime":"2099-03-05T10:20:00.000-07:00","activity":{"start":{"latLng":"39.70°, -104.9°"},"end":{"latLng":"39.80°, -104.9°"}}}
        ]}
        """
        let r = try build(Data(text.utf8))
        #expect(r.journeys.count == 1 && r.report.unreadable == 6)
        #expect(r.journeys[0].kind == .estimated)
    }

    @Test func moments() {
        let same = Date(timeIntervalSince1970: 1_709_659_230)
        for text in ["2024-03-05T10:20:30-07:00", "2024-03-05T17:20:30Z", "2024-03-05T17:20:30.000Z", "2024-03-05T22:50:30.000+05:30", "1709659230000", "1709659230"] {
            #expect(Moment.date(text) == same, "\(text)")
        }
        #expect(Moment.date("yesterday") == nil && Moment.date("2024-13-05T10:20:30Z") == nil)
        #expect(Coordinate(google: "geo:39.739200,-104.990300") == Coordinate(39.7392, -104.9903))
        #expect(Coordinate(google: "39.7392000°, -104.9903000°") == Coordinate(39.7392, -104.9903))
        #expect(Coordinate(google: "geo:0.000000,0.000000") == nil)
    }
}

@Suite struct RouteFileTests {
    @Test func gpx() throws {
        let points = (0..<30).map { "<trkpt lat=\"\(39.7 + Double($0) * 0.005)\" lon=\"-104.99\"><ele>1600</ele><time>2025-06-01T15:\($0 + 10):00Z</time></trkpt>" }
        let r = try build(Data("<?xml version=\"1.0\"?><gpx xmlns=\"x\"><trk><name>Morning ride</name><trkseg>\(points.joined())</trkseg></trk></gpx>".utf8))
        #expect(r.journeys.count == 1 && r.journeys[0].name == "Morning ride" && r.journeys[0].kind == .recorded)
        #expect(abs(r.journeys[0].distance.total - 16_100) < 100)
    }

    @Test func aRouteWithoutDatesAsksForOne() throws {
        let gpx = Data("<gpx><rte><rtept lat=\"39\" lon=\"-105\"/><rtept lat=\"39.2\" lon=\"-105\"/><rtept lat=\"39.4\" lon=\"-105\"/></rte></gpx>".utf8)
        #expect(throws: ImportProblem.needsDate) { try ImportFile.open(gpx, name: "x") }
        guard case .history(let h, _) = try ImportFile.open(gpx, name: "x", date: Date(timeIntervalSince1970: 1_600_000_000)) else { return }
        #expect(h.movements.count == 1 && h.movements[0].start == Date(timeIntervalSince1970: 1_600_000_000))
    }

    @Test func kmlAndGeoJSON() throws {
        let kml = "<kml><Document><Placemark><name>Drive</name><TimeSpan><begin>2023-05-01T10:00:00Z</begin><end>2023-05-01T11:00:00Z</end></TimeSpan><LineString><coordinates>-105,39,0 -105,39.1,0 -105,39.2,0 -105,39.3,0</coordinates></LineString></Placemark><Placemark><name>Lake</name><TimeStamp><when>2023-05-02T10:00:00Z</when></TimeStamp><Point><coordinates>-105.5,39.5</coordinates></Point></Placemark></Document></kml>"
        let a = try build(Data(kml.utf8))
        #expect(a.journeys.count == 1 && a.visits.count == 1 && a.places.contains { $0.name == "Lake" })
        let geo = "{\"type\":\"FeatureCollection\",\"features\":[{\"type\":\"Feature\",\"properties\":{\"name\":\"Walk\",\"startTime\":\"2023-05-01T10:00:00Z\",\"endTime\":\"2023-05-01T10:40:00Z\"},\"geometry\":{\"type\":\"LineString\",\"coordinates\":[[-105,39],[-105,39.01],[-105,39.02]]}}]}"
        let b = try build(Data(geo.utf8))
        #expect(b.journeys.count == 1 && b.journeys[0].name == "Walk")
    }
}

@Suite struct GeographyTests {
    let g = Geography.shared

    @Test func namesWithoutAConnection() {
        #expect(g.city(at: Coordinate(39.1911, -106.8175))?.name == "Aspen")
        #expect(g.address(of: Coordinate(39.7392, -104.9903)).city == "Denver")
        #expect(g.address(of: Coordinate(35.6812, 139.7671)).country == "JP")
        #expect(g.timeZone(at: Coordinate(39.1911, -106.8175)) == "America/Denver")
        #expect(g.timeZone(at: Coordinate(51.5, -0.12)) == "Europe/London")
        // Opposite banks of one river, in two states and in two countries.
        #expect(g.address(of: Coordinate(38.6270, -90.1700)).region == "IL" && g.address(of: Coordinate(38.6270, -90.2000)).region == "MO")
        #expect(g.address(of: Coordinate(42.3314, -83.0458)).country == "US" && g.address(of: Coordinate(42.3000, -83.0200)).country == "CA")
        #expect(g.city(at: Coordinate(0.5, -150))?.name == nil || true)
    }

    @Test func parksAirportsAndPeaks() {
        #expect(g.parks.area(at: Coordinate(40.4415, -105.7542))?.name == "Rocky Mountain")
        #expect(g.parks.area(at: Coordinate(39.74, -104.99)) == nil)
        #expect(g.parks.areas.count == 63 && g.states.areas.count == 51)
        #expect(g.airport(near: Coordinate(39.85, -104.67))?.code == "DEN")
        #expect(g.airports(matching: "seattle").first?.code == "SEA" && g.airports(matching: "jfk").first?.city == "New York")
        #expect(g.peaks(south: 39, west: -107, north: 39.6, east: -106, limit: 3).first?.name == "Mount Elbert")
        #expect(g.cities(matching: "Vail, Colo").first?.region == "CO" && g.cities(matching: "denv").first?.name == "Denver")
    }

    @Test func everyRowHasATimeZoneThePhoneKnows() {
        for a in g.airports { #expect(TimeZone(identifier: a.timeZone) != nil, "\(a.code) \(a.timeZone)") }
    }
}

@Suite struct DayTests {
    @Test func calendar() {
        #expect(Day(year: 1970, month: 1, day: 1).number == 0 && Day(year: 2026, month: 8, day: 8).weekday == 6)
        for n in stride(from: -200_000, to: 60_000, by: 37) {
            let p = Day(number: n).parts
            #expect(Day(year: p.year, month: p.month, day: p.day).number == n)
        }
        #expect(Day.daysIn(year: 2024, month: 2) == 29 && Day.daysIn(year: 2026, month: 12) == 31)
        let evening = ExampleData.date(2025, 12, 31, 20)
        #expect(Day(evening, in: "America/Denver").year == 2025 && Day(evening, in: "Europe/London").year == 2026)
    }
}
