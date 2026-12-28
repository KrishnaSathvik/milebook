import Foundation
import GRDB
import MilebookCore

extension Source: FetchableRecord, PersistableRecord { public static let databaseTableName = "source" }
extension Trip: FetchableRecord, PersistableRecord { public static let databaseTableName = "trip" }
extension Visit: FetchableRecord, PersistableRecord { public static let databaseTableName = "visit" }

private struct PlaceRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "place"
    var id: UUID, name: String, kind: String, latitude: Double, longitude: Double
    var city: String?, region: String?, country: String?

    init(_ p: Place) {
        (id, name, kind) = (p.id, p.name, p.kind.rawValue)
        (latitude, longitude) = (p.coordinate.latitude, p.coordinate.longitude)
        (city, region, country) = (p.city, p.region, p.country)
    }

    var place: Place {
        Place(id: id, name: name, kind: .init(rawValue: kind) ?? .other, coordinate: Coordinate(latitude, longitude),
              city: city, region: region, country: country)
    }
}

private struct JourneyRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "journey"
    var id: UUID, tripID: UUID?, sourceID: UUID, fromPlaceID: UUID?, toPlaceID: UUID?
    var mode: String, startedAt: Date, endedAt: Date, timeZone: String
    var recordedMeters: Double, estimatedMeters: Double, movingTime: Double?, needsCheck: Bool, leftOut: Bool

    init(_ j: Journey) {
        (id, tripID, sourceID, fromPlaceID, toPlaceID) = (j.id, j.tripID, j.sourceID, j.fromPlaceID, j.toPlaceID)
        (mode, startedAt, endedAt, timeZone) = (j.mode.rawValue, j.startedAt, j.endedAt, j.timeZone)
        (recordedMeters, estimatedMeters) = (j.distance.recorded, j.distance.estimated)
        (movingTime, needsCheck, leftOut) = (j.movingTime, j.needsCheck, j.leftOut)
    }

    var journey: Journey {
        Journey(id: id, tripID: tripID, sourceID: sourceID, fromPlaceID: fromPlaceID, toPlaceID: toPlaceID,
                mode: TravelMode(rawValue: mode) ?? .unknown, startedAt: startedAt, endedAt: endedAt, timeZone: timeZone,
                distance: DistanceSum(recorded: recordedMeters, estimated: estimatedMeters),
                movingTime: movingTime, needsCheck: needsCheck, leftOut: leftOut)
    }
}

private struct RouteRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "routePiece"
    var journeyID: UUID, position: Int, isEstimated: Bool, line: String
}

/// A flight on the world map.
public struct WorldFlight: Hashable, Sendable {
    public var from: Coordinate
    public var to: Coordinate
    public var isEstimated: Bool
}

/// Everything Home shows, read in one go.
public struct HomeSummary: Hashable, Sendable {
    public var totals = Totals()
    public var places = PlaceCounts()
    public var flights: [WorldFlight] = []
    public var recentTrip: TripDetail?
    public var isExample = false

    public init() {}
    public var isEmpty: Bool { totals.lifetime.total == 0 && places.countries.isEmpty && recentTrip == nil }
}

/// The travel history on this phone. One SQLite file, and nothing leaves the phone.
public final class TravelStore: Sendable {
    private let database: any DatabaseWriter

