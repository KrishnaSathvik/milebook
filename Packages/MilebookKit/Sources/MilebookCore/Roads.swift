import Foundation

/// A road number, for the shield on the map.
public struct RoadSign: Hashable, Sendable {
    public enum Kind: UInt8, Sendable { case interstate = 1, highway = 2 }
    public var kind: Kind
    public var number: String
    public var coordinate: Coordinate
}

/// Interstates and US highways, from a file inside the app.
public final class Roads: Sendable {
    public static let shared = Roads(Geography.resource("roads", "bin"))

    private struct Name: Hashable { var kind: UInt8, number: UInt16 }
    private let points: [(road: Name, at: Coordinate)]
    /// Positions in `points` by square of a quarter degree.
    private let squares: [Int: [Int]]

    init(_ data: Data) {
        var points: [(Name, Coordinate)] = [], squares: [Int: [Int]] = [:]
        if data.count > 8 {
            var at = 8
            for _ in 0..<Int(data.number(4, UInt32.self)) {
                let name = Name(kind: data.number(at, UInt8.self), number: data.number(at + 1, UInt16.self)), count = Int(data.number(at + 3, UInt16.self))
                at += 5
                for _ in 0..<count {
                    let c = Coordinate(Double(data.number(at, Int32.self)) / 1e5, Double(data.number(at + 4, Int32.self)) / 1e5)
                    squares[Self.square(c), default: []].append(points.count)
                    points.append((name, c))
                    at += 8
                }
            }
        }
        self.points = points.map { (road: $0.0, at: $0.1) }
        self.squares = squares
    }

    private static func square(_ c: Coordinate, _ dy: Int = 0, _ dx: Int = 0) -> Int {
        (Int((c.latitude * 4).rounded(.down)) + dy) * 10_000 + Int((c.longitude * 4).rounded(.down)) + dx
    }

    /// The numbered roads that a drive mostly followed, with a spot on the drive for the sign.
    public func along(_ route: [Coordinate], limit: Int = 2) -> [RoadSign] {
        let length = Geo.length(of: route)
        guard length > 5_000, !points.isEmpty else { return [] }
        let samples = route.evenly(count: min(max(Int(length / 2_000), 12), 300))
        var seen: [Name: [Int]] = [:]
        for (i, c) in samples.enumerated() {
            var here = Set<Name>()
            for dy in -1...1 { for dx in -1...1 {
                for p in squares[Self.square(c, dy, dx)] ?? [] where Geo.quickDistance(points[p].at, c) < 4_500 { here.insert(points[p].road) }
            } }
            for name in here { seen[name, default: []].append(i) }
        }
        let much = max(samples.count / 4, 8)
        let best = seen.filter { $0.value.count >= much }.sorted { ($0.value.count, $1.key.number) > ($1.value.count, $0.key.number) }.prefix(limit)
        return best.compactMap { name, at in
            // The sign goes to the middle of the longest stretch without a break.
            var run = (from: at[0], to: at[0]), longest = run
            for i in at.dropFirst() {
                run = i <= run.to + 2 ? (run.from, i) : (i, i)
                if run.to - run.from > longest.to - longest.from { longest = run }
            }
            return RoadSign.Kind(rawValue: name.kind).map { RoadSign(kind: $0, number: "\(name.number)", coordinate: samples[(longest.from + longest.to) / 2]) }
        }
    }

    /// One interstate in view that the drive did not follow, for orientation, as far from the drive as possible.
    public func nearby(_ route: [Coordinate], south: Double, west: Double, north: Double, east: Double, except: [RoadSign]) -> RoadSign? {
        let known = Set(except.map(\.number)), line = route.evenly(count: 40)
        let height = north - south, width = east - west
        var best: (Double, RoadSign)?
        for p in points where p.road.kind == 1 && !known.contains("\(p.road.number)") {
            guard p.at.latitude > south + height * 0.1, p.at.latitude < north - height * 0.1, p.at.longitude > west + width * 0.12, p.at.longitude < east - width * 0.12 else { continue }
            let d = line.map { Geo.quickDistance($0, p.at) }.min() ?? 0
            if best == nil || d > best!.0 { best = (d, RoadSign(kind: .interstate, number: "\(p.road.number)", coordinate: p.at)) }
        }
        return best.flatMap { $0.0 > 6_000 ? $0.1 : nil }
    }
}
