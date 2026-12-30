import Foundation

/// Reads Google Maps Timeline in the four forms people have it:
/// - the file an iPhone exports (an array, "geo:" coordinates),
/// - the file an Android phone exports ("semanticSegments"),
/// - Google Takeout's monthly files ("timelineObjects"),
/// - Google Takeout's Records.json ("locations", bare samples).
public enum GoogleTimeline {
    enum Format: Equatable { case iPhone, android, monthly, records }

    static func format(of pieces: JSONPieces) throws -> Format? {
        guard let outline = pieces.outline() else { return nil }
        if outline.root == .array {
            // An array of anything else is not a Timeline.
            struct Probe: Decodable { var startTime: String?; var endTime: String? }
            struct Done: Error {}
            var isTimeline = false, looked = 0
            try? pieces.forEach(under: nil) { piece, _ in
                looked += 1
                if (try? JSONDecoder().decode(Probe.self, from: piece))?.startTime != nil { isTimeline = true; throw Done() }
                if looked > 20 { throw Done() }
            }
            return isTimeline ? .iPhone : nil
        }
        if outline.keys.contains("semanticSegments") { return .android }
        if outline.keys.contains("timelineObjects") { return .monthly }
        if outline.keys.contains("locations") { return .records }
        if outline.keys.contains("createdTime") || outline.keys.contains("deviceSettings") || outline.keys.contains("rawSignals") {
            throw ImportProblem.noTravels // Settings.json out of the same export
        }
        return nil
    }

    static func read(_ pieces: JSONPieces, _ format: Format, progress: (Double) -> Void) -> RawHistory {
        var history = RawHistory()
        let decoder = JSONDecoder()
        func each<T: Decodable>(_ key: String?, _ type: T.Type, _ use: (T, inout RawHistory) -> Bool) {
            var count = 0
            pieces.forEach(under: key) { piece, share in
                guard !Task.isCancelled else { return }
                count += 1
                if count % 500 == 0 { progress(share) }
                guard let record = try? decoder.decode(T.self, from: piece), use(record, &history) else { history.unreadable += 1; return }
            }
        }
        switch format {
        case .iPhone: each(nil, PhoneSegment.self, phone)
        case .android:
            each("semanticSegments", PhoneSegment.self, phone)
        case .monthly: each("timelineObjects", MonthlyObject.self, monthly)
        case .records: each("locations", Record.self, record)
        }
        progress(1)
        return history
    }

    // MARK: The two files a phone exports

    /// Coordinates are text on an iPhone and an object with text on Android.
    struct Spot: Decodable {
        var coordinate: Coordinate?
        private enum Keys: String, CodingKey { case latLng, LatLng }

        init(from decoder: Decoder) throws {
            if let text = try? decoder.singleValueContainer().decode(String.self) { coordinate = Coordinate(google: text); return }
            let c = try decoder.container(keyedBy: Keys.self)
            let text = try c.decodeIfPresent(String.self, forKey: .latLng) ?? c.decodeIfPresent(String.self, forKey: .LatLng)
            coordinate = text.flatMap { Coordinate(google: $0) }
        }
    }

    struct PhoneSegment: Decodable {
        struct Visit: Decodable {
            struct Candidate: Decodable {
                var placeID: String?, placeId: String?, semanticType: String?, placeLocation: Spot?
            }
            var hierarchyLevel: Loose?
            var topCandidate: Candidate?
        }
        struct Activity: Decodable {
            struct Candidate: Decodable { var type: String?, probability: Loose? }
            var start: Spot?, end: Spot?, distanceMeters: Loose?, topCandidate: Candidate?
        }
        struct Point: Decodable { var point: Spot?, time: String?, durationMinutesOffsetFromStartTime: Loose? }
        struct Empty: Decodable {}

        var startTime: String?, endTime: String?
        var visit: Visit?, activity: Activity?, timelinePath: [Point]?
        /// Google's own guess at trips. Milebook makes its own.
        var timelineMemory: Empty?
    }

    private static func phone(_ s: PhoneSegment, _ h: inout RawHistory) -> Bool {
        guard let start = s.startTime.flatMap(Moment.date), let end = s.endTime.flatMap(Moment.date), end >= start else { return false }
        if let visit = s.visit {
            // A shop inside a mall is listed under the mall, and counts as the same visit.
            if (visit.hierarchyLevel?.value ?? 0) > 0 { return true }
            guard let c = visit.topCandidate, let at = c.placeLocation?.coordinate else { return false }
            let kind = (c.semanticType ?? "").lowercased()
            h.visits.append(RawVisit(start: start, end: end, coordinate: at, reference: c.placeID ?? c.placeId,
                                     isHome: kind.contains("home"), isWork: kind.contains("work")))
            return true
        }
        if let activity = s.activity {
            let (mode, sure) = mode(activity.topCandidate?.type, activity.topCandidate?.probability?.value)
            guard activity.start?.coordinate != nil || activity.end?.coordinate != nil else { return false }
            h.movements.append(RawMovement(start: start, end: end, from: activity.start?.coordinate, to: activity.end?.coordinate,
                                           mode: mode, isModeSure: sure, meters: activity.distanceMeters?.value))
            return true
        }
        if let path = s.timelinePath {
            for p in path {
                guard let at = p.point?.coordinate else { continue }
                let time = p.time.flatMap(Moment.date) ?? p.durationMinutesOffsetFromStartTime.map { start.addingTimeInterval($0.value * 60) }
                if let time { h.samples.append(Sample(time, at)) }
            }
            return true
        }
        return s.timelineMemory != nil
    }

    // MARK: Monthly files

