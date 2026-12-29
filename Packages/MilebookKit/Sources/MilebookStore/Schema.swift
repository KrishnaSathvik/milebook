import Foundation
import GRDB
import MilebookCore

// How each record is kept. Numbers that are read by the thousand have columns of their own,
// and small lists that most records don't have are kept as text.

extension Source: FetchableRecord, PersistableRecord { public static let databaseTableName = "source" }
extension Trip: FetchableRecord, PersistableRecord { public static let databaseTableName = "trip" }
extension Visit: FetchableRecord, PersistableRecord { public static let databaseTableName = "visit" }
extension Notice: FetchableRecord, PersistableRecord { public static let databaseTableName = "notice" }

struct PlaceRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "place"
    var id: UUID, name: String, kind: String, latitude: Double, longitude: Double
    var city: String?, region: String?, country: String?, park: String?
    var isPrivate: Bool, isNameGuessed: Bool, reference: String?

    init(_ p: Place) {
        id = p.id
        name = p.name
        kind = p.kind.rawValue
        latitude = p.coordinate.latitude
        longitude = p.coordinate.longitude
        city = p.city
        region = p.region
        country = p.country
        park = p.park
        isPrivate = p.isPrivate
        isNameGuessed = p.isNameGuessed
        reference = p.reference
    }

    var place: Place {
        Place(id: id, name: name, kind: .init(rawValue: kind) ?? .other, coordinate: Coordinate(latitude, longitude),
              city: city, region: region, country: country, park: park, isPrivate: isPrivate, isNameGuessed: isNameGuessed, reference: reference)
    }
}

struct JourneyRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "journey"
    var id: UUID, tripID: UUID?, sourceID: UUID, fromPlaceID: UUID?, toPlaceID: UUID?
    var mode: String, startedAt: Date, endedAt: Date, timeZone: String, endTimeZone: String?
    var recordedMeters: Double, estimatedMeters: Double, movingTime: Double?, needsCheck: Bool, leftOut: Bool
    var checkReason: String?, checkDetail: String?, originalMeters: Double?, duplicateOf: UUID?, isModeSure: Bool
    var stops: String?, regions: String?, flightNumber: String?, name: String?, isTimeKnown: Bool

    init(_ j: Journey) {
        id = j.id
        tripID = j.tripID
        sourceID = j.sourceID
        fromPlaceID = j.fromPlaceID
        toPlaceID = j.toPlaceID
        mode = j.mode.rawValue
        startedAt = j.startedAt
        endedAt = j.endedAt
        timeZone = j.timeZone
        endTimeZone = j.endTimeZone
        recordedMeters = j.distance.recorded
        estimatedMeters = j.distance.estimated
        movingTime = j.movingTime
        needsCheck = j.needsCheck
        leftOut = j.leftOut
        checkReason = j.checkReason?.rawValue
        checkDetail = j.checkDetail
        originalMeters = j.originalMeters
        duplicateOf = j.duplicateOf
        isModeSure = j.isModeSure
        stops = j.stops.isEmpty ? nil : (try? JSONEncoder().encode(j.stops)).map { String(decoding: $0, as: UTF8.self) }
        regions = j.regions.isEmpty ? nil : j.regions.joined(separator: " ")
        flightNumber = j.flightNumber
        name = j.name
        isTimeKnown = j.isTimeKnown
    }

    var journey: Journey {
        Journey(id: id, tripID: tripID, sourceID: sourceID, fromPlaceID: fromPlaceID, toPlaceID: toPlaceID,
                mode: TravelMode(rawValue: mode) ?? .unknown, startedAt: startedAt, endedAt: endedAt, timeZone: timeZone, endTimeZone: endTimeZone,
                distance: DistanceSum(recorded: recordedMeters, estimated: estimatedMeters),
                movingTime: movingTime, needsCheck: needsCheck, leftOut: leftOut,
                checkReason: checkReason.flatMap(CheckReason.init), checkDetail: checkDetail, originalMeters: originalMeters, duplicateOf: duplicateOf,
                isModeSure: isModeSure, stops: stops.flatMap { try? JSONDecoder().decode([JourneyStop].self, from: Data($0.utf8)) } ?? [],
                regions: regions?.split(separator: " ").map(String.init) ?? [], flightNumber: flightNumber, name: name, isTimeKnown: isTimeKnown)
    }
}

struct RouteRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "routePiece"
    var journeyID: UUID, position: Int, isEstimated: Bool, line: String

    var piece: RoutePiece { RoutePiece(isEstimated: isEstimated, points: Polyline.decode(line)) }
}

struct EntryRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "journalEntry"
    var id: UUID, tripID: UUID?, date: Date, timeZone: String, title: String, text: String, placeName: String
    var latitude: Double?, longitude: Double?, photo: String?

    init(_ e: JournalEntry) {
        id = e.id
        tripID = e.tripID
        date = e.date
        timeZone = e.timeZone
        title = e.title
        text = e.text
        placeName = e.placeName
        latitude = e.coordinate?.latitude
        longitude = e.coordinate?.longitude
        photo = e.photo
    }

    var entry: JournalEntry {
        var c: Coordinate?
        if let latitude, let longitude { c = Coordinate(latitude, longitude) }
        return JournalEntry(id: id, tripID: tripID, date: date, timeZone: timeZone, title: title, text: text, placeName: placeName, coordinate: c, photo: photo)
    }
}

