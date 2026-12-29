import Foundation

/// The big lakes of the world. The elevation data only knows the sea, so without these
/// the Great Lakes would look like flat land.
public enum Lakes {
    struct Lake: Sendable {
        /// The shore first, then the islands.
        var rings: [[SIMD2<Double>]] // longitude, latitude
        var low: SIMD2<Double>, high: SIMD2<Double>
    }

    /// The shores are drawn for maps of a whole country. Closer than this only the largest lakes still fit.
    private static let closest = 10

    static let all: [Lake] = {
        let data = [UInt8](Geography.resource("lakes", "bin"))
        guard !data.isEmpty else { return [] }
        var at = 0
        func count() -> Int { defer { at += 2 }; return Int(data[at]) | Int(data[at + 1]) << 8 }
        func number() -> Double {
            defer { at += 4 }
            return Double(Float(bitPattern: UInt32(data[at]) | UInt32(data[at + 1]) << 8 | UInt32(data[at + 2]) << 16 | UInt32(data[at + 3]) << 24))
        }
        return (0..<count()).map { _ in
            let rings = (0..<count()).map { _ in (0..<count()).map { _ in let x = number(); return SIMD2(x, number()) } }
            let x = rings[0].map(\.x), y = rings[0].map(\.y)
            return Lake(rings: rings, low: SIMD2(x.min()!, y.min()!), high: SIMD2(x.max()!, y.max()!))
        }
    }()

    /// Which squares of a tile are lake, with `Relief.margin` more on each side, top row first.
    /// Nil when there is no lake on it.
    public static func mask(_ tile: Tile) -> [Bool]? {
        let side = Relief.tileSize + 2 * Relief.margin, world = Double(Relief.tileSize) * pow(2, Double(tile.z))
        func longitude(_ x: Double) -> Double { (Double(tile.x * Relief.tileSize - Relief.margin) + x) / world * 360 - 180 }
        func latitude(_ y: Double) -> Double { atan(sinh(.pi * (1 - 2 * (Double(tile.y * Relief.tileSize - Relief.margin) + y) / world))) * 180 / .pi }
        let west = longitude(0), east = longitude(Double(side)), north = latitude(0), south = latitude(Double(side))
        let here = all.filter {
            $0.low.x < east && $0.high.x > west && $0.low.y < north && $0.high.y > south && (tile.z <= closest || $0.high.x - $0.low.x > 1.5)
        }
        guard !here.isEmpty else { return nil }
        var mask = [Bool](repeating: false, count: side * side), found = false
        for y in 0..<side {
            let line = latitude(Double(y) + 0.5)
            for lake in here where lake.low.y < line && lake.high.y > line {
                var crossings: [Double] = []
                for ring in lake.rings {
                    var a = ring[ring.count - 1]
                    for b in ring {
                        if (a.y > line) != (b.y > line) { crossings.append((a.x + (line - a.y) / (b.y - a.y) * (b.x - a.x) - west) / (east - west) * Double(side)) }
                        a = b
                    }
                }
                crossings.sort()
                for i in stride(from: 0, to: crossings.count - 1, by: 2) {
                    let from = max(Int((crossings[i] - 0.5).rounded(.up)), 0), to = min(Int((crossings[i + 1] - 0.5).rounded(.down)), side - 1)
                    if from <= to { found = true; for x in from...to { mask[y * side + x] = true } }
                }
            }
        }
        return found ? mask : nil
    }
}
