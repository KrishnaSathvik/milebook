import Foundation

/// The outlines of the 50 states for a flat map, with Alaska and Hawaii moved below the south-west.
public struct USMap: Sendable {
    public static let shared = USMap()
    public struct Point: Hashable, Sendable { public var x: Double, y: Double }

    /// Rings of each state, by its code.
    public let states: [String: [[Point]]]
    public static let frame = (x: -3690.0, y: -2447.0, width: 7222.0, height: 4487.0)

    private init() {
        let raw = (try? JSONDecoder().decode([String: [[Double]]].self, from: Geography.resource("usmap", "json"))) ?? [:]
        states = raw.mapValues { rings in rings.map { r in stride(from: 0, to: r.count - 1, by: 2).map { Point(x: r[$0], y: r[$0 + 1]) } } }
    }

    /// Where a place in a state is on the same map.
    public static func point(_ c: Coordinate, state: String) -> Point {
        let p: (Double, Double)
        switch state {
        case "AK":
            let a = albers(c, -154, 50, 55, 65)
            p = (a.0 * 0.35 - 0.307, a.1 * 0.35 + 0.201)
        case "HI":
            let a = albers(c, -157, 13, 8, 18)
            p = (a.0 - 0.206, a.1 + 0.254)
        default: p = albers(c, -96, 37.5, 29.5, 45.5)
        }
        return Point(x: p.0 * 1e4, y: p.1 * 1e4)
    }

    private static func albers(_ c: Coordinate, _ lon0: Double, _ lat0: Double, _ lat1: Double, _ lat2: Double) -> (Double, Double) {
        let r = Double.pi / 180
        let n = (sin(lat1 * r) + sin(lat2 * r)) / 2, k = cos(lat1 * r) * cos(lat1 * r) + 2 * n * sin(lat1 * r)
        let rho = (k - 2 * n * sin(c.latitude * r)).squareRoot() / n, rho0 = (k - 2 * n * sin(lat0 * r)).squareRoot() / n
        var d = (c.longitude - lon0) * r
        while d > .pi { d -= 2 * .pi }
        while d < -.pi { d += 2 * .pi }
        return (rho * sin(n * d), -(rho0 - rho * cos(n * d)))
    }
}
