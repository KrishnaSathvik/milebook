import Foundation
import MilebookCore

/// An invented life, written in the formats Google uses. It knows what really happened, so a test can tell
/// whether the import got it right. The same seed always gives the same life.
public struct MadeUpHistory: Sendable {
    public struct Stay: Sendable { public var start: Date, end: Date, at: Coordinate, reference: String, isHome = false, isWork = false }
    public struct Move: Sendable {
        public var start: Date, end: Date, path: [Sample], mode: TravelMode
        /// The distance really traveled, in meters.
        public var truth: Double
        /// What the file claims.
        public var claimed: Double
        public var isBroken = false
    }

    public private(set) var stays: [Stay] = []
    public private(set) var moves: [Move] = []
    private var random: Seeded
    /// One broken record in this many movements.
    private let mistakes: Int

    public init(days: Int, from: Day = Day(year: 2024, month: 1, day: 8), seed: UInt64 = 1, mistakes: Int = 40, everyMinutes: Double = 4) {
        random = Seeded(state: seed)
        self.mistakes = mistakes
        let denver = Coordinate(39.7050, -104.9400), work = Coordinate(39.7480, -104.9960)
        let away: [(String, Coordinate, TravelMode)] = [
            ("aspen", Coordinate(39.1911, -106.8175), .car), ("moab", Coordinate(38.5733, -109.5498), .car),
            ("seattle", Coordinate(47.6062, -122.3321), .plane), ("tokyo", Coordinate(35.6812, 139.7671), .plane), ("santafe", Coordinate(35.6870, -105.9378), .car),
        ]
        var day = from, here = (at: denver, name: "home")
        var since = day.start(in: "America/Denver")
        let last = from + days
        func clock(_ hour: Double) -> Date { day.start(in: "America/Denver").addingTimeInterval(hour * 3600) }
        func close(_ at: Date) { stays.append(Stay(start: since, end: at, at: here.at, reference: here.name, isHome: here.name == "home", isWork: here.name == "work")) }
        while day < last {
            let trip = day.number % 45 == 20
            if trip {
                let (name, place, mode) = away[Int(random.next() % UInt64(away.count))]
                var leave = clock(8 + random.unit() * 2)
                close(leave)
                since = go(here.at, place, mode, leave, everyMinutes)
                here = (place, name)
                let nights = 2 + Int(random.next() % 4)
                for _ in 0..<nights {
                    day = day + 1
                    let walk = since < clock(18) ? clock(18.5) : since.addingTimeInterval(7200)
                    close(walk)
                    let corner = Coordinate(place.latitude + 0.012, place.longitude + 0.009)
                    since = go(here.at, corner, .walk, walk, everyMinutes)
                    here = (corner, name + "-dinner")
                    let back = since.addingTimeInterval(4200)
                    close(back)
                    since = go(corner, place, .walk, back, everyMinutes)
                    here = (place, name)
                }
                day = day + 1
                leave = max(clock(10 + random.unit() * 3), since.addingTimeInterval(3600))
                close(leave)
                since = go(place, denver, mode, leave, everyMinutes)
                here = (denver, "home")
                day = max(day, Day(since, in: "America/Denver")) + 1
                continue
            }
            if (1...5).contains(day.weekday) {
                let out = clock(7.6 + random.unit() * 0.6)
                close(out)
                since = go(here.at, work, .car, out, everyMinutes)
                here = (work, "work")
                let lunch = clock(12 + random.unit() * 0.5)
                close(lunch)
                let cafe = Coordinate(39.7527, -104.9990)
                since = go(work, cafe, .walk, lunch, everyMinutes)
                here = (cafe, "cafe")
                let back = since.addingTimeInterval(2700)
                close(back)
                since = go(cafe, work, .walk, back, everyMinutes)
                here = (work, "work")
                let home = clock(17 + random.unit())
                close(home)
                since = go(work, denver, .car, home, everyMinutes)
                here = (denver, "home")
            } else if day.weekday == 6 {
                let out = clock(10 + random.unit())
                close(out)
                let shop = Coordinate(39.6550 + random.unit() * 0.02, -104.8850)
                since = go(denver, shop, .car, out, everyMinutes)
                here = (shop, "shop\(Int(shop.latitude * 1e5))")
                let back = since.addingTimeInterval(5400)
                close(back)
                since = go(shop, denver, .car, back, everyMinutes)
                here = (denver, "home")
            }
            day = day + 1
        }
        close(max(since.addingTimeInterval(3600), day.start(in: "America/Denver")))
    }

