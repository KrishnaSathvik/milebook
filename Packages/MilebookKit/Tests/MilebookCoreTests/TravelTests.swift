import Foundation
import Testing
@testable import MilebookCore

private let mile = DistanceUnit.miles.meters

@Suite struct AtlasTests {
    static let data = try! ExampleData()
    static let atlas = Atlas(journeys: data.journeys, visits: data.visits, places: data.places, trips: data.trips, entries: data.entries, sources: [data.source])
    let atlas = Self.atlas, text = DistanceText(unit: .miles, locale: Locale(identifier: "en_US"))

    @Test func daysAddUpToTheYear() {
        let sum = atlas.byDay.filter { Day(number: $0.key).year == 2026 }.values.reduce(0) { $0 + $1.total }
        #expect(text.whole(sum) == 15_416)
        #expect(atlas.byDay.keys.count { Day(number: $0).year == 2026 } == 291)
        #expect(text.whole(atlas.byDay[Day(year: 2026, month: 8, day: 8).number]!.total) == 96)
        // The train runs over two days, and its miles belong to the day it left, as in the totals and in the timeline.
        #expect(atlas.byDay[Day(year: 2026, month: 6, day: 12).number]!.total > 1300 * mile && atlas.byDay[Day(year: 2026, month: 6, day: 13).number]!.total < mile)
        // Every year and every month is the sum of its days.
        for (year, sum) in atlas.totals.byYear { #expect(abs(atlas.byDay.filter { Day(number: $0.key).year == year }.values.reduce(0) { $0 + $1.total } - sum.total) < 1) }
        for (month, sum) in atlas.totals.byMonth { #expect(abs(atlas.byDay.filter { let p = Day(number: $0.key).parts; return p.year * 100 + p.month == month }.values.reduce(0) { $0 + $1.total } - sum.total) < 1) }
        // And so is what the timeline adds up for a day.
        #expect(atlas.days.allSatisfy { d in abs(atlas.journeys(on: d).reduce(0) { $0 + $1.counted.total } - (atlas.byDay[d.number]?.total ?? 0)) < 1 })
    }

    @Test func review() {
        #expect(Atlas.ReviewList.allCases.map { atlas.review($0).count } == [12, 3, 8, 1])
        #expect(atlas.review(.uncertain).map(\.checkReason) == [.missingRoute, .duplicate, .distance])
        #expect(atlas.totals.waitingForCheck == 3)
    }

    @Test func tripsAndDays() {
        #expect(atlas.trips.map(\.name) == ["Colorado loop", "Seattle to Los Angeles", "Highway 1"])
        let loop = atlas.detail(ExampleData.coloradoTripID)!
        #expect(loop.dayNumber(Day(year: 2026, month: 8, day: 8))! == (5, 6))
        #expect(atlas.title(loop.legs[4].journey) == "Aspen to Vail")
        #expect(atlas.neighbor(of: Day(year: 2026, month: 8, day: 8), forward: true) == Day(year: 2026, month: 8, day: 9))
        #expect(atlas.neighbor(of: atlas.days.last!, forward: true) == nil && atlas.neighbor(of: atlas.days.first!, forward: false) == nil)
    }

    @Test func search() {
        #expect(atlas.search("colorado").trips.first?.name == "Colorado loop")
        #expect(atlas.search("aspen").places.first?.place.name == "Aspen")
        #expect(atlas.search("  ").trips.isEmpty && atlas.search("xyzzy").places.isEmpty)
    }

    @Test func recapAndMilestones() {
        let r = atlas.recap(2026)!
        #expect(text.whole(r.distance.total) == 15_416 && r.busiestMonth == 10 && r.newStates == ["OR"] && r.newParks == ["Rocky Mountain"])
        #expect(r.bestTrip?.name == "Colorado loop" && r.travelDays == 291)
        #expect(atlas.recap(1999) == nil)
        let m = atlas.milestones(text)
        #expect(m.contains { $0.title == "100,000 miles" && $0.reached != nil } && m.contains { $0.title == "As far as the Moon" && $0.reached == nil })
        #expect(m.contains { $0.title == "Once around the Earth" && $0.reached != nil })
        #expect(Set(m.map(\.id)).count == m.count)
    }

    @Test func memories() {
        let m = atlas.memories(on: Day(year: 2026, month: 6, day: 2))
        #expect(m.first?.entry?.title == "Dream Lake")
        #expect(atlas.memories(on: Day(year: 2027, month: 8, day: 8)).first?.trip?.name == "Colorado loop")
    }

    @Test func anEmptyAtlasAnswersEverything() {
        let e = Atlas.empty
        #expect(e.isEmpty && e.milestones(text).isEmpty && e.recap(2026) == nil && e.review(.all).isEmpty && e.recentTrip == nil && e.search("a").trips.isEmpty)
    }

    @Test func backupComesBackTheSame() throws {
        let backup = Backup(atlas: atlas, routes: Self.data.routes, photos: ["a.jpg": Data([1, 2, 3])], at: .now)
        guard case .backup(let again) = try ImportFile.open(backup.json(), name: "x") else { Issue.record("not a backup"); return }
        #expect(again.visits == atlas.visits && again.trips == atlas.trips && again.entries == atlas.entries)
        // Times are written to the millisecond.
        #expect(again.journeys.map(\.id) == atlas.journeys.map(\.id) && zip(again.journeys, atlas.journeys).allSatisfy { a, b in
            abs(a.startedAt.timeIntervalSince(b.startedAt)) < 0.002 && a.distance == b.distance && a.stops.count == b.stops.count && a.checkReason == b.checkReason
        })
        #expect(again.photos["a.jpg"] == Data([1, 2, 3]) && again.routePieces.count == Self.data.routes.count)
        #expect(Export.csv(atlas, text).split(separator: "\n").count == atlas.journeys.count + 1)
        #expect(Export.gpx(atlas, Self.data.routes).contains("(estimated)"))
        let geo = try ImportFile.open(Export.geoJSON(atlas, Self.data.routes), name: "x")
        guard case .history(let h, _) = geo else { return }
        #expect(h.movements.count == Self.data.routes.values.reduce(0) { $0 + $1.count })
    }
}

