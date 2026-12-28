import Foundation

/// A point on Earth, in degrees.
public struct Coordinate: Hashable, Codable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init(_ latitude: Double, _ longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    public var isValid: Bool {
        latitude.isFinite && longitude.isFinite && abs(latitude) <= 90 && abs(longitude) <= 180
    }
}

public enum Geo {
    static let equatorRadius = 6_378_137.0
    static let flattening = 1 / 298.257223563
    static let meanRadius = 6_371_008.8

    /// Shortest distance over the ground in meters, on the WGS 84 shape of the Earth (Vincenty).
    /// Longitudes are compared the short way round, so crossing the date line is safe.
    public static func distance(_ a: Coordinate, _ b: Coordinate) -> Double {
        if a == b { return 0 }
        let f = flattening, major = equatorRadius, minor = equatorRadius * (1 - flattening)
        var dLon = (b.longitude - a.longitude).truncatingRemainder(dividingBy: 360)
        if dLon > 180 { dLon -= 360 }
        if dLon < -180 { dLon += 360 }
        let L = dLon * .pi / 180
        let u1 = atan((1 - f) * tan(a.latitude * .pi / 180))
        let u2 = atan((1 - f) * tan(b.latitude * .pi / 180))
        let (sinU1, cosU1, sinU2, cosU2) = (sin(u1), cos(u1), sin(u2), cos(u2))

        var lambda = L
        for _ in 0..<100 {
            let sinL = sin(lambda), cosL = cos(lambda)
            let sinSigma = (pow(cosU2 * sinL, 2) + pow(cosU1 * sinU2 - sinU1 * cosU2 * cosL, 2)).squareRoot()
            if sinSigma == 0 { return 0 }
            let cosSigma = sinU1 * sinU2 + cosU1 * cosU2 * cosL
            let sigma = atan2(sinSigma, cosSigma)
            let sinAlpha = cosU1 * cosU2 * sinL / sinSigma
            let cosSqAlpha = 1 - sinAlpha * sinAlpha
            let cos2SigmaM = cosSqAlpha == 0 ? 0 : cosSigma - 2 * sinU1 * sinU2 / cosSqAlpha
            let C = f / 16 * cosSqAlpha * (4 + f * (4 - 3 * cosSqAlpha))
            let previous = lambda
            lambda = L + (1 - C) * f * sinAlpha
                * (sigma + C * sinSigma * (cos2SigmaM + C * cosSigma * (-1 + 2 * cos2SigmaM * cos2SigmaM)))
            if abs(lambda - previous) < 1e-12 {
                let uSq = cosSqAlpha * (major * major - minor * minor) / (minor * minor)
                let A = 1 + uSq / 16384 * (4096 + uSq * (-768 + uSq * (320 - 175 * uSq)))
                let B = uSq / 1024 * (256 + uSq * (-128 + uSq * (74 - 47 * uSq)))
                let part = cosSigma * (-1 + 2 * cos2SigmaM * cos2SigmaM)
                    - B / 6 * cos2SigmaM * (-3 + 4 * sinSigma * sinSigma) * (-3 + 4 * cos2SigmaM * cos2SigmaM)
                let deltaSigma = B * sinSigma * (cos2SigmaM + B / 4 * part)
                return minor * A * (sigma - deltaSigma)
            }
        }
        // Two points almost exactly opposite each other. The simple sphere is close enough here.
        return sphereDistance(a, b)
    }

    /// Close enough for comparing and grouping, and far quicker. Off by at most half a percent.
    public static func quickDistance(_ a: Coordinate, _ b: Coordinate) -> Double {
        var dLon = abs(b.longitude - a.longitude)
        if dLon > 180 { dLon = 360 - dLon }
        let dLat = abs(b.latitude - a.latitude)
        if dLat + dLon > 2 { return sphereDistance(a, b) }
        let x = dLon * cos((a.latitude + b.latitude) * .pi / 360)
        return (dLat * dLat + x * x).squareRoot() * .pi / 180 * meanRadius
    }

    static func sphereDistance(_ a: Coordinate, _ b: Coordinate) -> Double {
        let p1 = a.latitude * .pi / 180, p2 = b.latitude * .pi / 180
        let dl = (b.longitude - a.longitude) * .pi / 180
        let h = pow(sin((p2 - p1) / 2), 2) + cos(p1) * cos(p2) * pow(sin(dl / 2), 2)
        return 2 * meanRadius * asin(min(1, h.squareRoot()))
    }

    /// Length of a line of points in meters.
    public static func length(of points: [Coordinate]) -> Double {
        zip(points, points.dropFirst()).reduce(0) { $0 + distance($1.0, $1.1) }
    }

    /// How far along a line the point nearest to `c` is, in meters from the start.
    public static func distanceAlong(_ line: [Coordinate], to c: Coordinate) -> Double {
        var best = (off: Double.infinity, along: 0.0), walked = 0.0
        for (i, p) in line.enumerated() {
            if i > 0 { walked += distance(line[i - 1], p) }
            let off = quickDistance(p, c)
            if off < best.off { best = (off, walked) }
        }
        return best.along
    }

    /// Points along the shortest path between two places, for drawing a flight.
    public static func shortestPath(_ a: Coordinate, _ b: Coordinate, steps: Int = 64) -> [Coordinate] {
        func vector(_ c: Coordinate) -> SIMD3<Double> {
            let p = c.latitude * .pi / 180, l = c.longitude * .pi / 180
            return SIMD3(cos(p) * cos(l), cos(p) * sin(l), sin(p))
        }
        let v = vector(a), w = vector(b)
        let angle = acos(max(-1, min(1, (v * w).sum())))
        guard angle > 1e-9, steps > 0 else { return [a, b] }
        return (0...steps).map { i in
            let t = Double(i) / Double(steps)
            let p = v * (sin((1 - t) * angle) / sin(angle)) + w * (sin(t * angle) / sin(angle))
            return Coordinate(
                atan2(p.z, (p.x * p.x + p.y * p.y).squareRoot()) * 180 / .pi,
                atan2(p.y, p.x) * 180 / .pi
            )
        }
    }
}

/// Google's encoded polyline format, five decimals. Compact enough to keep a decade of routes.
public enum Polyline {
    public static func decode(_ text: String) -> [Coordinate] {
        var result: [Coordinate] = []
        var latitude = 0, longitude = 0
        var value = 0, shift = 0, isLatitude = true
        for byte in text.utf8 {
            let chunk = Int(byte) - 63
            guard chunk >= 0, shift < 60 else { return result }
            value |= (chunk & 0x1F) << shift
            shift += 5
            if chunk < 0x20 {
                let delta = value & 1 == 1 ? ~(value >> 1) : value >> 1
                if isLatitude {
                    latitude += delta
                } else {
                    longitude += delta
                    result.append(Coordinate(Double(latitude) / 1e5, Double(longitude) / 1e5))
                }
                isLatitude.toggle()
                value = 0
                shift = 0
            }
        }
        return result
    }

    public static func encode(_ points: [Coordinate]) -> String {
        var bytes: [UInt8] = []
        var last = (0, 0)
        for point in points {
            let now = (Int((point.latitude * 1e5).rounded()), Int((point.longitude * 1e5).rounded()))
            for delta in [now.0 - last.0, now.1 - last.1] {
                var v = delta < 0 ? ~(delta << 1) : delta << 1
                while v >= 0x20 {
                    bytes.append(UInt8((0x20 | (v & 0x1F)) + 63))
                    v >>= 5
                }
                bytes.append(UInt8(v + 63))
            }
            last = now
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}