/// Small things with a name: the journey under way, the heights along a route.
struct NoteRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "note"
    var name: String, body: Data
}

struct ProfileRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "profile"
    var journeyID: UUID, body: Data
}

enum Schema {
    static var migrator: DatabaseMigrator {
        var m = DatabaseMigrator()
        m.registerMigration("1") { db in
            try db.create(table: "source") { t in
                t.primaryKey("id", .blob)
                t.column("kind", .text).notNull()
                t.column("name", .text).notNull()
                t.column("importedAt", .datetime).notNull()
                t.column("original", .text)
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
                t.column("park", .text)
                t.column("isPrivate", .boolean).notNull()
                t.column("isNameGuessed", .boolean).notNull()
                t.column("reference", .text)
            }
            try db.create(table: "visit") { t in
                t.primaryKey("id", .blob)
                t.column("placeID", .blob).notNull().indexed().references("place", onDelete: .cascade)
                t.column("sourceID", .blob).indexed().references("source", onDelete: .cascade)
                t.column("arrivedAt", .datetime).notNull()
                t.column("leftAt", .datetime)
                t.column("timeZone", .text).notNull()
                t.column("onlyPassedThrough", .boolean).notNull()
                t.column("arrivedBy", .text)
            }
            try db.create(table: "trip") { t in
                t.primaryKey("id", .blob)
                t.column("name", .text).notNull()
                t.column("coverPhoto", .text)
                t.column("isAutomatic", .boolean).notNull()
            }
            try db.create(table: "journey") { t in
                t.primaryKey("id", .blob)
                t.column("tripID", .blob).indexed().references("trip", onDelete: .setNull)
                t.column("sourceID", .blob).notNull().indexed().references("source", onDelete: .cascade)
                t.column("fromPlaceID", .blob).indexed().references("place", onDelete: .setNull)
                t.column("toPlaceID", .blob).indexed().references("place", onDelete: .setNull)
                t.column("mode", .text).notNull()
                t.column("startedAt", .datetime).notNull().indexed()
                t.column("endedAt", .datetime).notNull()
                t.column("timeZone", .text).notNull()
                t.column("endTimeZone", .text)
                t.column("recordedMeters", .double).notNull().check { $0 >= 0 }
                t.column("estimatedMeters", .double).notNull().check { $0 >= 0 }
                t.column("movingTime", .double)
                t.column("needsCheck", .boolean).notNull()
                t.column("leftOut", .boolean).notNull()
                t.column("checkReason", .text)
                t.column("checkDetail", .text)
                t.column("originalMeters", .double)
                t.column("duplicateOf", .blob)
                t.column("isModeSure", .boolean).notNull()
                t.column("stops", .text)
                t.column("regions", .text)
                t.column("flightNumber", .text)
                t.column("name", .text)
                t.column("isTimeKnown", .boolean).notNull()
            }
            try db.create(table: "routePiece") { t in
                t.column("journeyID", .blob).notNull().references("journey", onDelete: .cascade)
                t.column("position", .integer).notNull()
                t.column("isEstimated", .boolean).notNull()
                t.column("line", .text).notNull()
                t.primaryKey(["journeyID", "position"])
            }
            try db.create(table: "profile") { t in
                t.column("journeyID", .blob).notNull().references("journey", onDelete: .cascade)
                t.column("body", .blob).notNull()
                t.primaryKey(["journeyID"])
            }
            try db.create(table: "journalEntry") { t in
                t.primaryKey("id", .blob)
                t.column("tripID", .blob).indexed().references("trip", onDelete: .setNull)
                t.column("date", .datetime).notNull()
                t.column("timeZone", .text).notNull()
                t.column("title", .text).notNull()
                t.column("text", .text).notNull()
                t.column("placeName", .text).notNull()
                t.column("latitude", .double)
                t.column("longitude", .double)
                t.column("photo", .text)
            }
            try db.create(table: "notice") { t in
                t.primaryKey("id", .blob)
                t.column("kind", .text).notNull()
                t.column("date", .datetime).notNull()
                t.column("title", .text).notNull()
                t.column("detail", .text).notNull()
                t.column("about", .text)
                t.column("isRead", .boolean).notNull()
            }
            try db.create(table: "note") { t in
                t.primaryKey("name", .text)
                t.column("body", .blob).notNull()
            }
        }
        m.registerMigration("2") { db in
            try db.alter(table: "trip") { $0.add(column: "coverChoice", .text).notNull().defaults(to: "open") }
            // Until now every photo was chosen by the person.
            try db.execute(sql: "UPDATE trip SET coverChoice = 'byHand' WHERE coverPhoto IS NOT NULL")
        }
        return m
    }
}