@Suite struct RouteTests {
    let data = AtlasTests.data
    var leg: Journey { data.journeys.first { $0.tripID == ExampleData.coloradoTripID && $0.stops.count == 1 }! }

    @Test func splittingKeepsEveryMile() {
        let j = leg, route = data.routes[j.id]!, place = Place(name: "Cut", kind: .stop, coordinate: Coordinate(39.74, -105.5))
        for share in [0.1, 0.37, 0.667, 0.95] {
            let s = j.split(at: share, place: place, route: route)
            #expect(abs(s.first.distance.total + s.second.distance.total - j.distance.total) < 1e-6)
            #expect(abs(s.first.distance.total / j.distance.total - share) < 0.002)
            let meters = (s.firstRoute + s.secondRoute).reduce(0) { $0 + $1.meters }
            #expect(abs(meters - j.distance.total) < 60)
            #expect(s.first.endedAt <= s.second.startedAt && s.first.startedAt == j.startedAt && s.second.endedAt == j.endedAt)
            #expect(abs(s.first.travelTime + s.second.travelTime - j.travelTime) < 1)
            #expect(s.first.stops.count + s.second.stops.count <= 1)
        }
        // A cut right at the lunch stop: the wait counts for neither half.
        let stop = j.stops[0], here = stop.along / j.distance.total
        #expect(abs(j.travelTime(from: 0, to: here) - stop.arrivedAt.timeIntervalSince(j.startedAt)) < 1)
        #expect(abs(j.travelTime(from: here, to: 1) - j.endedAt.timeIntervalSince(stop.leftAt)) < 1)
        let s = j.split(at: 0.5, place: place, route: route), whole = s.first.joined(with: s.second, at: nil)
        #expect(abs(whole.distance.total - j.distance.total) < 1e-6 && whole.endedAt == j.endedAt && whole.toPlaceID == j.toPlaceID)
    }

    @Test func timeWaitsAtStops() {
        let j = data.journeys.first { $0.tripID == ExampleData.coloradoTripID && $0.stops.count == 2 && $0.stops[0].name == "Independence Pass" }!
        #expect(j.time(at: 0) == j.startedAt && abs(j.time(at: 1).timeIntervalSince(j.endedAt)) < 1)
        let pass = j.stops[0].along / j.distance.total
        #expect(abs(j.time(at: pass).timeIntervalSince(j.stops[0].arrivedAt)) < 1)
        #expect(j.time(at: pass + 0.0001) >= j.stops[0].leftAt)
    }