    /// One movement with a bent way, as roads are, and samples along it.
    private mutating func go(_ a: Coordinate, _ b: Coordinate, _ mode: TravelMode, _ start: Date, _ everyMinutes: Double) -> Date {
        let speed: Double = switch mode { case .plane: 230; case .walk: 1.35; default: Geo.distance(a, b) > 50_000 ? 26 : 11 }
        var way: [Coordinate] = []
        if mode == .plane { way = Geo.shortestPath(a, b, steps: 80) } else {
            let bend = 0.12 * (random.unit() - 0.5)
            for i in 0...200 {
                let t = Double(i) / 200, off = sin(t * .pi) * bend + sin(t * .pi * 6) * 0.012
                way.append(Coordinate(a.latitude + (b.latitude - a.latitude) * t + (b.longitude - a.longitude) * off,
                                      a.longitude + (b.longitude - a.longitude) * t - (b.latitude - a.latitude) * off))
            }
        }
        let meters = Geo.length(of: way), seconds = max(meters / speed, 120)
        var path: [Sample] = [], walked = 0.0, next = 0.0
        let gap = max(meters / max(seconds / 60 / everyMinutes, 3), 1)
        for (i, p) in way.enumerated() {
            if i > 0 { walked += Geo.distance(way[i - 1], p) }
            if walked >= next || i == way.count - 1 {
                path.append(Sample(start.addingTimeInterval(seconds * walked / meters), p))
                next = walked + gap
            }
        }
        // A flight has no signal between the airports.
        if mode == .plane { path = [path[0], path[path.count - 1]] }
        var move = Move(start: start, end: start.addingTimeInterval(seconds), path: path, mode: mode, truth: meters, claimed: meters * (0.97 + random.unit() * 0.05))
        if mistakes > 0, moves.count % mistakes == mistakes - 1, path.count > 3, mode == .car {
            // The mistake from the design: one location jumps to Kansas City and back.
            let i = path.count / 2, kansas = Coordinate(39.0997, -94.5786)
            move.claimed += Geo.distance(path[i - 1].coordinate, kansas) + Geo.distance(kansas, path[i + 1].coordinate)
            move.path[i].coordinate = kansas
            move.isBroken = true
        }
        moves.append(move)
        return move.end
    }

    // MARK: Files

    private func iso(_ d: Date, zone: String = "-07:00", offset: Double = -7 * 3600) -> String {
        let local = Day(number: Int(((d.timeIntervalSince1970 + offset) / 86_400).rounded(.down))), p = local.parts
        let s = d.timeIntervalSince1970 + offset - Double(local.number) * 86_400
        func two(_ v: Int) -> String { v < 10 ? "0\(v)" : "\(v)" }
        let ms = Int((s - s.rounded(.down)) * 1000)
        return "\(p.year)-\(two(p.month))-\(two(p.day))T\(two(Int(s) / 3600)):\(two(Int(s) / 60 % 60)):\(two(Int(s) % 60)).\(String(1000 + ms).dropFirst())\(zone)"
    }

    private func n(_ v: Double, _ digits: Int) -> String { String(format: "%.\(digits)f", v) }

