import Foundation
import GRDB
import MadeUpHistory
import MilebookCore
import Testing
@testable import MilebookStore

@Suite struct StoreTests {
    let text = DistanceText(unit: .miles, locale: Locale(identifier: "en_US"))

    @Test func aNewHistoryIsEmpty() throws {
        let atlas = try TravelStore.inMemory().atlas()
        #expect(atlas.isEmpty && !atlas.isExample && atlas.recentTrip == nil)
    }

    @Test func theExampleSurvivesTheDatabase() throws {
        let store = try TravelStore.inMemory()
        try store.loadExample()
        try store.loadExample() // twice is the same as once
        let atlas = try store.atlas(), e = try ExampleData()
        let p = text.parts(atlas.totals.lifetime)
        #expect(p.total == 148_206 && p.recorded == 121_940 && p.estimated == 26_266)
        #expect(atlas.counts.countries.count == 8 && atlas.counts.states.count == 25 && atlas.counts.cities.count == 143 && atlas.counts.parks.count == 9)
        #expect(atlas.flights.count == 12 && atlas.flights.filter(\.isEstimated).count == 3)
        #expect(atlas.isExample && atlas.recentTrip?.name == "Colorado loop")
        #expect(Set(atlas.places.values) == Set(e.places) && Set(atlas.visits) == Set(e.visits) && Set(atlas.entries) == Set(e.entries))
        // Every journey comes back as it was, with its stops.
        let before = Dictionary(uniqueKeysWithValues: e.journeys.map { ($0.id, $0) })
        #expect(atlas.journeys.allSatisfy { j in
            guard let b = before[j.id] else { return false }
            return j.stops == b.stops && j.distance == b.distance && j.checkReason == b.checkReason && j.checkDetail == b.checkDetail && j.endTimeZone == b.endTimeZone
        })
        #expect(atlas.review(.all).count == 12 && atlas.review(.uncertain).count == 3 && atlas.review(.leftOut).count == 1)
        #expect(try store.notices().count == 2)
        let routes = try store.routes(of: atlas.journeys(in: ExampleData.coloradoTripID).map(\.id))
        #expect(text.whole(routes.values.flatMap { $0 }.reduce(0) { $0 + $1.meters }) == 552)
        #expect(try store.allRoutes().count == e.routes.count)
    }

    @Test func removingTheExampleLeavesNothingBehind() throws {
        let store = try TravelStore.inMemory()
        try store.loadExample()
        try store.removeExample()
        let atlas = try store.atlas()
        #expect(atlas.isEmpty && atlas.places.isEmpty && atlas.trips.isEmpty && atlas.entries.isEmpty && atlas.sources.isEmpty)
        #expect(try store.notices().isEmpty && store.allRoutes().isEmpty)
    }

    @Test func removingTheExampleKeepsYourOwnJourneys() throws {
        let store = try TravelStore.inMemory()
        let mine = Source(kind: .byHand, name: "By hand", importedAt: .now)
        let drive = Journey(sourceID: mine.id, mode: .car, startedAt: .now, endedAt: .now, timeZone: "America/Chicago", distance: DistanceSum(recorded: 5000))
        try store.loadExample()
        try store.save(source: mine, journeys: [drive])
        try store.removeExample()
        #expect(try store.atlas().totals.lifetime == DistanceSum(recorded: 5000))
    }

    @Test func itIsStillThereNextTime() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try TravelStore.onDisk(folder: folder).loadExample()
        #expect(try TravelStore.onDisk(folder: folder).atlas().isExample)
    }

    @Test func importingTwiceAddsNothing() throws {
        let store = try TravelStore.inMemory(), life = MadeUpHistory(days: 120)
        let originals = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: originals) }
        let file = life.iPhoneFile()
        var steps: [Double] = []
        let first = try store.importFile(file, name: "Timeline.json", originals: originals) { steps.append($0) }
        #expect(first.report.journeys > 100 && first.trips > 0 && first.report.needsCheck > 0 && steps.last == 1 && steps == steps.sorted())
        let atlas = try store.atlas()
        #expect(atlas.journeys.count == first.report.journeys && atlas.trips.count == first.trips && atlas.sources.count == 1)
        // The original is kept, and it is still the same file.
        let kept = try Data(contentsOf: originals.appendingPathComponent(atlas.sources[0].original!))
        #expect(try (kept as NSData).decompressed(using: .lzfse) as Data == file && kept.count < file.count / 2)

        let second = try store.importFile(life.androidFile(), name: "Android.json")
        let after = try store.atlas()
        #expect(second.report.journeys == 0 && abs(after.totals.lifetime.total - atlas.totals.lifetime.total) < 1)
        #expect(after.trips.map(\.id) == atlas.trips.map(\.id))

        try store.delete(sources: [atlas.sources.first { $0.name == "Timeline.json" }!.id])
        #expect(try store.atlas().journeys.isEmpty)
    }

    @Test func tripsKeepTheirPhotoWhenMoreArrives() throws {
        let store = try TravelStore.inMemory(), life = MadeUpHistory(days: 120)
        _ = try store.importFile(life.iPhoneFile(), name: "Timeline.json")
        var trip = try #require(try store.atlas().trips.last)
        trip.coverPhoto = "mine.jpg"
        try store.save(trips: [trip])
        try store.regroup()
        #expect(try store.atlas().trip(trip.id)?.coverPhoto == "mine.jpg")
        // A trip with a name of the person's own is left alone.
        trip.name = "Ours"
        trip.isAutomatic = false
        try store.save(trips: [trip])
        let count = try store.atlas().journeys(in: trip.id).count
        try store.regroup()
        #expect(try store.atlas().trip(trip.id)?.name == "Ours" && store.atlas().journeys(in: trip.id).count == count)
    }

    @Test func foundPhotosNeverReplaceAChoice() throws {
        let store = try TravelStore.inMemory()
        var e = try ExampleData()
        for i in e.trips.indices { (e.trips[i].coverPhoto, e.trips[i].coverChoice) = (nil, .open) }
        // One trip has a photo of the person's own, and one had its photo taken away.
        (e.trips[1].coverPhoto, e.trips[1].coverChoice) = ("mine.jpg", .byHand)
        e.trips[2].coverChoice = .byHand
        try store.save(source: e.source, places: e.places, visits: e.visits, trips: e.trips, journeys: e.journeys, routes: e.routes)
        let found = Dictionary(uniqueKeysWithValues: e.trips.map { ($0.id, "found-\($0.name).jpg") })
        #expect(try store.addFound(covers: found) == [e.trips[0].id])
        let atlas = try store.atlas()
        #expect(atlas.trip(e.trips[0].id)?.coverPhoto == found[e.trips[0].id] && atlas.trip(e.trips[0].id)?.coverChoice == .automatic)
        #expect(atlas.trip(e.trips[1].id)?.coverPhoto == "mine.jpg" && atlas.trip(e.trips[2].id)?.coverPhoto == nil)
        #expect(try store.addFound(covers: found).isEmpty)
        try store.regroup()
        #expect(try store.atlas().trip(e.trips[0].id)?.coverPhoto == found[e.trips[0].id])
        #expect(try store.removeFoundCovers() == [found[e.trips[0].id]!])
        let after = try store.atlas()
        #expect(after.trip(e.trips[0].id)?.coverPhoto == nil && after.trip(e.trips[0].id)?.coverChoice == .open && after.trip(e.trips[1].id)?.coverPhoto == "mine.jpg")
    }

    @Test func tripsFromTheFirstVersionKeepTheirPhotos() throws {
        let queue = try DatabaseQueue(), mine = UUID(), plain = UUID()
        try Schema.migrator.migrate(queue, upTo: "1")
        try queue.write { db in
            for (id, photo) in [(mine, "a.jpg"), (plain, nil)] { try db.execute(sql: "INSERT INTO trip (id, name, coverPhoto, isAutomatic) VALUES (?, 'T', ?, 1)", arguments: [id, photo]) }
        }
        _ = try TravelStore(queue)
        let trips = try queue.read { try Trip.fetchAll($0) }
        #expect(trips.first { $0.id == mine }?.coverChoice == .byHand && trips.first { $0.id == plain }?.coverChoice == .open)
    }

    @Test func aBackupBringsEverythingBack() throws {
        let store = try TravelStore.inMemory()
        try store.loadExample()
        let atlas = try store.atlas()
        let file = try Backup(atlas: atlas, routes: store.allRoutes(), photos: ["a.jpg": Data([1, 2])], at: .now).json()
        let other = try TravelStore.inMemory()
        let outcome = try other.importFile(file, name: "Milebook.json")
        let back = try other.atlas()
        #expect(back.totals == atlas.totals && back.counts == atlas.counts && back.trips.map(\.name) == atlas.trips.map(\.name))
        #expect(outcome.report.journeys == atlas.journeys.count && outcome.trips == 3)
        #expect(try other.allRoutes().count == store.allRoutes().count)
    }

    @Test func deletingEverything() throws {
        let store = try TravelStore.inMemory()
        try store.loadExample()
        try store.save(note: "recorder", Data([1]))
        try store.deleteEverything()
        #expect(try store.atlas().isEmpty && store.notices().isEmpty && store.note("recorder") == nil && store.allRoutes().isEmpty)
    }

    @Test func aRecordedDriveBecomesAJourneyWithNews() throws {
        let store = try TravelStore.inMemory()
        var raw = RawHistory()
        let start = Date(timeIntervalSince1970: 1_780_000_000)
        let path = (0...60).map { Sample(start.addingTimeInterval(Double($0) * 60), Coordinate(39.7392, -104.9903 + Double($0) * 0.012), accuracy: 8) }
        raw.movements = [RawMovement(start: path[0].time, end: path[60].time, from: path[0].coordinate, to: path[60].coordinate, mode: .car, path: path)]
        raw.visits = [RawVisit(start: start.addingTimeInterval(-9000), end: start, coordinate: path[0].coordinate)]
        let here = Source(kind: .recordedHere, name: "Recorded here", importedAt: start)
        let outcome = try store.add(raw, from: here, now: start.addingTimeInterval(7200))
        #expect(outcome.report.journeys == 1)
        #expect(try store.notices().contains { $0.kind == .newState && $0.title == "First visit to Colorado" })
    }

    @Test func heights() throws {
        let store = try TravelStore.inMemory()
        try store.loadExample()
        let id = try #require(try store.atlas().journeys(in: ExampleData.coloradoTripID).first?.id)
        let profile = try #require(ElevationProfile(samples: (0..<160).map { 1600 + Double($0) }))
        try store.save(profile, of: id)
        #expect(try store.profile(of: id) == profile)
        // A new line makes the old heights wrong.
        try store.save(journeys: [try store.atlas().journey(id)!], routes: [id: [RoutePiece(isEstimated: false, points: [Coordinate(1, 1), Coordinate(1, 2)])]])
        #expect(try store.profile(of: id) == nil)
    }
}
