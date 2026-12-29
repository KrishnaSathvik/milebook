import Foundation

/// The heights along a route, for the chart under the map.
public struct ElevationProfile: Hashable, Codable, Sendable {
    /// Meters above the sea, evenly spread over the whole route.
    public var heights: [Double]
    /// Meters climbed and gone down, in total.
    public var ascent: Double
    public var descent: Double

    public static let chartPoints = 160

    /// Where to ask for a height: points at even steps along the route.
    public static func places(on route: [RoutePiece]) -> [Coordinate] {
        let line = route.flatMap(\.points)
        let meters = Geo.length(of: line)
        guard line.count > 1, meters > 500 else { return [] }
        // A step of 200 meters catches every real climb and few of the errors of the map.
        return line.evenly(count: min(max(Int(meters / 200), chartPoints), 1500))
    }

    /// - Parameter samples: One height for each of `places`.
    public init?(samples: [Double]) {
        guard samples.count >= 2 else { return nil }
        // The road is smoother than the mountain it is cut into, so the heights are evened out a little.
        let n = samples.count
        let smooth = (0..<n).map { i -> Double in
            let from = max(i - 3, 0), to = min(i + 3, n - 1)
            return samples[from...to].reduce(0, +) / Double(to - from + 1)
        }
        var (up, down) = (0.0, 0.0)
        // Only turns of more than ten meters count as going up or down.
        var turn = smooth[0]
        for h in smooth {
            if h - turn > 10 { up += h - turn; turn = h } else if turn - h > 10 { down += turn - h; turn = h }
        }
        (ascent, descent) = (up, down)
        let points = min(Self.chartPoints, n)
        heights = (0..<points).map { smooth[Int((Double($0) / Double(points - 1) * Double(n - 1)).rounded())] }
    }

    public var lowest: Double { heights.min() ?? 0 }
    public var highest: Double { heights.max() ?? 0 }
    /// How far along the highest point is, from 0 to 1.
    public var highestAt: Double { Double(heights.firstIndex(of: highest) ?? 0) / Double(max(heights.count - 1, 1)) }

    /// Height at a share of the way, from 0 to 1.
    public func height(at share: Double) -> Double {
        let x = min(max(share, 0), 1) * Double(heights.count - 1), i = min(Int(x), heights.count - 2)
        return heights[i] + (heights[i + 1] - heights[i]) * (x - Double(i))
    }

    /// The part of the profile between two shares of the way.
    public func part(from: Double, to: Double) -> ElevationProfile? {
        let n = 80
        return ElevationProfile(samples: (0...n).map { height(at: from + (to - from) * Double($0) / Double(n)) })
    }
}

extension Array where Element == Coordinate {
    /// `count` points at even steps along the line.
    public func evenly(count: Int) -> [Coordinate] {
        guard self.count > 1, count > 1 else { return self }
        let steps = zip(self, dropFirst()).map { Geo.quickDistance($0, $1) }
        let step = steps.reduce(0, +) / Double(count - 1)
        guard step > 0 else { return self }
        var result = [self[0]], next = step, walked = 0.0
        for (i, length) in steps.enumerated() {
            while next <= walked + length, result.count < count - 1 {
                let t = length > 0 ? (next - walked) / length : 0
                result.append(self[i].between(self[i + 1], t))
                next += step
            }
            walked += length
        }
        result.append(self[self.count - 1])
        return result
    }
}

extension Coordinate {
    func between(_ b: Coordinate, _ t: Double) -> Coordinate {
        var dLon = b.longitude - longitude
        if dLon > 180 { dLon -= 360 } else if dLon < -180 { dLon += 360 }
        var lon = longitude + dLon * t
        if lon > 180 { lon -= 360 } else if lon < -180 { lon += 360 }
        return Coordinate(latitude + (b.latitude - latitude) * t, lon)
    }
}

/// A route as one line you can walk along, for replay and for splitting.
public struct RouteWalk: Sendable {
    public let route: [RoutePiece]
    public let total: Double
    private let points: [Coordinate]
    private let along: [Double]
    /// Where each piece starts in `points`.
    private let starts: [Int]

    public init(_ route: [RoutePiece]) {
        self.route = route.filter { $0.points.count > 1 }
        var points: [Coordinate] = [], along: [Double] = [], starts: [Int] = [], sum = 0.0
        for piece in self.route {
            starts.append(points.count)
            for (i, p) in piece.points.enumerated() {
                if i > 0 { sum += Geo.quickDistance(piece.points[i - 1], p) }
                points.append(p)
                along.append(sum)
            }
        }
        (self.points, self.along, self.starts, total) = (points, along, starts, sum)
    }

    public var isEmpty: Bool { points.isEmpty }

    /// The spot at a share of the way, from 0 to 1.
    public func point(at share: Double) -> Coordinate? {
        guard let first = points.first else { return nil }
        let meters = min(max(share, 0), 1) * total
        let i = along.lowerBound { $0 >= meters }
        guard i > 0 else { return first }
        guard i < points.count else { return points.last }
        let length = along[i] - along[i - 1]
        return length > 0 ? points[i - 1].between(points[i], (meters - along[i - 1]) / length) : points[i]
    }

