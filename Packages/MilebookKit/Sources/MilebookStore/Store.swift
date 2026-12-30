import Foundation
import GRDB
import MilebookCore

/// The travel history on this phone. One SQLite file, and nothing leaves the phone.
public final class TravelStore: Sendable {
    let database: any DatabaseWriter
    /// Reading the history, working something out and saving it is one step. Two imports at once would not see each other's journeys.
    private let turn = NSRecursiveLock()

    public init(_ database: any DatabaseWriter) throws {
        self.database = database
        try Schema.migrator.migrate(database)
    }

    public static func inMemory() throws -> TravelStore { try TravelStore(DatabaseQueue()) }

    public static func onDisk(folder: URL) throws -> TravelStore {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Readable after the first unlock, so journeys can be saved while the phone is locked.
        #if os(iOS)
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: folder.path)
        #endif
        return try TravelStore(DatabasePool(path: folder.appendingPathComponent("milebook.sqlite").path))
    }

    /// Does everything in `work` before anyone else may change something.
    public func alone<T>(_ work: () throws -> T) rethrows -> T {
        // In the middle of `together` it is this one's turn already.
        if Self.open?.store === self { return try work() }
        turn.lock()
        defer { turn.unlock() }
        return try work()
    }

    /// Everything in `work` is saved, or nothing at all when it throws. What `work` reads already has its own changes in it.
    func together<T>(_ work: () throws -> T) throws -> T {
        if Self.open?.store === self { return try work() }
        return try alone {
            try database.write { db in try Self.$open.withValue(OpenChange(store: self, db: db)) { try work() } }
        }
    }

    /// The change that `together` is in the middle of. Only the code it runs can see it.
    @TaskLocal private static var open: OpenChange?

    private struct OpenChange: @unchecked Sendable {
        let store: TravelStore
        let db: Database
    }

    private func read<T>(_ work: (Database) throws -> T) throws -> T {
        if let open = Self.open, open.store === self { return try work(open.db) }
        return try database.read(work)
    }

    private func write<T>(_ work: (Database) throws -> T) throws -> T {
        if let open = Self.open, open.store === self { return try work(open.db) }
        return try database.write(work)
    }

    // MARK: Reading

    /// Everything except the lines on the map, which are read when a map needs them.
    public func atlas() throws -> Atlas {
        try read { db in
            Atlas(journeys: try JourneyRow.fetchAll(db).map(\.journey), visits: try Visit.fetchAll(db),
                  places: try PlaceRow.fetchAll(db).map(\.place), trips: try Trip.fetchAll(db),
                  entries: try EntryRow.fetchAll(db).map(\.entry), sources: try Source.fetchAll(db))
        }
    }

    public func routes(of journeys: [UUID]) throws -> [UUID: [RoutePiece]] {
        try read { db in
            var result: [UUID: [RoutePiece]] = [:]
            for part in stride(from: 0, to: journeys.count, by: 500) {
                let ids = Array(journeys[part..<min(part + 500, journeys.count)])
                for row in try RouteRow.filter(ids.contains(Column("journeyID"))).order(Column("journeyID"), Column("position")).fetchAll(db) {
                    result[row.journeyID, default: []].append(row.piece)
                }
            }
            return result
        }
    }

    public func allRoutes() throws -> [UUID: [RoutePiece]] {
        try read { db in
            var result: [UUID: [RoutePiece]] = [:]
            let rows = try RouteRow.order(Column("journeyID"), Column("position")).fetchCursor(db)
            while let row = try rows.next() { result[row.journeyID, default: []].append(row.piece) }
            return result
        }
    }

    public func notices() throws -> [Notice] { try read { try Notice.order(Column("date").desc).limit(200).fetchAll($0) } }

    public func profile(of journey: UUID) throws -> ElevationProfile? {
        try read { try ProfileRow.fetchOne($0, key: journey) }.flatMap { try? JSONDecoder().decode(ElevationProfile.self, from: $0.body) }
    }

    public func note(_ name: String) throws -> Data? { try read { try NoteRow.fetchOne($0, key: name)?.body } }

    // MARK: Writing

    public func save(source: Source? = nil, places: [Place] = [], visits: [Visit] = [], trips: [Trip] = [], journeys: [Journey] = [],
                     routes: [UUID: [RoutePiece]] = [:], entries: [JournalEntry] = [], notices: [Notice] = []) throws {
        try write { db in
            try source?.save(db)
            for p in places { try PlaceRow(p).save(db) }
            for v in visits { try v.save(db) }
            for t in trips { try t.save(db) }
            for j in journeys {
                try JourneyRow(j).save(db)
                if let route = routes[j.id] { try Self.replace(route, of: j.id, db) }
            }
            for e in entries { try EntryRow(e).save(db) }
            for n in notices { try n.save(db) }
        }
    }

    private static func replace(_ route: [RoutePiece], of journey: UUID, _ db: Database) throws {
        _ = try RouteRow.filter(Column("journeyID") == journey).deleteAll(db)
        _ = try ProfileRow.deleteOne(db, key: journey)
        for (position, piece) in route.enumerated() {
            try RouteRow(journeyID: journey, position: position, isEstimated: piece.isEstimated, line: Polyline.encode(piece.points)).insert(db)
        }
    }

    public func save(_ profile: ElevationProfile, of journey: UUID) throws {
        let body = try JSONEncoder().encode(profile)
        try write { db in
            // The journey may have been deleted while the heights were on their way.
            guard try JourneyRow.exists(db, key: journey) else { return }
            try ProfileRow(journeyID: journey, body: body).save(db)
        }
    }

    public func save(note name: String, _ body: Data?) throws {
        try write { db in
            if let body { try NoteRow(name: name, body: body).save(db) } else { _ = try NoteRow.deleteOne(db, key: name) }
        }
    }

    public func delete(journeys: [UUID] = [], visits: [UUID] = [], trips: [UUID] = [], entries: [UUID] = [], notices: [UUID] = [], sources: [UUID] = []) throws {
        try write { db in
            _ = try JourneyRow.deleteAll(db, keys: journeys)
            _ = try Visit.deleteAll(db, keys: visits)
            _ = try Trip.deleteAll(db, keys: trips)
            _ = try EntryRow.deleteAll(db, keys: entries)
            _ = try Notice.deleteAll(db, keys: notices)
            _ = try Source.deleteAll(db, keys: sources)
            // The other copy of the same journey is gone, so this one is the only one and counts.
            try db.execute(sql: """
                UPDATE journey SET needsCheck = 0, leftOut = 0, checkReason = NULL, checkDetail = NULL, duplicateOf = NULL
                WHERE checkReason = 'duplicate' AND (needsCheck = 1 OR leftOut = 1) AND duplicateOf IS NOT NULL AND duplicateOf NOT IN (SELECT id FROM journey)
                """)
            // Someone who takes a whole file out and adds it again wants all of it.
            if !sources.isEmpty { _ = try NoteRow.deleteOne(db, key: Self.deletedNote) }
            // Trips and places that nothing points to any more.
            try db.execute(sql: "DELETE FROM trip WHERE id NOT IN (SELECT tripID FROM journey WHERE tripID IS NOT NULL)")
            try db.execute(sql: """
                DELETE FROM place WHERE isPrivate = 0 AND id NOT IN (SELECT placeID FROM visit)
                AND id NOT IN (SELECT fromPlaceID FROM journey WHERE fromPlaceID IS NOT NULL) AND id NOT IN (SELECT toPlaceID FROM journey WHERE toPlaceID IS NOT NULL)
                """)
        }
    }

    // MARK: What the person took away on purpose

    private static let deletedNote = "deleted", looseNote = "loose"

    /// Deletes journeys for good: a file that still has them doesn't bring them back.
    public func deleteForGood(_ journeys: [Journey], visits: [UUID] = []) throws {
        try alone {
            let all = try deletedTimes() + journeys.filter { $0.endedAt > $0.startedAt && $0.isTimeKnown }.map { DateInterval(start: $0.startedAt, end: $0.endedAt) }
            try save(note: Self.deletedNote, try JSONEncoder().encode(all))
            try delete(journeys: journeys.map(\.id), visits: visits)
        }
    }

    func deletedTimes() throws -> [DateInterval] { try note(Self.deletedNote).flatMap { try? JSONDecoder().decode([DateInterval].self, from: $0) } ?? [] }

    /// Takes a trip apart and keeps its journeys. Milebook doesn't put them together again by itself.
    public func removeTrip(_ id: UUID) throws {
        try alone {
            let mine = try atlas().journeys(in: id).map { j in var j = j; j.tripID = nil; return j }
            try save(note: Self.looseNote, try JSONEncoder().encode(try looseJourneys().union(mine.map(\.id))))
            try save(journeys: mine)
            try delete(trips: [id])
        }
    }

    /// Both lists, for a backup.
    public func takenAway() throws -> (deleted: [DateInterval], loose: [UUID]) { (try deletedTimes(), try looseJourneys().sorted { $0.uuidString < $1.uuidString }) }

    func addTakenAway(_ deleted: [DateInterval], _ loose: [UUID]) throws {
        if !deleted.isEmpty { try save(note: Self.deletedNote, try JSONEncoder().encode(Array(Set(try deletedTimes() + deleted)))) }
        if !loose.isEmpty { try save(note: Self.looseNote, try JSONEncoder().encode(try looseJourneys().union(loose))) }
    }

    /// Journeys of trips that the person took apart.
    func looseJourneys() throws -> Set<UUID> { try note(Self.looseNote).flatMap { try? JSONDecoder().decode(Set<UUID>.self, from: $0) } ?? [] }

    /// Looks at every journey again, also at those of trips that were taken apart. Returns how many trips are new.
    public func lookForTripsAgain() throws -> Int {
        try alone {
            try save(note: Self.looseNote, nil)
            return try regroup()
        }
    }

    public func markNoticesRead() throws { try write { try $0.execute(sql: "UPDATE notice SET isRead = 1") } }

    /// Leaves nothing behind, also not in the free pages of the file.
    public func deleteEverything() throws {
        try write { db in
            for table in ["notice", "note", "journalEntry", "visit", "journey", "trip", "place", "source"] { try db.execute(sql: "DELETE FROM \(table)") }
        }
        try database.vacuum()
    }

    // MARK: The example

    public func loadExample() throws {
        let e = try ExampleData()
        try save(source: e.source, places: e.places, visits: e.visits, trips: e.trips, journeys: e.journeys, routes: e.routes, entries: e.entries, notices: e.notices)
    }

    /// Takes the example out again. Anything of the person's own stays.
    public func removeExample() throws { try alone { try removeExampleNow() } }

    func hasExample() throws -> Bool { try read { try Source.filter(Column("kind") == Source.Kind.example.rawValue).fetchCount($0) } > 0 }

    func removeExampleIfNeeded() throws { if try hasExample() { try removeExample() } }

    private func removeExampleNow() throws {
        let e = try ExampleData()
        let mine = try read { db in try Trip.fetchAll(db).map(\.id) }.filter { id in !e.trips.contains { $0.id == id } }
        try delete(entries: e.entries.map(\.id), notices: e.notices.map(\.id), sources: [e.source.id])
        try write { db in
            let kept = Set(mine)
            for t in e.trips where !kept.contains(t.id) { _ = try Trip.deleteOne(db, key: t.id) }
        }
    }
}
