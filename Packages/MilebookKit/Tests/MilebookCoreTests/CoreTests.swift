import Foundation
import Testing
@testable import MilebookCore

private let mile = DistanceUnit.miles.meters
private let us = Locale(identifier: "en_US")

@Suite struct GeoTests {
    // Expected values come from PROJ (pyproj.Geod, WGS 84).
    @Test(arguments: [
        (Coordinate(39.8561, -104.6737), Coordinate(40.6413, -73.7781), 1625.9),
        (Coordinate(37.6189, -122.375), Coordinate(35.7647, 140.3864), 5124.0),
        (Coordinate(47.4502, -122.3088), Coordinate(61.1743, -149.9961), 1448.4),
        (Coordinate(40.6413, -73.7781), Coordinate(51.47, -0.4543), 3451.7),
    ])
    func flightsMatchPROJ(_ a: Coordinate, _ b: Coordinate, _ miles: Double) {
        #expect(abs(Geo.distance(a, b) / mile - miles) < 0.06)
    }

    @Test func dateLineIsShort() {
        let d = Geo.distance(Coordinate(0, 179.9), Coordinate(0, -179.9))
        #expect(abs(d - 22_263.9) < 1)
    }

    @Test func samePointAndOppositePoints() {
        #expect(Geo.distance(Coordinate(1, 2), Coordinate(1, 2)) == 0)
        let far = Geo.distance(Coordinate(0, 0), Coordinate(0.1, 179.9))
        #expect(far > 19_900_000 && far < 20_040_000)
    }

    @Test func emptyAndSinglePointLinesHaveNoLength() {
        #expect(Geo.length(of: []) == 0)
        #expect(Geo.length(of: [Coordinate(1, 1)]) == 0)
    }

    @Test func shortestPathKeepsItsEndsAndLength() {
        let a = Coordinate(37.6189, -122.375), b = Coordinate(35.7647, 140.3864)
        let path = Geo.shortestPath(a, b)
        #expect(Geo.distance(path.first!, a) < 1 && Geo.distance(path.last!, b) < 1)
        #expect(abs(Geo.length(of: path) / Geo.distance(a, b) - 1) < 0.002)
        #expect(path.map(\.latitude).max()! > 45) // it bends north, as real flights do
    }

    @Test func polylineRoundTrip() {
        let points = [Coordinate(38.5, -120.2), Coordinate(40.7, -120.95), Coordinate(43.252, -126.453)]
        #expect(Polyline.encode(points) == "_p~iF~ps|U_ulLnnqC_mqNvxq`@")
        #expect(Polyline.decode("_p~iF~ps|U_ulLnnqC_mqNvxq`@") == points)
    }

    @Test(arguments: [
        (Coordinate(39.74, -104.99), 185.721, 53.564),
        (Coordinate(41.8, 12.2389), 308.127, 50.854),
        (Coordinate(13.69, 100.75), 10.646, 88.105),
    ])
    func worldProjectionMatchesPROJ(_ c: Coordinate, _ x: Double, _ y: Double) {
        let p = WorldProjection.point(c)
        #expect(abs(p.x - x) < 0.05 && abs(p.y - y) < 0.05)
    }
}

@Suite struct KindTests {
    private func journey(_ recorded: Double, _ estimated: Double = 0, check: Bool = false, out: Bool = false,
                         at date: Date = ExampleData.date(2026, 3, 1), zone: String = "America/Denver") -> Journey {
        Journey(sourceID: UUID(), mode: .car, startedAt: date, endedAt: date, timeZone: zone,
                distance: DistanceSum(recorded: recorded * mile, estimated: estimated * mile), needsCheck: check, leftOut: out)
    }

    @Test func fourKinds() {
        #expect(journey(10).kind == .recorded)
        #expect(journey(0, 10).kind == .estimated)
        #expect(journey(8, 2).kind == .estimated) // a gap makes the whole distance less sure
        #expect(journey(0).kind == .placeOnly)
        #expect(journey(10, check: true).kind == .needsCheck)
    }

    @Test func onlySettledJourneysCount() {
        let totals = Totals([journey(10), journey(0, 5), journey(0), journey(1116, check: true), journey(7, out: true)])
        #expect(abs(totals.lifetime.recorded / mile - 10) < 1e-9)
        #expect(abs(totals.lifetime.estimated / mile - 5) < 1e-9)
        #expect(totals.waitingForCheck == 1)
    }

    @Test func aDayIsReadInItsOwnTimeZone() {
        // New Year's Eve in Denver is already the next year in London.
        let evening = ExampleData.date(2025, 12, 31, 20)
        #expect(Totals([journey(10, at: evening)]).byYear.keys.sorted() == [2025])
        #expect(Totals([journey(10, at: evening, zone: "Europe/London")]).byYear.keys.sorted() == [2026])
    }

    @Test func noJourneysIsZero() {
        #expect(Totals([Journey]()).lifetime == .zero)
        #expect(PlaceCounts(visits: [], places: [:]) == PlaceCounts())
    }
}