    /// The file an iPhone exports: numbers as text, "geo:" coordinates, and the paths all at the end, in blocks of two hours.
    public func iPhoneFile() -> Data {
        func geo(_ c: Coordinate) -> String { "\"geo:\(n(c.latitude, 6)),\(n(c.longitude, 6))\"" }
        let modes: [TravelMode: String] = [.car: "in passenger vehicle", .walk: "walking", .plane: "flying"]
        var rows: [String] = []
        for (s, m) in pairs {
            if let s {
                rows.append("""
                {"endTime":"\(iso(s.end))","startTime":"\(iso(s.start))","visit":{"hierarchyLevel":"0","topCandidate":{"probability":"0.812000","semanticType":"\(s.isHome ? "Home" : s.isWork ? "Work" : "Unknown")","placeID":"\(s.reference)","placeLocation":\(geo(s.at))},"probability":"0.940000"}}
                """)
            }
            if let m {
                rows.append("""
                {"endTime":"\(iso(m.end))","startTime":"\(iso(m.start))","activity":{"probability":"0.700000","end":\(geo(m.path.last!.coordinate)),"topCandidate":{"type":"\(modes[m.mode]!)","probability":"0.830000"},"distanceMeters":"\(n(m.claimed, 6))","start":\(geo(m.path[0].coordinate))}}
                """)
            }
        }
        for (start, points) in blocks {
            let list = points.map { "{\"point\":\(geo($0.coordinate)),\"durationMinutesOffsetFromStartTime\":\"\(Int(($0.time.timeIntervalSince(start) / 60).rounded()))\"}" }
            rows.append("{\"endTime\":\"\(iso(start.addingTimeInterval(7200), zone: "Z", offset: 0))\",\"startTime\":\"\(iso(start, zone: "Z", offset: 0))\",\"timelinePath\":[\(list.joined(separator: ","))]}")
        }
        return Data(("[\n" + rows.joined(separator: ",\n") + "\n]").utf8)
    }

    /// The file an Android phone exports: real numbers, degree signs, and a time on every point.
    public func androidFile() -> Data {
        func geo(_ c: Coordinate) -> String { "\"\(n(c.latitude, 7))°, \(n(c.longitude, 7))°\"" }
        let modes: [TravelMode: String] = [.car: "IN_PASSENGER_VEHICLE", .walk: "WALKING", .plane: "FLYING"]
        var rows: [String] = []
        for (start, points) in blocks {
            let list = points.map { "{\"point\":\(geo($0.coordinate)),\"time\":\"\(iso($0.time))\"}" }
            rows.append("{\"startTime\":\"\(iso(start))\",\"endTime\":\"\(iso(start.addingTimeInterval(7200)))\",\"timelinePath\":[\(list.joined(separator: ","))]}")
        }
        for (s, m) in pairs {
            if let s {
                rows.append("""
                {"startTime":"\(iso(s.start))","endTime":"\(iso(s.end))","startTimeTimezoneUtcOffsetMinutes":-420,"endTimeTimezoneUtcOffsetMinutes":-420,"visit":{"hierarchyLevel":0,"probability":0.94,"topCandidate":{"placeId":"\(s.reference)","semanticType":"\(s.isHome ? "HOME" : s.isWork ? "INFERRED_WORK" : "UNKNOWN")","probability":0.81,"placeLocation":{"latLng":\(geo(s.at))}}}}
                """)
            }
            if let m {
                rows.append("""
                {"startTime":"\(iso(m.start))","endTime":"\(iso(m.end))","activity":{"start":{"latLng":\(geo(m.path[0].coordinate))},"end":{"latLng":\(geo(m.path.last!.coordinate))},"distanceMeters":\(n(m.claimed, 4)),"probability":0.7,"topCandidate":{"type":"\(modes[m.mode]!)","probability":0.83}}}
                """)
            }
        }
        rows.append("{\"startTime\":\"\(iso(stays[0].start))\",\"endTime\":\"\(iso(stays[0].end))\",\"timelineMemory\":{\"trip\":{\"distanceFromOriginKms\":120,\"destinations\":[{\"identifier\":{\"placeId\":\"x\"}}]}}}")
        return Data(("{\"semanticSegments\":[\n" + rows.joined(separator: ",\n") + "\n],\"rawSignals\":[{\"position\":{\"LatLng\":\"39.7°, -104.9°\",\"accuracyMeters\":13}}],\"userLocationProfile\":{\"frequentPlaces\":[]}}").utf8)
    }