    public init(_ database: any DatabaseWriter) throws {
        self.database = database
        try Self.migrator.migrate(database)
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

    private static var migrator: DatabaseMigrator {
        var m = DatabaseMigrator()
        m.registerMigration("1") { db in
            try db.create(table: "source") { t in
                t.primaryKey("id", .blob)
                t.column("kind", .text).notNull()
                t.column("name", .text).notNull()
                t.column("importedAt", .datetime).notNull()
            }
            // The record exactly as it arrived. Never changed, so better code can read it again.
            try db.create(table: "original") { t in
                t.autoIncrementedPrimaryKey("id")
                t.belongsTo("source", onDelete: .cascade).notNull()
                t.column("body", .blob).notNull()
            }
            try db.create(table: "place") { t in
                t.primaryKey("id", .blob)
                t.column("name", .text).notNull()
                t.column("kind", .text).notNull()
                t.column("latitude", .double).notNull()
                t.column("longitude", .double).notNull()
                t.column("city", .text)
                t.column("region", .text)
                t.column("country", .text)
            }
            try db.create(table: "visit") { t in
                t.primaryKey("id", .blob)
                t.column("placeID", .blob).notNull().indexed().references("place", onDelete: .cascade)
                t.column("arrivedAt", .datetime).notNull().indexed()
                t.column("timeZone", .text).notNull()
                t.column("onlyPassedThrough", .boolean).notNull()
            }
            try db.create(table: "trip") { t in
                t.primaryKey("id", .blob)
                t.column("name", .text).notNull()
                t.column("coverPhoto", .text)
            }
            try db.create(table: "journey") { t in
                t.primaryKey("id", .blob)
                t.column("tripID", .blob).indexed().references("trip", onDelete: .setNull)
                t.column("sourceID", .blob).notNull().indexed().references("source", onDelete: .cascade)
                t.column("fromPlaceID", .blob).references("place", onDelete: .setNull)
                t.column("toPlaceID", .blob).references("place", onDelete: .setNull)
                t.column("mode", .text).notNull()
                t.column("startedAt", .datetime).notNull().indexed()
                t.column("endedAt", .datetime).notNull()
                t.column("timeZone", .text).notNull()
                t.column("recordedMeters", .double).notNull().check { $0 >= 0 }
                t.column("estimatedMeters", .double).notNull().check { $0 >= 0 }
                t.column("movingTime", .double)
                t.column("needsCheck", .boolean).notNull()
                t.column("leftOut", .boolean).notNull()
            }
            try db.create(table: "routePiece") { t in
                t.column("journeyID", .blob).notNull().references("journey", onDelete: .cascade)
                t.column("position", .integer).notNull()
                t.column("isEstimated", .boolean).notNull()
                t.column("line", .text).notNull()
                t.primaryKey(["journeyID", "position"])
            }
        }
        return m
    }

    // MARK: Writing

    public func save(source: Source, places: [Place], visits: [Visit], trips: [Trip], journeys: [Journey],
                     routes: [UUID: [RoutePiece]]) throws {
        try database.write { db in
            try source.save(db)
            for p in places { try PlaceRow(p).save(db) }
            for v in visits { try v.save(db) }
            for t in trips { try t.save(db) }
            for j in journeys {
                try JourneyRow(j).save(db)
                for (position, piece) in (routes[j.id] ?? []).enumerated() {
                    try RouteRow(journeyID: j.id, position: position, isEstimated: piece.isEstimated,
                                 line: Polyline.encode(piece.points)).save(db)
                }
            }
        }
    }

    public func loadExample() throws {
        let e = try ExampleData()
        try save(source: e.source, places: e.places, visits: e.visits, trips: e.trips, journeys: e.journeys, routes: e.routes)
    }

    /// Takes the example out again. The example is only ever loaded into an empty history.
    public func removeExample() throws {
        let e = try ExampleData()
        try database.write { db in
            _ = try Source.deleteOne(db, key: e.source.id)
            _ = try Trip.deleteAll(db, keys: e.trips.map(\.id))
            _ = try PlaceRow.deleteAll(db, keys: e.places.map(\.id))
        }
    }

    public func rename(trip id: UUID, to name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        try database.write { db in
            guard var trip = try Trip.fetchOne(db, key: id) else { return }
            trip.name = trimmed
            try trip.update(db)
        }
    }

    // MARK: Reading

    public func totals() throws -> Totals { try database.read { Totals(try Self.journeys($0)) } }

    public func home() throws -> HomeSummary {
        try database.read { db in
            var home = HomeSummary()
            let journeys = try Self.journeys(db)
            let places = Dictionary(uniqueKeysWithValues: try PlaceRow.fetchAll(db).map { ($0.id, $0.place) })
            home.totals = Totals(journeys)
            home.places = PlaceCounts(visits: try Visit.fetchAll(db), places: places)
            home.isExample = try Source.filter(Column("kind") == Source.Kind.example.rawValue).fetchCount(db) > 0

            var seen = Set<WorldFlight>()
            for j in journeys where j.mode == .plane && !j.needsCheck {
                guard let a = j.fromPlaceID.flatMap({ places[$0] })?.coordinate,
                      let b = j.toPlaceID.flatMap({ places[$0] })?.coordinate else { continue }
                // There and back is one line on the map.
                let ordered = (a.longitude, a.latitude) < (b.longitude, b.latitude) ? (a, b) : (b, a)
                let flight = WorldFlight(from: ordered.0, to: ordered.1, isEstimated: j.kind == .estimated)
                if seen.insert(flight).inserted { home.flights.append(flight) }
            }
            if let latest = journeys.filter({ $0.tripID != nil }).max(by: { $0.startedAt < $1.startedAt })?.tripID {
                home.recentTrip = try Self.detail(db, latest, places)
            }
            return home
        }
    }

    public func trip(_ id: UUID) throws -> TripDetail? {
        try database.read { db in
            let places = Dictionary(uniqueKeysWithValues: try PlaceRow.fetchAll(db).map { ($0.id, $0.place) })
            return try Self.detail(db, id, places)
        }
    }

    private static func journeys(_ db: Database) throws -> [Journey] {
        try JourneyRow.order(Column("startedAt")).fetchAll(db).map(\.journey)
    }

    private static func detail(_ db: Database, _ id: UUID, _ places: [UUID: Place]) throws -> TripDetail? {
        guard let trip = try Trip.fetchOne(db, key: id) else { return nil }
        let legs = try JourneyRow.filter(Column("tripID") == id).order(Column("startedAt")).fetchAll(db).map { row in
            let pieces = try RouteRow.filter(Column("journeyID") == row.id).order(Column("position")).fetchAll(db)
            return TripDetail.Leg(
                journey: row.journey, from: row.fromPlaceID.flatMap { places[$0] }, to: row.toPlaceID.flatMap { places[$0] },
                route: pieces.map { RoutePiece(isEstimated: $0.isEstimated, points: Polyline.decode($0.line)) }
            )
        }
        return TripDetail(trip: trip, legs: legs)
    }
}