    @Test func elevation() {
        let hill = (0..<400).map { 1000 + 500 * sin(Double($0) / 399 * .pi) }
        let p = ElevationProfile(samples: hill)!
        #expect(abs(p.ascent - 500) < 15 && abs(p.descent - 500) < 15 && abs(p.highestAt - 0.5) < 0.02 && p.heights.count == ElevationProfile.chartPoints)
        #expect(ElevationProfile(samples: [Double](repeating: 5, count: 50))!.ascent == 0 && ElevationProfile(samples: []) == nil)
        #expect(ElevationProfile.places(on: data.routes[leg.id]!).count > 300 && ElevationProfile.places(on: []).isEmpty)
    }

    @Test func privatePlacesStayOut() {
        let home = Coordinate(39.0, -105.0)
        let line = [RoutePiece(isEstimated: false, points: [home, Coordinate(39.1, -105.0), Coordinate(39.2, -105)])]
        let hidden = Sharing.hide(line, near: [home])
        #expect(!hidden.isEmpty && hidden.flatMap(\.points).allSatisfy { Geo.distance($0, home) >= 1590 })
        #expect(Sharing.hide(line, near: []) == line)
        // Straight through, with no point inside the circle.
        let through = [RoutePiece(isEstimated: false, points: [Coordinate(38.8, -105), Coordinate(39.2, -105)])]
        #expect(Sharing.hide(through, near: [home]).count == 2)
    }

    @Test func terrain() {
        let side = 120
        var m = [Float]()
        for r in 0..<side { for c in 0..<side { m.append(2000 + 900 * sinf(Float(r) / 9) * cosf(Float(c) / 11)) } }
        let grid = TerrainView.Grid(side: side, meters: m, south: 38.5, west: -107.5, north: 40.5, east: -104.9)
        let route = [Coordinate(39.0, -106.8), Coordinate(39.5, -106.2), Coordinate(39.8, -105.4)]
        let v = TerrainView(grid: grid, route: route, width: 200, height: 220)
        #expect(v.lines.count == 200 * 220 && v.lines.contains { $0 > 150 })
        let end = v.point(route[2])!
        #expect(end.x > 0 && end.x < 200 && end.y > 0 && end.y < 220)
        #expect(TerrainView.area(of: []) == nil)
    }
}

@Suite struct RecorderTests {
    private let start = Date(timeIntervalSince1970: 1_780_000_000)

    /// A real street route from the example, driven at a steady speed with a sample every few seconds.
    private func drive(_ r: inout Recorder, from: Date, speed: Double, every: Double = 5, noise: Double = 0) -> (events: [Recorder.Event], end: Date, meters: Double) {
        let line = AtlasTests.data.journeys.first { $0.checkReason == .distance && $0.needsCheck }.flatMap { AtlasTests.data.routes[$0.id] }!
        let walk = RouteWalk(line)
        var events: [Recorder.Event] = [], t = 0.0
        while t * speed < walk.total {
            var c = walk.point(at: t * speed / walk.total)!
            c.latitude += noise * sin(t * 12.9) / 111_320
            events.append(r.add(Sample(from.addingTimeInterval(t), c, accuracy: 8 + noise)))
            t += every
        }
        return (events, from.addingTimeInterval(t), walk.total)
    }

    @Test func aDriveIsRecordedFromDoorToDoor() throws {
        var r = Recorder()
        let line = AtlasTests.data.routes[AtlasTests.data.journeys.first { $0.checkReason == .distance && $0.needsCheck }!.id]![0].points
        _ = r.add(Sample(start, line[0], accuracy: 10))
        #expect(!r.isMoving)
        let d = drive(&r, from: start.addingTimeInterval(600), speed: 12, every: 2)
        #expect(d.events.contains(.started) && r.isMoving)
        #expect(abs(r.meters / d.meters - 1) < 0.02, "\(r.meters) of \(d.meters)")
        #expect(r.mode.mode == .car)
        // Parked: the phone sends a fix now and then, all in the same spot.
        var last = Recorder.Event.nothing
        for i in 1...20 where last != .arrived { last = r.add(Sample(d.end.addingTimeInterval(Double(i) * 60), line.last!, accuracy: 10)) }
        #expect(last == .arrived && !r.isMoving)
        let done = r.takeFinished()
        let history = try #require(done)
        var builder = HistoryBuilder(source: Source(kind: .recordedHere, name: "iPhone", importedAt: start))
        let result = builder.build(history, now: start.addingTimeInterval(1e6))
        #expect(result.journeys.count == 1 && result.journeys[0].kind == .recorded && result.journeys[0].mode == .car)
        #expect(abs(result.journeys[0].distance.total / d.meters - 1) < 0.02)
        #expect(abs(result.journeys[0].endedAt.timeIntervalSince(d.end)) < 90)
        #expect(r.takeFinished() == nil)
    }

