import Foundation

/// Everything Milebook knows, in one file you can keep, read and open again.
public struct Backup: Codable, Sendable {
    /// Raised when the file changes in a way that an older app can't read.
    public static let version = 1
    /// How a file that is locked with a password begins.
    public static let lockedMark = Data("MILEBOOK-LOCKED-1\n".utf8)

    public struct Route: Codable, Sendable {
        public var journey: UUID
        public var pieces: [Piece]
        public struct Piece: Codable, Sendable {
            public var estimated: Bool
            /// Google's encoded polyline, five decimals.
            public var line: String
        }
    }

    public var milebook = Backup.version
    public var exportedAt: Date
    public var sources: [Source]
    public var places: [Place]
    public var visits: [Visit]
    public var trips: [Trip]
    public var journeys: [Journey]
    public var entries: [JournalEntry]
    public var routes: [Route]
    /// Photos you added to trips and the journal, by file name.
    public var photos: [String: Data]
    /// Times of journeys that were deleted, and journeys of trips that were taken apart. Not in the first backups.
    public var deletedTimes: [DateInterval]?
    public var looseJourneys: [UUID]?

    public init(atlas: Atlas, routes: [UUID: [RoutePiece]], photos: [String: Data], at date: Date) {
        exportedAt = date
        sources = atlas.sources
        places = atlas.places.values.sorted { $0.id.uuidString < $1.id.uuidString }
        visits = atlas.visits
        trips = atlas.trips
        journeys = atlas.journeys
        entries = atlas.entries
        self.photos = photos
        self.routes = atlas.journeys.compactMap { j in
            routes[j.id].map { Route(journey: j.id, pieces: $0.map { .init(estimated: $0.isEstimated, line: Polyline.encode($0.points)) }) }
        }
    }

    /// Reads only the number at the top, which every later backup will still have.
    private struct Version: Decodable { var milebook: Int }

    init(json: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601WithFractions
        if let v = try? decoder.decode(Version.self, from: json), v.milebook > Self.version { throw ImportProblem.newerBackup }
        guard let b = try? decoder.decode(Backup.self, from: json) else { throw ImportProblem.unknownFormat }
        self = b
    }

    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601WithFractions
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    public var routePieces: [UUID: [RoutePiece]] {
        Dictionary(routes.map { r in (r.journey, r.pieces.map { RoutePiece(isEstimated: $0.estimated, points: Polyline.decode($0.line)) }) }, uniquingKeysWith: { a, _ in a })
    }

    public static func isLocked(_ data: Data) -> Bool { data.prefix(lockedMark.count) == lockedMark }
}

extension JSONDecoder.DateDecodingStrategy {
    static let iso8601WithFractions = custom { decoder in
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let date = Moment.date(text) else { throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "not a date")) }
        return date
    }
}

extension JSONEncoder.DateEncodingStrategy {
    static let iso8601WithFractions = custom { date, encoder in
        var c = encoder.singleValueContainer()
        try c.encode(date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    }
}

/// The formats other programs read.
public enum Export {
    /// One row per journey, for a spreadsheet.
    public static func csv(_ atlas: Atlas, _ text: DistanceText) -> String {
        func field(_ s: String) -> String { s.contains(where: { ",\"\n".contains($0) }) ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s }
        func number(_ meters: Double) -> String { String(format: "%.2f", meters / text.unit.meters) }
        let unit = text.unit.symbol
        var rows = ["start,end,time zone,from,to,travel mode,recorded \(unit),estimated \(unit),counted,trip"]
        for j in atlas.journeys {
            let style = Date.ISO8601FormatStyle(timeZone: Day.zone(j.timeZone))
            rows.append([j.startedAt.formatted(style), j.endedAt.formatted(style), j.timeZone, atlas.place(j.fromPlaceID)?.name ?? "", atlas.place(j.toPlaceID)?.name ?? "",
                         j.mode.rawValue, number(j.distance.recorded), number(j.distance.estimated),
                         j.counted.total > 0 ? "yes" : "no", atlas.trip(j.tripID)?.name ?? ""].map(field).joined(separator: ","))
        }
        return rows.joined(separator: "\n") + "\n"
    }

