import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// Reads routes that other apps and devices save: GPX, KML and GeoJSON.
public enum RouteFiles {
    /// - Parameter date: When the route was traveled, for files that don't say.
    static func gpx(_ data: Data, name: String, date: Date?) throws -> RawHistory {
        let reader = GPXReader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        _ = parser.parse() // a file that breaks off still gives what came before
        return try history(lines: reader.lines, places: reader.places, fallbackName: name, date: date)
    }

    static func kml(_ data: Data, name: String, date: Date?) throws -> RawHistory {
        let reader = KMLReader()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = false
        parser.delegate = reader
        _ = parser.parse()
        return try history(lines: reader.lines, places: reader.places, fallbackName: name, date: date)
    }

    static func geoJSON(_ data: Data, name: String, date: Date?) throws -> RawHistory {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ImportProblem.unknownFormat }
        var lines: [Line] = [], places: [Stay] = []
        func add(_ geometry: [String: Any]?, _ properties: [String: Any]) {
            guard let geometry, let type = geometry["type"] as? String else { return }
            let title = (properties["name"] ?? properties["title"]) as? String
            let texts = (properties["coordTimes"] ?? properties["times"] ?? (properties["coordinateProperties"] as? [String: Any])?["times"])
            func time(_ value: Any?) -> Date? {
                (value as? String).flatMap(Moment.date) ?? (value as? Double).flatMap(Moment.date)
            }
            func point(_ value: Any?) -> Coordinate? {
                guard let n = value as? [Any], n.count >= 2, let lon = (n[0] as? NSNumber)?.doubleValue, let lat = (n[1] as? NSNumber)?.doubleValue else { return nil }
                let c = Coordinate(lat, lon)
                return c.isUsable ? c : nil
            }
            func line(_ value: Any?, _ times: [Any]?) {
                let points = (value as? [Any] ?? []).enumerated().compactMap { i, p in
                    point(p).map { Line.Point(coordinate: $0, time: times.flatMap { i < $0.count ? time($0[i]) : nil }) }
                }
                let ends = ["startTime", "start", "begin", "time", "timestamp"].lazy.compactMap { time(properties[$0]) }.first
                let last = ["endTime", "end", "stop"].lazy.compactMap { time(properties[$0]) }.first
                if points.count > 1 { lines.append(Line(name: title, points: points, start: ends, end: last)) }
            }
            switch type {
            case "LineString": line(geometry["coordinates"], texts as? [Any])
            case "MultiLineString":
                for (i, part) in (geometry["coordinates"] as? [Any] ?? []).enumerated() {
                    line(part, (texts as? [Any]).flatMap { i < $0.count ? $0[i] as? [Any] : nil })
                }
            case "Point":
                if let c = point(geometry["coordinates"]) {
                    places.append(Stay(name: title, coordinate: c, time: ["time", "timestamp", "date", "startTime"].lazy.compactMap { time(properties[$0]) }.first))
                }
            case "GeometryCollection": for g in geometry["geometries"] as? [[String: Any]] ?? [] { add(g, properties) }
            default: break
            }
        }
        switch root["type"] as? String {
        case "FeatureCollection":
            for f in root["features"] as? [[String: Any]] ?? [] { add(f["geometry"] as? [String: Any], f["properties"] as? [String: Any] ?? [:]) }
        case "Feature": add(root["geometry"] as? [String: Any], root["properties"] as? [String: Any] ?? [:])
        case .some: add(root, [:])
        case nil: throw ImportProblem.unknownFormat
        }
        return try history(lines: lines, places: places, fallbackName: name, date: date)
    }

    // MARK: From lines to journeys

    struct Line {
        struct Point { var coordinate: Coordinate, time: Date?, altitude: Double? = nil }
        var name: String?
        var points: [Point]
        var start: Date?, end: Date?
    }

    struct Stay {
        var name: String?
        var coordinate: Coordinate
        var time: Date?
    }

    private static func history(lines: [Line], places: [Stay], fallbackName: String, date: Date?) throws -> RawHistory {
        var h = RawHistory()
        h.isRouteFile = true
        guard !lines.isEmpty || !places.isEmpty else { throw ImportProblem.empty }
        var next = date
        for line in lines where line.points.count > 1 {
            var path = line.points.compactMap { p in p.time.map { Sample($0, p.coordinate, altitude: p.altitude) } }
            if path.count < max(2, line.points.count / 2) {
                // No times inside the line: spread it over the time given for the whole, or over a day the person chose.
                guard let start = line.start ?? next else { throw ImportProblem.needsDate }
                let meters = Geo.length(of: line.points.map(\.coordinate))
                let end = line.end ?? start.addingTimeInterval(max(meters / 20, 60)) // about 45 miles an hour
                let step = end.timeIntervalSince(start) / Double(line.points.count - 1)
                path = line.points.enumerated().map { Sample(start.addingTimeInterval(Double($0.offset) * step), $0.element.coordinate) }
                next = end.addingTimeInterval(600)
            }
            path.sort { $0.time < $1.time }
            let hasOwnTimes = line.points.contains { $0.time != nil }
            let guess = hasOwnTimes ? ModeGuess(path) : ModeGuess(mode: .unknown, isSure: false)
            h.movements.append(RawMovement(start: path[0].time, end: path[path.count - 1].time, from: path[0].coordinate, to: path[path.count - 1].coordinate,
                                           mode: guess.mode, isModeSure: guess.isSure, path: path, name: line.name))
        }
        for p in places {
            guard let time = p.time ?? (lines.isEmpty ? date : nil) else { continue }
            h.visits.append(RawVisit(start: time, end: time, coordinate: p.coordinate, name: p.name))
        }
        if h.isEmpty { throw date == nil && !places.isEmpty ? ImportProblem.needsDate : ImportProblem.empty }
        return h
    }
}