    /// The route cut in two. Together the parts are as long as the whole.
    public func cut(at share: Double) -> ([RoutePiece], [RoutePiece]) {
        guard let middle = point(at: share) else { return ([], []) }
        let meters = min(max(share, 0), 1) * total
        var before: [RoutePiece] = [], after: [RoutePiece] = []
        for (n, piece) in route.enumerated() {
            let from = starts[n], to = from + piece.points.count
            if along[to - 1] <= meters { before.append(piece); continue }
            if along[from] >= meters { after.append(piece); continue }
            let i = (from..<to).first { along[$0] >= meters } ?? to
            before.append(RoutePiece(isEstimated: piece.isEstimated, points: Array(points[from..<i]) + [middle]))
            after.append(RoutePiece(isEstimated: piece.isEstimated, points: [middle] + Array(points[i..<to])))
        }
        return (before.filter { $0.points.count > 1 }, after.filter { $0.points.count > 1 })
    }

    /// Nearest spot on the route, as a share of the way.
    public func share(of c: Coordinate) -> Double {
        var best = (Double.infinity, 0)
        for (i, p) in points.enumerated() {
            let d = Geo.quickDistance(p, c)
            if d < best.0 { best = (d, i) }
        }
        return total > 0 && !along.isEmpty ? along[best.1] / total : 0
    }
}

extension Journey {
    /// What the clock said at a share of the way. Stops are waited out where they were.
    public func time(at share: Double) -> Date {
        let meters = share * max(distance.total, 1)
        var from = (startedAt, 0.0)
        for s in stops.sorted(by: { $0.along < $1.along }) {
            if meters <= s.along {
                let t = s.along > from.1 ? (meters - from.1) / (s.along - from.1) : 1
                return from.0.addingTimeInterval(s.arrivedAt.timeIntervalSince(from.0) * t)
            }
            from = (s.leftAt, s.along)
        }
        let rest = max(distance.total - from.1, 1)
        return from.0.addingTimeInterval(endedAt.timeIntervalSince(from.0) * min((meters - from.1) / rest, 1))
    }

    /// Time on the move between two shares of the way, without the stops.
    /// At a stop itself the clock says when you arrived, so the wait belongs to what comes after.
    public func travelTime(from a: Double, to b: Double) -> Double {
        let whole = time(at: b).timeIntervalSince(time(at: a))
        let waiting = stops.filter { $0.along >= a * distance.total && $0.along < b * distance.total }.reduce(0) { $0 + $1.leftAt.timeIntervalSince($1.arrivedAt) }
        return max(whole - waiting, 0)
    }

    /// This journey cut in two at a share of the way. The halves always add up to the whole.
    public func split(at share: Double, place: Place, route: [RoutePiece]) -> (first: Journey, second: Journey, firstRoute: [RoutePiece], secondRoute: [RoutePiece]) {
        let when = time(at: share), meters = share * distance.total
        let (a, b) = RouteWalk(route).cut(at: share)
        var first = self, second = self
        second.id = UUID()
        (first.toPlaceID, second.fromPlaceID) = (place.id, place.id)
        // A stop at the cut is over before the second half begins.
        let stop = stops.min { abs($0.along - meters) < abs($1.along - meters) }.flatMap { abs($0.along - meters) < 800 ? $0 : nil }
        first.endedAt = stop?.arrivedAt ?? when
        second.startedAt = stop?.leftAt ?? when
        first.stops = stops.filter { $0.along < meters && $0 != stop }
        second.stops = stops.filter { $0.along > meters && $0 != stop }.map { var s = $0; s.along -= meters; return s }
        let recorded = a.filter { !$0.isEstimated }.reduce(0) { $0 + $1.meters }, length = a.reduce(0) { $0 + $1.meters }
        // Recorded and estimated miles go where their pieces of the line went.
        let firstRecorded = length > 0 ? min(meters * recorded / length, distance.recorded) : distance.recorded * share
        first.distance = DistanceSum(recorded: firstRecorded, estimated: min(meters - firstRecorded, distance.estimated))
        second.distance = DistanceSum(recorded: distance.recorded - first.distance.recorded, estimated: distance.estimated - first.distance.estimated)
        let time = travelTime(from: 0, to: share)
        first.movingTime = movingTime.map { min(time, $0) }
        second.movingTime = movingTime.map { max($0 - time, 0) }
        (first.name, second.name) = (nil, nil)
        return (first, second, a, b)
    }

    /// Two journeys right after each other as one, with the place between them as a stop.
    public func joined(with next: Journey, at place: Place?) -> Journey {
        var j = self
        if let place {
            j.stops.append(JourneyStop(name: place.name, coordinate: place.coordinate, arrivedAt: endedAt, leftAt: next.startedAt, along: distance.total))
        }
        j.stops += next.stops.map { var s = $0; s.along += distance.total; return s }
        j.endedAt = next.endedAt
        j.toPlaceID = next.toPlaceID
        j.endTimeZone = next.endTimeZone ?? (next.timeZone == timeZone ? nil : next.timeZone)
        j.distance += next.distance
        j.movingTime = travelTime + next.travelTime
        for r in next.regions where !j.regions.contains(r) { j.regions.append(r) }
        return j
    }
}