    @Test func standingStillIsNotAJourney() {
        var r = Recorder()
        let c = Coordinate(39.7, -104.9)
        for i in 0..<500 {
            let e = r.add(Sample(start.addingTimeInterval(Double(i) * 30), Coordinate(c.latitude + 0.0006 * sin(Double(i)), c.longitude + 0.0006 * cos(Double(i * 7))), accuracy: 35))
            #expect(e == .nothing)
        }
        #expect(!r.isMoving && r.takeFinished() == nil)
    }

    @Test func badFixesAreIgnored() {
        var r = Recorder()
        let line = AtlasTests.data.routes[AtlasTests.data.journeys.first { $0.checkReason == .distance && $0.needsCheck }!.id]![0].points
        _ = r.add(Sample(start, line[0], accuracy: 10))
        let d = drive(&r, from: start.addingTimeInterval(300), speed: 11, noise: 6)
        let before = r.meters
        #expect(r.add(Sample(d.end, Coordinate(39.0997, -94.5786), accuracy: 10)) == .nothing) // Kansas City
        #expect(r.add(Sample(d.end, line[0], accuracy: 900)) == .nothing)
        #expect(r.meters == before && abs(before / d.meters - 1) < 0.08)
    }

    @Test func pauseAndEndByHand() {
        var r = Recorder()
        let c = Coordinate(39.7, -104.9)
        r.start(at: Sample(start, c, accuracy: 5))
        #expect(r.isMoving && r.isManual)
        _ = r.add(Sample(start.addingTimeInterval(60), Coordinate(39.705, -104.9), accuracy: 5))
        r.pause(at: start.addingTimeInterval(100))
        #expect(r.add(Sample(start.addingTimeInterval(200), Coordinate(39.72, -104.9), accuracy: 5)) == .nothing)
        #expect(r.seconds(now: start.addingTimeInterval(400)) == 100)
        r.resume(at: start.addingTimeInterval(400))
        #expect(r.seconds(now: start.addingTimeInterval(460)) == 160)
        r.tell(mode: .bike)
        r.end(at: start.addingTimeInterval(500))
        #expect(r.takeFinished()?.movements.first?.mode == .bike && !r.isMoving)
    }

    @Test func aSilentPhoneStillArrives() throws {
        var r = Recorder()
        let line = AtlasTests.data.routes[AtlasTests.data.journeys.first { $0.checkReason == .distance && $0.needsCheck }!.id]![0].points
        _ = r.add(Sample(start, line[0], accuracy: 10))
        let d = drive(&r, from: start.addingTimeInterval(60), speed: 12)
        #expect(r.check(now: d.end.addingTimeInterval(120)) == .nothing)
        // It survives being written down and read again, as when iOS closes the app.
        r = try JSONDecoder().decode(Recorder.self, from: JSONEncoder().encode(r))
        #expect(r.check(now: d.end.addingTimeInterval(1200)) == .arrived)
    }
}

@Suite struct RoadTests {
    @Test func signsOnTheWay() throws {
        let example = try ExampleData()
        let legs = example.journeys.filter { $0.tripID == ExampleData.coloradoTripID }.map { example.routes[$0.id]!.flatMap(\.points) }
        #expect(Roads.shared.along(legs[5], limit: 1).map(\.number) == ["70"]) // Vail to Denver
        #expect(Roads.shared.along(legs[4], limit: 1).map(\.number) == ["24"]) // Aspen to Vail
        let near = Roads.shared.nearby(legs[4], south: 38.9, west: -107.2, north: 39.9, east: -106.0, except: [])
        #expect(near?.number == "70")
    }

