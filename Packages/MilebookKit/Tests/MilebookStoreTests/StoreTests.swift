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
        // On the first drive everything is new, so that is no news.
        #expect(try store.notices().isEmpty)
        // The same recording again, as after a crash in between, adds nothing.
        #expect(try store.add(raw, from: here, now: start.addingTimeInterval(7200)).report.journeys == 0)
        // Over to Cheyenne, for a night.
        let day = start.addingTimeInterval(86_400), north = (0...60).map { Sample(day.addingTimeInterval(Double($0) * 90), Coordinate(39.7392 + Double($0) * 0.0234, -104.9), accuracy: 8) }
        var next = RawHistory()
        next.movements = [RawMovement(start: north[0].time, end: north[60].time, from: north[0].coordinate, to: north[60].coordinate, mode: .car, path: north)]
        next.visits = [RawVisit(start: north[60].time, end: north[60].time.addingTimeInterval(40_000), coordinate: north[60].coordinate)]
        _ = try store.add(next, from: here, now: day.addingTimeInterval(86_400))
        #expect(try store.notices().contains { $0.kind == .newState && $0.title == "First visit to Wyoming" })
    }

    // MARK: Nothing twice, and nothing back that was taken away

    /// Two drives and a drive with a stop for lunch, in made-up places, as a file would have them.
    private func file(upTo days: Int = 3, late: TimeInterval = 0) -> RawHistory {
        func drive(_ from: Date, _ minutes: Int, _ a: Coordinate, _ b: Coordinate) -> RawMovement {
            let path = (0...minutes).map { i in
                let t = Double(i) / Double(minutes)
                return Sample(from.addingTimeInterval(Double(i) * 60), Coordinate(a.latitude + (b.latitude - a.latitude) * t, a.longitude + (b.longitude - a.longitude) * t), accuracy: 8)
            }
            return RawMovement(start: from, end: path.last!.time, from: a, to: b, mode: .car, path: path)
        }
        let start = Day(year: 2026, month: 5, day: 4).start(in: "America/Denver").addingTimeInterval(9 * 3600 + late)
        let denver = Coordinate(39.70, -105.00), springs = Coordinate(38.83, -104.82), pueblo = Coordinate(38.25, -104.61)
        var raw = RawHistory()
        // Down with lunch on the way, back in one go, and there again.
        raw.movements = [drive(start, 70, denver, springs), drive(start.addingTimeInterval(110 * 60), 50, springs, pueblo),
                         drive(start.addingTimeInterval(86_400), 110, pueblo, denver), drive(start.addingTimeInterval(2 * 86_400), 70, denver, springs)]
        raw.visits = [RawVisit(start: start.addingTimeInterval(-40_000), end: start, coordinate: denver), RawVisit(start: start.addingTimeInterval(160 * 60), end: start.addingTimeInterval(86_400), coordinate: pueblo)]
        raw.movements = Array(raw.movements.prefix(days + 1))
        return raw
    }

    @Test func aFileAddedAgainLeavesYourChangesAlone() throws {
        let store = try TravelStore.inMemory()
        func add(_ name: String) throws -> ImportReport { try store.add(file(), from: Source(kind: .googleTimeline, name: name, importedAt: .now)).report }
        #expect(try add("First").journeys == 3) // lunch is part of the first drive
        #expect(try add("Second").journeys == 0)
        // Cut the drive back in two, and give the last one other times.
        let atlas = try store.atlas(), back = atlas.journeys[1], place = Place(name: "Here", kind: .stop, coordinate: Coordinate(39.0, -104.8))
        let halves = back.split(at: 0.5, place: place, route: try store.routes(of: [back.id])[back.id]!)
        var last = atlas.journeys[2]
        last.startedAt += 240
        try store.save(places: [place], journeys: [halves.first, halves.second, last])
        let total = try store.atlas().totals.lifetime.total
        #expect(try add("Third").journeys == 0)
        #expect(try abs(store.atlas().totals.lifetime.total - total) < 1)
        // From another app the same drive is a question and not more miles.
        let other = try store.add(file(), from: Source(kind: .routeFile, name: "Route", importedAt: .now)).report
        #expect(other.journeys == other.needsCheck)
        #expect(try abs(store.atlas().totals.lifetime.total - total) < 1)
    }

    @Test func whatYouDeleteStaysDeleted() throws {
        let store = try TravelStore.inMemory(), source = Source(kind: .googleTimeline, name: "First", importedAt: .now)
        _ = try store.add(file(), from: source)
        let back = try store.atlas().journeys[1]
        try store.deleteForGood([back])
        let total = try store.atlas().totals.lifetime.total
        #expect(try store.add(file(), from: Source(kind: .googleTimeline, name: "Second", importedAt: .now)).report.journeys == 0)
        #expect(try store.atlas().totals.lifetime.total == total)
        // Taking out the file and adding it again is a fresh start.
        try store.delete(sources: [source.id])
        #expect(try store.add(file(), from: Source(kind: .googleTimeline, name: "Third", importedAt: .now)).report.journeys == 3)
    }

    @Test func aNewerFileMakesStaysLonger() throws {
        let store = try TravelStore.inMemory()
        var old = file(upTo: 1), new = file()
        old.visits[1].end = old.visits[1].start.addingTimeInterval(3600)
        _ = try store.add(old, from: Source(kind: .googleTimeline, name: "Old", importedAt: .now))
        #expect(try store.atlas().trips.isEmpty)
        new.visits[1].start += 600
        _ = try store.add(new, from: Source(kind: .googleTimeline, name: "New", importedAt: .now))
        let stay = try #require(try store.atlas().visits.last)
        #expect(stay.arrivedAt == old.visits[1].start && stay.leftAt == new.visits[1].end)
    }

    @Test func aGapIsFilledByTheDriveThatWasMissing() throws {
        let store = try TravelStore.inMemory(), whole = file(upTo: 1)
        var holes = whole
        holes.movements = []
        #expect(try store.add(holes, from: Source(kind: .googleTimeline, name: "Holes", importedAt: .now)).report.needsCheck == 1)
        _ = try store.add(whole, from: Source(kind: .googleTimeline, name: "Whole", importedAt: .now))
        let atlas = try store.atlas()
        #expect(atlas.review(.uncertain).isEmpty && atlas.journeys.count == 1 && atlas.totals.lifetime.total > 150_000)
    }

    @Test func twoFilesAtOnceCountOnce() async throws {
        let store = try TravelStore.inMemory(), raw = file()
        try await withThrowingTaskGroup(of: Void.self) { group in
            for n in 0..<4 { group.addTask { _ = try store.add(raw, from: Source(kind: .googleTimeline, name: "\(n)", importedAt: .now)) } }
            try await group.waitForAll()
        }
        #expect(try store.atlas().journeys.count == 3)
    }

    @Test func aBackupOverTheSameTravelsCountsOnce() throws {
        let old = try TravelStore.inMemory(), new = try TravelStore.inMemory(), life = MadeUpHistory(days: 60)
        _ = try old.importFile(life.iPhoneFile(), name: "Timeline.json")
        var named = try #require(try old.atlas().journeys.first)
        named.name = "The first one"
        try old.save(journeys: [named])
        let atlas = try old.atlas(), backup = try Backup(atlas: atlas, routes: old.allRoutes(), photos: [:], at: .now).json()
        // The new phone already has the same file, so every journey is there under another number.
        _ = try new.importFile(life.iPhoneFile(), name: "Timeline.json")
        _ = try new.importFile(backup, name: "Backup.json")
        let both = try new.atlas()
        #expect(both.journeys.count == atlas.journeys.count && both.visits.count == atlas.visits.count && both.trips.count == atlas.trips.count)
        #expect(abs(both.totals.lifetime.total - atlas.totals.lifetime.total) < 1 && both.journeys.first?.name == "The first one")
        // And once more changes nothing.
        _ = try new.importFile(backup, name: "Backup.json")
        #expect(try new.atlas().journeys.count == atlas.journeys.count)
    }

    @Test func aTripYouTakeApartStaysApart() throws {
        let store = try TravelStore.inMemory(), life = MadeUpHistory(days: 120)
        _ = try store.importFile(life.iPhoneFile(), name: "Timeline.json")
        let atlas = try store.atlas(), trip = try #require(atlas.trips.first)
        try store.removeTrip(trip.id)
        try store.regroup()
        #expect(try store.atlas().trips.count == atlas.trips.count - 1 && store.atlas().totals == atlas.totals)
        #expect(try store.lookForTripsAgain() == 1)
        #expect(try store.atlas().trips.count == atlas.trips.count)
    }

    @Test func theJournalStaysWithItsTrip() throws {
        let store = try TravelStore.inMemory(), life = MadeUpHistory(days: 120)
        _ = try store.importFile(life.iPhoneFile(), name: "Timeline.json")
        let trip = try #require(try store.atlas().trips.first)
        try store.save(entries: [JournalEntry(tripID: trip.id, date: .now, timeZone: "GMT", title: "Rain", text: "")])
        try store.regroup()
        #expect(try store.atlas().entries.first?.tripID == trip.id)
    }

    @Test func removingOneCopyCountsTheOther() throws {
        let store = try TravelStore.inMemory(), first = Source(kind: .googleTimeline, name: "First", importedAt: .now)
        _ = try store.add(file(), from: first)
        let total = try store.atlas().totals.lifetime.total
        // Another phone, five minutes behind.
        _ = try store.add(file(late: 300), from: Source(kind: .routeFile, name: "Second", importedAt: .now))
        let both = try store.atlas().totals
        #expect(abs(both.lifetime.total - total) < 1 && both.waitingForCheck > 0)
        try store.delete(sources: [first.id])
        let left = try store.atlas()
        #expect(left.review(.uncertain).isEmpty)
        #expect(abs(left.totals.lifetime.total - total) < total * 0.02)
    }

    @Test func yourOwnTravelsTakeThePlaceOfTheExample() throws {
        let store = try TravelStore.inMemory()
        try store.loadExample()
        _ = try store.add(file(), from: Source(kind: .googleTimeline, name: "Mine", importedAt: .now))
        let atlas = try store.atlas()
        #expect(!atlas.isExample && atlas.journeys.count == 3)
    }

    // MARK: Canceled in the middle

    /// Cancels its own task as soon as the bar passes `share`.
    private func cancels(at share: Double) -> (Double) -> Void { { p in if p >= share { withUnsafeCurrentTask { $0?.cancel() } } } }

    @Test(arguments: [0.05, 0.3, 0.55, 0.8, 0.9, 0.94]) func aCanceledFileLeavesEverythingAsItWas(share: Double) async throws {
        let store = try TravelStore.inMemory(), originals = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: originals) }
        try store.loadExample()
        let before = try store.atlas(), notices = try store.notices().count, routes = try store.allRoutes().count
        let file = MadeUpHistory(days: 120).iPhoneFile()
        let result = await Task { try store.importFile(file, name: "Timeline.json", originals: originals, progress: cancels(at: share)) }.result
        #expect(throws: CancellationError.self) { try result.get() }
        let after = try store.atlas()
        #expect(after.isExample && after.totals == before.totals)
        #expect(after.journeys.count == before.journeys.count && after.trips.count == before.trips.count)
        #expect(after.sources.count == before.sources.count)
        #expect(try store.notices().count == notices && store.allRoutes().count == routes)
        #expect((try? FileManager.default.contentsOfDirectory(atPath: originals.path))?.isEmpty != false)
        // The same file goes in as if nothing had happened.
        #expect(try store.importFile(file, name: "Timeline.json").report.journeys > 100)
        #expect(try !store.atlas().isExample)
    }

    @Test func aCanceledBackupLeavesEverythingAsItWas() async throws {
        let store = try TravelStore.inMemory(), other = try TravelStore.inMemory()
        _ = try other.importFile(MadeUpHistory(days: 40).iPhoneFile(), name: "Timeline.json")
        let backup = try Backup(atlas: other.atlas(), routes: other.allRoutes(), photos: [:], at: .now).json()
        _ = try store.add(file(), from: Source(kind: .googleTimeline, name: "Mine", importedAt: .now))
        let before = try store.atlas(), notices = try store.notices().count
        let result = await Task { try store.importFile(backup, name: "Milebook.json", onlyBackup: true, progress: cancels(at: 0.5)) }.result
        #expect(throws: CancellationError.self) { try result.get() }
        #expect(try store.atlas().totals == before.totals && store.atlas().sources.count == 1 && store.notices().count == notices)
        _ = try store.importFile(backup, name: "Milebook.json", onlyBackup: true)
        #expect(try store.atlas().journeys.count > before.journeys.count)
    }

    @Test func onlyABackupOpensAsABackup() throws {
        let store = try TravelStore.inMemory()
        let texts = ["<gpx></gpx>", "PK\u{3}\u{4}", "", "hello { there", #"{"type": "FeatureCollection", "features": []}"#]
        for wrong in texts.map({ Data($0.utf8) }) + [MadeUpHistory(days: 5).iPhoneFile()] {
            #expect(throws: ImportProblem.notBackup) { try store.importFile(wrong, name: "Wrong.json", onlyBackup: true) }
        }
        #expect(throws: ImportProblem.wrongPassword) { try store.importFile(Backup.lockedMark + Data([1, 2, 3]), name: "Locked.milebook", onlyBackup: true) }
        #expect(try store.atlas().isEmpty)
    }

    @Test func aBackupFromALaterMilebookSaysSo() throws {
        let store = try TravelStore.inMemory()
        #expect(throws: ImportProblem.newerBackup) { try store.importFile(Data(#"{"milebook": 99, "trips": {}}"#.utf8), name: "Later.json") }
        #expect(throws: ImportProblem.unknownFormat) { try store.importFile(Data(#"{"milebook": 1}"#.utf8), name: "Broken.json") }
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