    /// One of Google Takeout's monthly files: whole numbers seven places to the left, waypoints without times.
    public func monthlyFile(oldTimes: Bool = false) -> Data {
        func e7(_ v: Double) -> String { String(Int((v * 1e7).rounded())) }
        func span(_ a: Date, _ b: Date) -> String {
            oldTimes ? "{\"startTimestampMs\":\"\(Int(a.timeIntervalSince1970 * 1000))\",\"endTimestampMs\":\"\(Int(b.timeIntervalSince1970 * 1000))\"}"
                : "{\"startTimestamp\":\"\(iso(a, zone: "Z", offset: 0))\",\"endTimestamp\":\"\(iso(b, zone: "Z", offset: 0))\"}"
        }
        let modes: [TravelMode: String] = [.car: "IN_PASSENGER_VEHICLE", .walk: "WALKING", .plane: "FLYING"]
        var rows: [String] = []
        for (s, m) in pairs {
            if let s {
                rows.append("{\"placeVisit\":{\"location\":{\"latitudeE7\":\(e7(s.at.latitude)),\"longitudeE7\":\(e7(s.at.longitude)),\"placeId\":\"\(s.reference)\",\"name\":\"The \(s.reference)\",\"semanticType\":\"\(s.isHome ? "TYPE_HOME" : s.isWork ? "TYPE_WORK" : "TYPE_UNKNOWN")\"},\"duration\":\(span(s.start, s.end)),\"placeConfidence\":\"HIGH_CONFIDENCE\"}}")
            }
            if let m {
                let a = m.path[0].coordinate, b = m.path.last!.coordinate
                let raw = m.path.dropFirst().dropLast().map { "{\"latE7\":\(e7($0.coordinate.latitude)),\"lngE7\":\(e7($0.coordinate.longitude)),\"accuracyMeters\":12,\"timestamp\":\"\(iso($0.time, zone: "Z", offset: 0))\"}" }
                rows.append("{\"activitySegment\":{\"startLocation\":{\"latitudeE7\":\(e7(a.latitude)),\"longitudeE7\":\(e7(a.longitude))},\"endLocation\":{\"latitudeE7\":\(e7(b.latitude)),\"longitudeE7\":\(e7(b.longitude))},\"duration\":\(span(m.start, m.end)),\"distance\":\(Int(m.claimed)),\"activityType\":\"\(modes[m.mode]!)\",\"confidence\":\"HIGH\",\"activities\":[{\"activityType\":\"WALKING\",\"probability\":0.0}],\"simplifiedRawPath\":{\"points\":[\(raw.joined(separator: ","))]}}}")
            }
        }
        return Data(("{\"timelineObjects\":[" + rows.joined(separator: ",\n") + "]}").utf8)
    }

    /// Records.json: nothing but samples, one every few minutes, also while standing still.
    public func recordsFile(oldTimes: Bool = false) -> Data {
        var random = Seeded(state: 99)
        var samples = moves.flatMap(\.path)
        for s in stays {
            var t = s.start.addingTimeInterval(60)
            while t < s.end.addingTimeInterval(-30) {
                samples.append(Sample(t, Coordinate(s.at.latitude + (random.unit() - 0.5) * 0.0006, s.at.longitude + (random.unit() - 0.5) * 0.0006)))
                t += 1500
            }
        }
        samples.sort { $0.time < $1.time }
        let rows = samples.map { s in
            let time = oldTimes ? "\"timestampMs\":\"\(Int(s.time.timeIntervalSince1970 * 1000))\"" : "\"timestamp\":\"\(iso(s.time, zone: "Z", offset: 0))\""
            return "{\"latitudeE7\":\(Int((s.coordinate.latitude * 1e7).rounded())),\"longitudeE7\":\(Int((s.coordinate.longitude * 1e7).rounded())),\"accuracy\":14,\(time),\"source\":\"WIFI\",\"deviceTag\":-123,\"activity\":[{\"timestampMs\":\"1\",\"activity\":[{\"type\":\"STILL\",\"confidence\":60}]}]}"
        }
        return Data(("{\"locations\":[" + rows.joined(separator: ",") + "]}").utf8)
    }

    private var pairs: [(Stay?, Move?)] {
        (0..<max(stays.count, moves.count)).map { (stays.indices.contains($0) ? stays[$0] : nil, moves.indices.contains($0) ? moves[$0] : nil) }
    }

    /// Samples in blocks of two hours, the way the phone files hold them.
    private var blocks: [(Date, [Sample])] {
        let all = Dictionary(grouping: moves.flatMap(\.path)) { Int(($0.time.timeIntervalSince1970 / 7200).rounded(.down)) }
        return all.keys.sorted().map { (Date(timeIntervalSince1970: Double($0) * 7200), all[$0]!.sorted { $0.time < $1.time }) }
    }
}

/// Random numbers that come out the same every time (SplitMix64).
struct Seeded: Sendable {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