    @Test func shortDistances() {
        let text = DistanceText(unit: .miles, locale: Locale(identifier: "en_US"))
        #expect(text.short(3.8 * 1609.344) == "3.8 mi" && text.short(38 * 1609.344) == "38 mi" && text.tenths(19.7 * 1609.344) == "19.7 mi")
        #expect(text.height(3686.5) == "12,095 ft")
    }
}

@Suite struct USMapTests {
    @Test(arguments: [("CO", 39.74, -104.99), ("AK", 61.2, -149.9), ("HI", 19.7, -155.1), ("FL", 28.5, -81.4)])
    func placesLandInTheirState(code: String, latitude: Double, longitude: Double) throws {
        #expect(USMap.shared.states.count == 50)
        let p = USMap.point(Coordinate(latitude, longitude), state: code)
        let inside = try #require(USMap.shared.states[code]).contains { ring in
            var result = false, j = ring.count - 1
            for i in ring.indices {
                if (ring[i].y > p.y) != (ring[j].y > p.y), p.x < (ring[j].x - ring[i].x) * (p.y - ring[i].y) / (ring[j].y - ring[i].y) + ring[i].x { result.toggle() }
                j = i
            }
            return result
        }
        #expect(inside)
    }
}

@Suite struct PhotoFinderTests {
    private func colorado() throws -> (TripDetail, (Int, Int) -> Date) {
        let e = try ExampleData(), id = ExampleData.coloradoTripID, places = Dictionary(uniqueKeysWithValues: e.places.map { ($0.id, $0) })
        let legs = e.journeys.filter { $0.tripID == id }.map { TripDetail.Leg(journey: $0, from: $0.fromPlaceID.flatMap { places[$0] }, to: $0.toPlaceID.flatMap { places[$0] }, route: e.routes[$0.id] ?? []) }
        return (TripDetail(trip: e.trips.first { $0.id == id }!, legs: legs), { ExampleData.date(2026, 8, $0, $1) })
    }

    private let bells = Coordinate(39.0986, -106.9402)

    @Test func theBestPhotoOfATrip() throws {
        let (trip, at) = try colorado()
        let wide = FoundPhoto(id: "wide", date: at(7, 18), coordinate: bells, width: 4032, height: 3024)
        let tall = FoundPhoto(id: "tall", date: at(7, 16), coordinate: bells, width: 3024, height: 4032)
        #expect(PhotoFinder.best([tall, wide], for: trip).map(\.id) == ["wide", "tall"])
        // A favorite wins, also when it is upright.
        var loved = tall
        loved.isFavorite = true
        #expect(PhotoFinder.best([wide, loved], for: trip).first?.id == "tall")
        // Not eight times the same view.
        let burst = (0..<20).map { FoundPhoto(id: "b\($0)", date: at(7, 18).addingTimeInterval(Double($0)), coordinate: bells, width: 4032, height: 3024) }
        #expect(PhotoFinder.best(burst + [tall], for: trip).count == 3)
    }

    @Test func noPhotoIsBetterThanAWrongOne() throws {
        let (trip, at) = try colorado()
        func photo(_ date: Date, _ c: Coordinate?, _ w: Int = 4032, _ h: Int = 3024) -> [FoundPhoto] {
            PhotoFinder.best([FoundPhoto(id: "x", date: date, coordinate: c, width: w, height: h)], for: trip, home: [Coordinate(39.7392, -104.9903)])
        }
        #expect(photo(at(7, 18), bells).count == 1)
        #expect(photo(at(7, 18), nil).isEmpty, "sent by somebody")
        #expect(photo(at(20, 18), bells).isEmpty, "another day")
        #expect(photo(at(7, 18), Coordinate(40.71, -74.0)).isEmpty, "somewhere else")
        #expect(photo(at(9, 12), Coordinate(39.7400, -104.9910)).isEmpty, "at home")
        #expect(photo(at(7, 18), bells, 640, 480).isEmpty, "tiny")
        #expect(photo(at(7, 18), bells, 12000, 3000).isEmpty, "a panorama")
        // Between two towns, far from both, but on the road.
        #expect(photo(at(5, 10), Coordinate(40.4415, -105.7542)).count == 1)
    }
}