    /// Recorded lines only: a GPX file has no way to say that a line is a guess, so guesses are named as such.
    public static func gpx(_ atlas: Atlas, _ routes: [UUID: [RoutePiece]]) -> String {
        func xml(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;") }
        var out = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<gpx version=\"1.1\" creator=\"Milebook\" xmlns=\"http://www.topografix.com/GPX/1/1\">\n"
        for j in atlas.journeys {
            guard let pieces = routes[j.id], !pieces.isEmpty else { continue }
            let walk = RouteWalk(pieces)
            var along = 0.0
            for piece in pieces {
                out += "<trk><name>\(xml(atlas.title(j)))\(piece.isEstimated ? " (estimated)" : "")</name><type>\(j.mode.rawValue)</type><trkseg>\n"
                for (i, p) in piece.points.enumerated() {
                    if i > 0 { along += Geo.quickDistance(piece.points[i - 1], p) }
                    let time = walk.total > 0 ? "<time>\(j.time(at: along / walk.total).formatted(.iso8601))</time>" : ""
                    out += "<trkpt lat=\"\(String(format: "%.5f", p.latitude))\" lon=\"\(String(format: "%.5f", p.longitude))\">\(time)</trkpt>\n"
                }
                out += "</trkseg></trk>\n"
            }
        }
        return out + "</gpx>\n"
    }

    public static func geoJSON(_ atlas: Atlas, _ routes: [UUID: [RoutePiece]]) throws -> Data {
        var features: [[String: Any]] = []
        for j in atlas.journeys {
            for piece in routes[j.id] ?? [] where piece.points.count > 1 {
                features.append([
                    "type": "Feature",
                    "properties": ["name": atlas.title(j), "mode": j.mode.rawValue, "startTime": j.startedAt.formatted(.iso8601), "endTime": j.endedAt.formatted(.iso8601),
                                   "estimated": piece.isEstimated, "counted": j.counted.total > 0],
                    "geometry": ["type": "LineString", "coordinates": piece.points.map { [($0.longitude * 1e5).rounded() / 1e5, ($0.latitude * 1e5).rounded() / 1e5] }],
                ])
            }
        }
        return try JSONSerialization.data(withJSONObject: ["type": "FeatureCollection", "features": features], options: [.sortedKeys])
    }
}

/// Keeps private places out of what you share.
public enum Sharing {
    /// Nothing within this distance of a private place leaves the phone.
    public static let radius = 1600.0

    /// The route without the parts near private places. It ends well before the door, not at it.
    public static func hide(_ route: [RoutePiece], near places: [Coordinate]) -> [RoutePiece] {
        guard !places.isEmpty else { return route }
        var result: [RoutePiece] = []
        for piece in route {
            var part: [Coordinate] = []
            // Long steps between points could jump over the circle, so they are walked in small ones.
            var line: [Coordinate] = []
            for (i, p) in piece.points.enumerated() {
                if i > 0 {
                    let last = piece.points[i - 1], n = min(Int(Geo.quickDistance(last, p) / 400), 400)
                    if n > 1, places.contains(where: { Geo.quickDistance($0, p) < 60_000 }) { for k in 1..<n { line.append(last.between(p, Double(k) / Double(n))) } }
                }
                line.append(p)
            }
            for p in line {
                if places.contains(where: { Geo.quickDistance($0, p) < radius }) {
                    if part.count > 1 { result.append(RoutePiece(isEstimated: piece.isEstimated, points: part)) }
                    part = []
                } else { part.append(p) }
            }
            if part.count > 1 { result.append(RoutePiece(isEstimated: piece.isEstimated, points: part.simplified(5))) }
        }
        return result
    }

    public static func hide(_ stops: [Place], _ privatePlaces: [Coordinate]) -> [Place] {
        stops.filter { s in !s.isPrivate && !privatePlaces.contains { Geo.quickDistance($0, s.coordinate) < radius } }
    }
}