    struct MonthlyObject: Decodable {
        struct Location: Decodable {
            var latitudeE7: Loose?, longitudeE7: Loose?, placeId: String?, name: String?, address: String?, semanticType: String?
            var coordinate: Coordinate? { Coordinate(e7: latitudeE7, longitudeE7) }
        }
        struct Duration: Decodable {
            var startTimestamp: String?, endTimestamp: String?, startTimestampMs: String?, endTimestampMs: String?
            var dates: (Date, Date)? {
                guard let a = (startTimestamp ?? startTimestampMs).flatMap(Moment.date), let b = (endTimestamp ?? endTimestampMs).flatMap(Moment.date),
                      b >= a else { return nil }
                return (a, b)
            }
        }
        struct Waypoint: Decodable {
            var latE7: Loose?, lngE7: Loose?, timestamp: String?, timestampMs: String?
            var coordinate: Coordinate? { Coordinate(e7: latE7, lngE7) }
        }
        struct Path: Decodable { var points: [Waypoint]?, waypoints: [Waypoint]? }
        struct Segment: Decodable {
            var startLocation: Location?, endLocation: Location?, duration: Duration?, distance: Loose?
            var activityType: String?, confidence: String?, waypointPath: Path?, simplifiedRawPath: Path?
        }
        struct PlaceVisit: Decodable { var location: Location?, otherCandidateLocations: [Location]?, duration: Duration? }

        var activitySegment: Segment?, placeVisit: PlaceVisit?
    }

    private static func monthly(_ o: MonthlyObject, _ h: inout RawHistory) -> Bool {
        if let v = o.placeVisit {
            guard let (start, end) = v.duration?.dates,
                  let l = [v.location].compactMap({ $0 }).first(where: { $0.coordinate != nil }) ?? v.otherCandidateLocations?.first(where: { $0.coordinate != nil })
            else { return false }
            let kind = (l.semanticType ?? "").uppercased()
            h.visits.append(RawVisit(start: start, end: end, coordinate: l.coordinate!, reference: l.placeId, name: l.name,
                                     isHome: kind.contains("HOME"), isWork: kind.contains("WORK")))
            return true
        }
        guard let s = o.activitySegment, let (start, end) = s.duration?.dates else { return false }
        var path = (s.simplifiedRawPath?.points ?? []).compactMap { p -> Sample? in
            guard let c = p.coordinate, let t = (p.timestamp ?? p.timestampMs).flatMap(Moment.date) else { return nil }
            return Sample(t, c)
        }
        let ways = (s.waypointPath?.waypoints ?? []).compactMap(\.coordinate)
        if path.count < 2, ways.count > 1 {
            // These have no times, so they are spread evenly over the journey.
            let step = end.timeIntervalSince(start) / Double(ways.count - 1)
            path = ways.enumerated().map { Sample(start.addingTimeInterval(Double($0.offset) * step), $0.element) }
        }
        let from = s.startLocation?.coordinate ?? path.first?.coordinate, to = s.endLocation?.coordinate ?? path.last?.coordinate
        guard from != nil || to != nil else { return false }
        let (mode, sure) = mode(s.activityType, s.confidence == "LOW" ? 0.2 : nil)
        h.movements.append(RawMovement(start: start, end: end, from: from, to: to, mode: mode, isModeSure: sure, meters: s.distance?.value, path: path))
        return true
    }

    // MARK: Records.json

    struct Record: Decodable {
        var latitudeE7: Loose?, longitudeE7: Loose?, accuracy: Loose?, altitude: Loose?, timestamp: String?, timestampMs: String?
    }

    private static func record(_ r: Record, _ h: inout RawHistory) -> Bool {
        guard let c = Coordinate(e7: r.latitudeE7, r.longitudeE7), let t = (r.timestamp ?? r.timestampMs).flatMap(Moment.date) else { return false }
        // A guess from a phone mast can be kilometers off and only adds noise.
        if let accuracy = r.accuracy?.value, accuracy > 500 { return true }
        h.samples.append(Sample(t, c, accuracy: r.accuracy?.value, altitude: r.altitude?.value))
        return true
    }

    // MARK: Ways of traveling

    /// "in passenger vehicle", "IN_PASSENGER_VEHICLE" and "DRIVE" are all a car.
    static func mode(_ name: String?, _ probability: Double?) -> (TravelMode, Bool) {
        let n = (name ?? "").uppercased().replacingOccurrences(of: " ", with: "_")
        let mode: TravelMode = switch n {
        case "FLYING", "IN_FLIGHT": .plane
        case "IN_PASSENGER_VEHICLE", "IN_VEHICLE", "IN_ROAD_VEHICLE", "IN_FOUR_WHEELER_VEHICLE", "IN_CAR", "IN_TAXI", "DRIVE", "DRIVING": .car
        case "MOTORCYCLING", "IN_TWO_WHEELER_VEHICLE": .motorcycle
        case "IN_BUS": .bus
        case "IN_TRAIN", "IN_RAIL_VEHICLE", "IN_FUNICULAR", "IN_CABLECAR": .train
        case "IN_SUBWAY", "IN_TRAM": .subway
        case "WALKING", "ON_FOOT", "WALK", "HIKING", "WALKING_NORDIC": .walk
        case "RUNNING", "RUN": .run
        case "CYCLING", "ON_BICYCLE", "CYCLE", "BIKING": .bike
        case "IN_FERRY", "BOATING", "SAILING", "KAYAKING", "ROWING", "KITESURFING", "SURFING": .boat
        case "", "UNKNOWN", "UNKNOWN_ACTIVITY_TYPE", "STILL", "TILTING", "EXITING_VEHICLE": .unknown
        default: .other
        }
        return (mode, mode != .unknown && (probability ?? 1) >= 0.5 || (probability == 0 && mode != .unknown))
    }
}
