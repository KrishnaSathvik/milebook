import Foundation
import GRDB
import MilebookCore

/// The travel history on this phone. One SQLite file, and nothing leaves the phone.
public final class TravelStore: Sendable {
    let database: any DatabaseWriter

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

    // MARK: Reading

    /// Everything except the lines on the map, which are read when a map needs them.
    public func atlas() throws -> Atlas {
        try database.read { db in
            Atlas(journeys: try JourneyRow.fetchAll(db).map(\.journey), visits: try Visit.fetchAll(db),
                  places: try PlaceRow.fetchAll(db).map(\.place), trips: try Trip.fetchAll(db),
                  entries: try EntryRow.fetchAll(db).map(\.entry), sources: try Source.fetchAll(db))
        }
    }

    public func routes(of journeys: [UUID]) throws -> [UUID: [RoutePiece]] {
        try database.read { db in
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
        try database.read { db in
            var result: [UUID: [RoutePiece]] = [:]
            let rows = try RouteRow.order(Column("journeyID"), Column("position")).fetchCursor(db)
            while let row = try rows.next() { result[row.journeyID, default: []].append(row.piece) }
            return result
        }
    }

    public func notices() throws -> [Notice] { try database.read { try Notice.order(Column("date").desc).limit(200).fetchAll($0) } }

    public func profile(of journey: UUID) throws -> ElevationProfile? {
        try database.read { try ProfileRow.fetchOne($0, key: journey) }.flatMap { try? JSONDecoder().decode(ElevationProfile.self, from: $0.body) }
    }

    public func note(_ name: String) throws -> Data? { try database.read { try NoteRow.fetchOne($0, key: name)?.body } }

    // MARK: Writing

    public func save(source: Source? = nil, places: [Place] = [], visits: [Visit] = [], trips: [Trip] = [], journeys: [Journey] = [],
                     routes: [UUID: [RoutePiece]] = [:], entries: [JournalEntry] = [], notices: [Notice] = []) throws {
        try database.write { db in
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
        try database.write { db in
            // The journey may have been deleted while the heights were on their way.
            guard try JourneyRow.exists(db, key: journey) else { return }
            try ProfileRow(journeyID: journey, body: body).save(db)
        }
    }

    public func save(note name: String, _ body: Data?) throws {
        try database.write { db in
            if let body { try NoteRow(name: name, body: body).save(db) } else { _ = try NoteRow.deleteOne(db, key: name) }
        }
    }

    public func delete(journeys: [UUID] = [], visits: [UUID] = [], trips: [UUID] = [], entries: [UUID] = [], notices: [UUID] = [], sources: [UUID] = []) throws {
        try database.write { db in
            _ = try JourneyRow.deleteAll(db, keys: journeys)
            _ = try Visit.deleteAll(db, keys: visits)
            _ = try Trip.deleteAll(db, keys: trips)
            _ = try EntryRow.deleteAll(db, keys: entries)
            _ = try Notice.deleteAll(db, keys: notices)
            _ = try Source.deleteAll(db, keys: sources)
            // Trips and places that nothing points to any more.
            try db.execute(sql: "DELETE FROM trip WHERE id NOT IN (SELECT tripID FROM journey WHERE tripID IS NOT NULL)")
            try db.execute(sql: """
                DELETE FROM place WHERE isPrivate = 0 AND id NOT IN (SELECT placeID FROM visit)
                AND id NOT IN (SELECT fromPlaceID FROM journey WHERE fromPlaceID IS NOT NULL) AND id NOT IN (SELECT toPlaceID FROM journey WHERE toPlaceID IS NOT NULL)
                """)
        }
    }

    /// Gives trips the photos that Milebook found for them. Returns the trips that took one: meanwhile the person may have chosen for themselves.
    public func addFound(covers: [UUID: String]) throws -> Set<UUID> {
        try database.write { db in
            var taken = Set<UUID>()
            for (id, photo) in covers {
                guard var trip = try Trip.fetchOne(db, key: id), trip.coverChoice == .open, trip.coverPhoto == nil else { continue }
                (trip.coverPhoto, trip.coverChoice) = (photo, .automatic)
                try trip.update(db)
                taken.insert(id)
            }
            return taken
        }
    }

    /// Takes away the photos that Milebook found, and returns their names. The ones the person chose stay.
    public func removeFoundCovers() throws -> [String] {
        try database.write { db in
            let found = try Trip.filter(Column("coverChoice") == Trip.CoverChoice.automatic.rawValue).fetchAll(db)
            for var trip in found {
                (trip.coverPhoto, trip.coverChoice) = (nil, .open)
                try trip.update(db)
            }
            return found.compactMap { t in t.coverPhoto }
        }
    }

    public func markNoticesRead() throws { try database.write { try $0.execute(sql: "UPDATE notice SET isRead = 1") } }

    /// Leaves nothing behind, also not in the free pages of the file.
    public func deleteEverything() throws {
        try database.write { db in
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
    public func removeExample() throws {
        let e = try ExampleData()
        let mine = try database.read { db in try Trip.fetchAll(db).map(\.id) }.filter { id in !e.trips.contains { $0.id == id } }
        try delete(entries: e.entries.map(\.id), notices: e.notices.map(\.id), sources: [e.source.id])
        try database.write { db in
            let kept = Set(mine)
            for t in e.trips where !kept.contains(t.id) { _ = try Trip.deleteOne(db, key: t.id) }
        }
    }
}