@Suite struct TextTests {
    @Test func distances() {
        let text = DistanceText(unit: .miles, locale: us)
        #expect(text.text(148_206 * mile) == "148,206 mi")
        #expect(text.withKind(DistanceSum(recorded: 552 * mile)) == "552 mi recorded")
        #expect(text.withKind(DistanceSum(estimated: 10 * mile)) == "10 mi estimated")
        #expect(text.withKind(DistanceSum(recorded: 8 * mile, estimated: 2 * mile)) == "10 mi, 2 estimated")
        #expect(DistanceText(unit: .kilometers, locale: us).text(5000) == "5 km")
    }

    @Test func partsAlwaysAddUp() {
        let text = DistanceText(unit: .miles, locale: us)
        for i in 0..<500 {
            let p = text.parts(DistanceSum(recorded: Double(i) * 777.7, estimated: Double(i) * 333.3))
            #expect(p.recorded + p.estimated == p.total)
        }
    }

    @Test func unitsFollowThePhone() {
        #expect(DistanceUnit.preferred(for: Locale(identifier: "en_US")) == .miles)
        #expect(DistanceUnit.preferred(for: Locale(identifier: "de_DE")) == .kilometers)
    }

    @Test func dates() {
        let z = "America/Denver"
        let d = { ExampleData.date($0, $1, $2) }
        #expect(DateText.range(d(2026, 8, 4), d(2026, 8, 9), timeZone: z, locale: us) == "Aug 4 to 9, 2026")
        #expect(DateText.range(d(2026, 7, 30), d(2026, 8, 2), timeZone: z, locale: us) == "Jul 30 to Aug 2, 2026")
        #expect(DateText.range(d(2025, 12, 30), d(2026, 1, 2), timeZone: z, locale: us) == "Dec 30, 2025 to Jan 2, 2026")
        #expect(DateText.range(d(2026, 8, 4), d(2026, 8, 4), timeZone: z, locale: us) == "Aug 4, 2026")
        #expect(DateText.time(ExampleData.date(2026, 8, 8, 8, 40), timeZone: z, locale: us) == "8:40\u{00A0}AM")
        #expect(DateText.duration(3 * 3600 + 5 * 60) == "3 h 5 min")
    }
}

/// The made-up data has to add up the way DESIGN.md, section 7, says it does.
@Suite struct ExampleTests {
    let data = try! ExampleData()
    let text = DistanceText(unit: .miles, locale: us)

    @Test func lifetime() {
        let p = text.parts(Totals(data.journeys).lifetime)
        #expect(p.total == 148_206 && p.recorded == 121_940 && p.estimated == 26_266)
    }

    @Test func years() {
        let totals = Totals(data.journeys)
        for (year, miles) in ExampleData.milesByYear {
            #expect(text.whole(totals.byYear[year]?.total ?? 0) == Int(miles), "\(year)")
        }
        #expect(totals.byYear.count == 13)
        let p = text.parts(totals.byYear[2026]!)
        #expect(p.recorded == 14_862 && p.estimated == 554)
    }

    @Test func monthsAndModesOf2026() {
        let totals = Totals(data.journeys)
        for (index, miles) in ExampleData.milesByMonthOf2026.enumerated() {
            #expect(text.whole(totals.byMonth[202601 + index]?.total ?? 0) == Int(miles), "month \(index + 1)")
        }
        let modes = totals.byModeInYear[2026]!.mapValues { text.whole($0.total) }
        #expect(modes == [.plane: 8240, .car: 5214, .train: 1377, .walk: 468, .bike: 117])
    }

    @Test func places() {
        let counts = PlaceCounts(visits: data.visits, places: Dictionary(uniqueKeysWithValues: data.places.map { ($0.id, $0) }))
        #expect(counts.parks.count == 9 && counts.parks[0].code == "Rocky Mountain")
        #expect(counts.states.prefix(3).map(\.code) == ["OR", "MS", "HI"] && counts.states.prefix(3).map(\.arrivedBy) == [.train, .car, .plane])
        #expect(counts.countries.count == 8 && counts.states.count == 25 && counts.cities.count == 143)
        #expect(!counts.states.contains { $0.code == "ID" } && counts.passedStates == ["AR", "DE", "ID", "MT"]) // only passed through
    }

    @Test func coloradoLoop() {
        let legs = data.journeys.filter { $0.tripID == ExampleData.coloradoTripID }
        #expect(legs.map { text.whole($0.distance.total) } == [64, 140, 114, 42, 96, 96])
        #expect(text.whole(legs.reduce(0) { $0 + $1.distance.total }) == 552)
        for leg in legs {
            let length = data.routes[leg.id]!.reduce(0) { $0 + $1.meters }
            #expect(abs(length - leg.distance.total) < 1)
        }
    }

    @Test func idsAreUniqueAndStable() throws {
        let ids = data.journeys.map(\.id) + data.places.map(\.id) + data.visits.map(\.id) + data.trips.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(try ExampleData().journeys == data.journeys)
    }
}