private final class GPXReader: NSObject, XMLParserDelegate {
    var lines: [RouteFiles.Line] = []
    var places: [RouteFiles.Stay] = []
    private var points: [RouteFiles.Line.Point] = []
    private var point: RouteFiles.Line.Point?
    private var trackName: String?, pointName: String?
    private var text = "", isPlace = false

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        text = ""
        switch local(name) {
        case "trk", "rte": (points, trackName) = ([], nil)
        case "trkseg": points = []
        case "trkpt", "rtept", "wpt":
            isPlace = local(name) == "wpt"
            pointName = nil
            if let a = attributes["lat"].flatMap(Double.init), let b = attributes["lon"].flatMap(Double.init), Coordinate(a, b).isUsable {
                point = .init(coordinate: Coordinate(a, b), time: nil)
            }
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch local(name) {
        case "time": point?.time = Moment.date(value)
        case "ele": point?.altitude = Double(value)
        case "name": if point != nil { pointName = value } else { trackName = value }
        case "wpt":
            if let point { places.append(.init(name: pointName, coordinate: point.coordinate, time: point.time)) }
            point = nil
        case "trkpt", "rtept":
            if let point { points.append(point) }
            point = nil
        case "trkseg", "rte":
            if points.count > 1 { lines.append(.init(name: trackName, points: points)) }
            points = []
        default: break
        }
        text = ""
    }
}

private final class KMLReader: NSObject, XMLParserDelegate {
    var lines: [RouteFiles.Line] = []
    var places: [RouteFiles.Stay] = []
    private var text = ""
    private var name: String?, start: Date?, end: Date?
    private var track: [Coordinate] = [], times: [Date] = []
    private var found: [(isLine: Bool, points: [Coordinate])] = []
    private var isInsidePlacemark = false, geometry = ""

    func parser(_ parser: XMLParser, didStartElement element: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        text = ""
        switch local(element) {
        case "Placemark": (name, start, end, found, track, times, isInsidePlacemark) = (nil, nil, nil, [], [], [], true)
        case "Point", "LineString", "Track", "LinearRing": geometry = local(element)
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement element: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        text = ""
        guard isInsidePlacemark else { return }
        switch local(element) {
        case "name": name = value
        case "begin": start = Moment.date(value)
        case "end": end = Moment.date(value)
        case "when": if geometry == "Track" { Moment.date(value).map { times.append($0) } } else { start = Moment.date(value) }
        case "coord":
            let n = value.split(separator: " ").compactMap { Double($0) }
            if n.count >= 2 { track.append(Coordinate(n[1], n[0])) }
        case "coordinates":
            let points = value.split(whereSeparator: \.isWhitespace).compactMap { part -> Coordinate? in
                let n = part.split(separator: ",").compactMap { Double($0) }
                guard n.count >= 2, Coordinate(n[1], n[0]).isUsable else { return nil }
                return Coordinate(n[1], n[0])
            }
            if geometry != "LinearRing" { found.append((geometry == "LineString", points)) }
        case "Track":
            if track.count > 1 {
                lines.append(.init(name: name, points: track.enumerated().map { .init(coordinate: $0.element, time: $0.offset < times.count ? times[$0.offset] : nil) }))
            }
            (track, times) = ([], [])
        case "Placemark":
            for (isLine, points) in found {
                if isLine, points.count > 1 {
                    lines.append(.init(name: name, points: points.map { .init(coordinate: $0, time: nil) }, start: start, end: end))
                } else if let c = points.first {
                    places.append(.init(name: name, coordinate: c, time: start))
                }
            }
            isInsidePlacemark = false
        default: break
        }
    }
}

/// "gx:Track" and "Track" are the same thing.
private func local(_ name: String) -> String { name.split(separator: ":").last.map(String.init) ?? name }
